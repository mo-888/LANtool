import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import '../game/fast.dart';
import '../game/game_round.dart';
import '../game/mahjong.dart';
import '../game/mahjong_view.dart';
import '../game/mode.dart';
import '../game/round.dart';
import 'invite.dart';
import 'view.dart';

final _random = Random.secure();
const _alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
String _newCode(int length) => List.generate(
  length,
  (_) => _alphabet[_random.nextInt(_alphabet.length)],
).join();

class RoomServer {
  RoomServer._(this._http, String nickname, this.mode)
    : roomId = _newCode(8),
      hostToken = _newCode(32),
      _seats = List.filled(mode.seats, null) {
    _seats[0] = _Seat(nickname, hostToken)
      ..ready = true
      ..confirmed = true;
    _http.listen(_upgrade);
  }

  static Future<RoomServer> open(
    String nickname, {
    GameMode mode = GameMode.landlord,
  }) async {
    final cleanName = cleanNickname(nickname);
    final http = await HttpServer.bind(InternetAddress.anyIPv4, 0);
    http.idleTimeout = const Duration(seconds: 8);
    return RoomServer._(http, cleanName, mode);
  }

  final HttpServer _http;
  final String roomId;
  final String hostToken;
  final GameMode mode;
  final List<_Seat?> _seats;
  final _connections = <_Connection>{};
  GameRound? _game;
  int _roundNumber = 0;
  int _turnVersion = 0;
  bool _hostPaused = false;
  bool _closed = false;

  int get port => _http.port;
  RoomInvite get loopback => inviteFor(InternetAddress.loopbackIPv4.address);
  RoomInvite inviteFor(String ip) =>
      RoomInvite(ip: ip, port: port, roomId: roomId);

  void setHostPaused(bool paused) {
    if (_closed || _hostPaused == paused) return;
    _hostPaused = paused;
    _broadcast();
  }

  Future<void> _upgrade(HttpRequest request) async {
    final allowed =
        !_closed &&
        request.uri.path == '/room' &&
        request.headers.value('origin') == null &&
        _connections.length < 12 &&
        WebSocketTransformer.isUpgradeRequest(request);
    if (!allowed) {
      request.response.statusCode = HttpStatus.forbidden;
      await request.response.close();
      return;
    }
    try {
      final socket = await WebSocketTransformer.upgrade(request);
      if (_closed || _connections.length >= 12) {
        await _closeSocket(socket);
        return;
      }
      final connection = _Connection(socket);
      _connections.add(connection);
      socket.pingInterval = const Duration(seconds: 5);
      connection.handshakeTimer = Timer(
        const Duration(seconds: 6),
        () => _detach(connection),
      );
      socket.listen(
        (frame) => _receive(connection, frame),
        onDone: () => _detach(connection),
        onError: (Object error) => _detach(connection),
        cancelOnError: true,
      );
    } on IOException {
      // The peer may close the TCP connection before the upgrade completes.
    }
  }

  void _receive(_Connection connection, dynamic frame) {
    if (_closed || !_connections.contains(connection)) return;
    try {
      if (frame is! String || frame.length > 4096) {
        throw const FormatException('房间消息格式无效。');
      }
      final message = jsonDecode(frame);
      if (message is! Map<String, dynamic>) {
        throw const FormatException('房间消息格式无效。');
      }
      final index = connection.seat;
      if (index == null) {
        _join(connection, message);
      } else if (_seats[index]?.connection == connection) {
        final seat = _seats[index]!;
        if (message['type'] == 'confirm') {
          seat.confirmed = true;
          connection.handshakeTimer?.cancel();
        } else if (seat.confirmed) {
          _command(index, message);
        } else {
          _error(connection, '请先确认座位。', fatal: true);
        }
      }
    } on FormatException {
      _error(connection, '房间消息格式无效。', fatal: connection.seat == null);
    } on RoomException catch (error) {
      _error(connection, error.message, fatal: connection.seat == null);
    } on GameRuleException catch (error) {
      _error(connection, error.message);
    }
  }

  void _join(_Connection connection, Map<String, dynamic> message) {
    if (message['type'] != 'hello' || message['v'] != roomProtocolVersion) {
      throw const RoomException('房间版本不兼容，请使用相同版本的 LANtool。');
    }
    if (message['roomId'] != null && message['roomId'] != roomId) {
      throw const RoomException('邀请已失效，请向房主获取新的地址。');
    }
    final token = message['seatToken'];
    final int index;
    if (token != null) {
      index = _seats.indexWhere(
        (seat) => seat != null && !seat.abandoned && seat.token == token,
      );
      if (index < 0) throw const RoomException('原座位已释放，请重新加入房间。');
    } else {
      if (_game != null) throw const RoomException('牌桌正在使用，请等房主回到准备大厅。');
      index = _seats.indexWhere((seat) => seat == null);
      if (index < 0) throw const RoomException('房间已满。');
      final nickname = message['nickname'];
      if (nickname is! String) throw const RoomException('请输入昵称。');
      try {
        _seats[index] = _Seat(cleanNickname(nickname), _newCode(32));
      } on FormatException catch (error) {
        throw RoomException(error.message);
      }
    }
    final seat = _seats[index]!;
    final previous = seat.connection;
    seat.expiry?.cancel();
    seat.connection = connection;
    connection.seat = index;
    if (seat.confirmed) connection.handshakeTimer?.cancel();
    if (previous != null) _detach(previous);
    _send(connection, {
      'type': 'welcome',
      'seatToken': seat.token,
      'view': _viewFor(index).toJson(),
    });
    _broadcast(except: connection);
  }

  void _command(int index, Map<String, dynamic> message) {
    final seat = _seats[index]!;
    final seq = message['seq'];
    if (seq is! int || seq <= seat.sequence) {
      throw const RoomException('这次操作已处理。');
    }
    seat.sequence = seq;
    switch (message['type']) {
      case 'ready':
        final ready = message['value'];
        if (_game != null || ready is! bool || index == 0) {
          throw const RoomException('目前无法更改准备状态。');
        }
        seat.ready = ready;
      case 'start':
        if (!_viewFor(index).canStart) {
          throw RoomException('${mode.seats} 位玩家都在线并准备好后才能开始。');
        }
        _game = switch (mode) {
          GameMode.landlord => LandlordRound(firstBidder: _roundNumber % 3),
          GameMode.fastThree ||
          GameMode.fastFour => FastRound(seats: mode.seats),
          GameMode.mahjongThree || GameMode.mahjongFour => MahjongRound(
            seats: mode.seats,
            dealer: _roundNumber % mode.seats,
          ),
        };
        _roundNumber++;
        _turnVersion++;
      case 'bid' || 'play' || 'mahjong':
        _gameCommand(index, message);
      case 'reset':
        final game = _game;
        if (index != 0 ||
            game == null ||
            (game.phase != RoundPhase.finished &&
                !_viewFor(index).missingRequiredPlayer)) {
          throw const RoomException('当前无法返回准备大厅。');
        }
        _game = null;
        _turnVersion++;
        for (var i = 1; i < _seats.length; i++) {
          final guest = _seats[i];
          if (guest?.connection == null) {
            guest?.expiry?.cancel();
            _seats[i] = null;
          } else {
            guest!.ready = false;
          }
        }
      case 'leave':
        if (index == 0) {
          unawaited(close());
        } else {
          _detach(seat.connection!, leaving: true);
        }
        return;
      default:
        throw const RoomException('无法识别这次操作。');
    }
    _broadcast();
  }

  void _gameCommand(int index, Map<String, dynamic> message) {
    final game = _game;
    if (game == null || game.phase == RoundPhase.finished) {
      throw const RoomException('当前没有进行中的牌局。');
    }
    if (_viewFor(index).paused) {
      throw const RoomException('牌局暂停，等玩家重新连接后继续。');
    }
    if (message['turnVersion'] != _turnVersion) {
      throw const RoomException('牌桌已更新，请重新操作。');
    }
    switch ((message['type'], game)) {
      case ('bid', LandlordRound round):
        final value = message['value'];
        if (value is! int) throw const FormatException();
        round.bid(index, value);
        _turnVersion++;
      case ('play', CardRound round):
        final cards = message['cards'];
        if (cards is! List ||
            cards.length > 20 ||
            cards.any((card) => card is! int)) {
          throw const FormatException();
        }
        round.play(index, cards.cast<int>());
        _turnVersion++;
      case ('mahjong', MahjongRound round):
        final action = MahjongAction.values
            .where((action) => action.name == message['action'])
            .firstOrNull;
        final value = message['value'];
        if (action == null || (value != null && value is! int)) {
          throw const FormatException();
        }
        final previous = round.actionVersion;
        round.act(index, action, value as int?);
        // All eligible players share a version while choosing suits or claims.
        if (previous != round.actionVersion) _turnVersion++;
      default:
        throw const RoomException('这次操作与当前玩法不符。');
    }
    if (game.phase == RoundPhase.finished) {
      final scores = game.scores;
      for (var i = 0; i < _seats.length; i++) {
        _seats[i]!.score += scores[i];
      }
    }
  }

  RoomView _viewFor(int index) {
    final game = _game;
    final cards = game is CardRound ? game : null;
    final landlord = game is LandlordRound ? game : null;
    final fast = game is FastRound ? game : null;
    final mahjong = game is MahjongRound ? game : null;
    return RoomView(
      mode: mode,
      roomId: roomId,
      localSeat: index,
      seats: [
        for (final seat in _seats)
          seat == null
              ? null
              : SeatView(
                  nickname: seat.nickname,
                  connected: seat.connection != null,
                  ready: seat.ready,
                  score: seat.score,
                ),
      ],
      phase: switch (game?.phase) {
        null => TablePhase.lobby,
        RoundPhase.bidding => TablePhase.bidding,
        RoundPhase.playing => TablePhase.playing,
        RoundPhase.finished => TablePhase.finished,
      },
      turnVersion: _turnVersion,
      hostPaused: _hostPaused,
      roundNumber: _roundNumber,
      dealNumber: landlord?.dealNumber ?? (game == null ? 0 : 1),
      turn: game?.turn,
      landlord: landlord?.landlord,
      highBid: landlord?.highBid ?? 0,
      multiplier: landlord?.multiplier ?? 1,
      lastPlayer: cards?.lastPlayer,
      lastCombination: cards?.lastCombination,
      winner: cards?.winner ?? mahjong?.finishedSeats.firstOrNull,
      spring: landlord?.spring ?? false,
      hand: game?.hand(index) ?? [],
      bottom: landlord?.landlord == null ? [] : landlord!.bottom,
      lastCards: cards?.lastCards ?? [],
      trickPasses: cards?.trickPasses ?? [],
      bids: landlord?.bids,
      counts: [for (var i = 0; i < _seats.length; i++) game?.handCount(i) ?? 0],
      roundScores: game?.scores,
      finishOrder: fast?.finishOrder ?? const [],
      opening: fast?.opening ?? false,
      winningTeam: fast?.winningTeam,
      doubleShutout: fast?.doubleShutout ?? false,
      mahjong: mahjong?.viewFor(index),
    );
  }

  void _broadcast({_Connection? except}) {
    if (_closed) return;
    for (var index = 0; index < _seats.length; index++) {
      final connection = _seats[index]?.connection;
      if (connection != null && connection != except) {
        _send(connection, {'type': 'state', 'view': _viewFor(index).toJson()});
      }
    }
  }

  void _error(_Connection connection, String message, {bool fatal = false}) {
    _send(connection, {'type': 'error', 'message': message, 'fatal': fatal});
    if (fatal) _detach(connection);
  }

  void _send(_Connection connection, Map<String, dynamic> message) {
    if (connection.socket.readyState == WebSocket.open) {
      connection.socket.add(jsonEncode(message));
    }
  }

  void _detach(_Connection connection, {bool leaving = false}) {
    if (!_connections.remove(connection)) return;
    connection.handshakeTimer?.cancel();
    unawaited(_closeSocket(connection.socket));
    final index = connection.seat;
    if (index == null) return;
    final seat = _seats[index];
    if (seat == null || seat.connection != connection) return;
    seat.connection = null;
    if (index != 0) {
      if (_game != null) {
        seat.abandoned = leaving;
      } else if (leaving || !seat.confirmed) {
        _seats[index] = null;
      } else {
        seat.expiry = Timer(const Duration(seconds: 45), () {
          if (_game == null &&
              seat.connection == null &&
              _seats[index] == seat) {
            _seats[index] = null;
            _broadcast();
          }
        });
      }
    }
    _broadcast();
  }

  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    for (final seat in _seats) {
      seat?.expiry?.cancel();
    }
    final sockets = _connections.toList();
    _connections.clear();
    for (final connection in sockets) {
      connection.handshakeTimer?.cancel();
      _send(connection, {'type': 'closed', 'message': '房主已结束房间。'});
    }
    await Future.wait(
      sockets.map((connection) => _closeSocket(connection.socket)),
    );
    await _http.close(force: true);
  }
}

Future<void> _closeSocket(WebSocket socket) async {
  try {
    await socket
        .close(WebSocketStatus.normalClosure)
        .timeout(const Duration(seconds: 1));
  } on TimeoutException {
    // A disconnected device may be unable to acknowledge the WebSocket close.
  } on IOException {
    // The transport has already gone away.
  }
}

class _Connection {
  _Connection(this.socket);
  final WebSocket socket;
  Timer? handshakeTimer;
  int? seat;
}

class _Seat {
  _Seat(this.nickname, this.token);
  final String nickname;
  final String token;
  _Connection? connection;
  Timer? expiry;
  bool ready = false;
  bool confirmed = false;
  bool abandoned = false;
  int sequence = 0;
  int score = 0;
}
