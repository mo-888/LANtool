import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import '../game/board.dart';
import '../game/climbing.dart';
import '../game/comparison.dart';
import '../game/fast.dart';
import '../game/game_round.dart';
import '../game/mahjong.dart';
import '../game/mahjong_view.dart';
import '../game/mode.dart';
import '../game/round.dart';
import '../game/sanguosha.dart';
import 'attachments.dart';
import 'invite.dart';
import 'message.dart';
import 'view.dart';

final _random = Random.secure();
final _callSession = RegExp(r'^[A-Za-z0-9]{20,32}$');
const _alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
String _newCode(int length) => List.generate(
  length,
  (_) => _alphabet[_random.nextInt(_alphabet.length)],
).join();

class RoomServer {
  RoomServer._(this._http, String nickname, this._attachments, GameMode? mode)
    : roomId = _newCode(8),
      hostToken = _newCode(32),
      _fixed = mode != null {
    _members[0] = _Member(nickname, hostToken)
      ..confirmed = true
      ..ready = true;
    if (mode != null) {
      _mode = mode;
      _seats = List.filled(mode.seats, null)..[0] = 0;
    }
    _http.listen((request) => unawaited(_handle(request)));
  }

  static Future<RoomServer> open(String nickname, {GameMode? mode}) async {
    final cleanName = cleanNickname(nickname);
    final http = await HttpServer.bind(InternetAddress.anyIPv4, 0);
    try {
      final directory = await Directory.systemTemp.createTemp('lantool-room-');
      http.idleTimeout = const Duration(seconds: 12);
      return RoomServer._(http, cleanName, RoomAttachments(directory), mode);
    } catch (_) {
      await http.close(force: true);
      rethrow;
    }
  }

  final HttpServer _http;
  final String roomId;
  final String hostToken;
  final RoomAttachments _attachments;
  final bool _fixed;
  final _members = <int, _Member>{};
  final _connections = <_Connection>{};
  final _history = <RoomMessage>[];
  final _scores = <(GameMode, int), int>{};
  List<int?> _seats = [];
  GameMode? _mode;
  GameRound? _game;
  ClimbingRound? _previousClimbing;
  String? _effect;
  int _nextMember = 1;
  int _messageId = 0;
  int _proposal = 0;
  int _roundNumber = 0;
  int _turnVersion = 0;
  int? _nextStarter;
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

  Future<void> _handle(HttpRequest request) async {
    try {
      final origin = request.headers.value('origin');
      if (_closed || origin != null) {
        request.response.statusCode = HttpStatus.forbidden;
        await request.response.close();
        return;
      }
      if (request.uri.pathSegments.firstOrNull == 'attachments') {
        await _attachment(request);
        return;
      }
      if (request.uri.path != '/room' ||
          !WebSocketTransformer.isUpgradeRequest(request) ||
          _connections.length >= roomCapacity + 4) {
        request.response.statusCode = HttpStatus.forbidden;
        await request.response.close();
        return;
      }
      final socket = await WebSocketTransformer.upgrade(request);
      if (_closed || _connections.length >= roomCapacity + 4) {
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
      // A peer can disconnect during a handshake or transfer.
    } on StateError {
      // The response may have been closed concurrently with the room.
    }
  }

  Future<void> _attachment(HttpRequest request) async {
    final token = request.headers.value(HttpHeaders.authorizationHeader);
    final id = _members.entries
        .where(
          (entry) =>
              token == 'Bearer ${entry.value.token}' &&
              entry.value.confirmed &&
              entry.value.connection != null,
        )
        .firstOrNull
        ?.key;
    bool authorized() {
      final member = _members[id];
      return !_closed &&
          member?.connection != null &&
          token == 'Bearer ${member?.token}';
    }

    final segments = request.uri.pathSegments;
    if (id == null || !authorized()) {
      request.response.statusCode = HttpStatus.forbidden;
    } else if (request.method == 'POST' && segments.length == 1) {
      final attachment = _newCode(24);
      return _attachments.upload(
        request,
        id: attachment,
        authorized: authorized,
        publish: (name, kind, bytes) => _post(
          id,
          kind,
          fileName: name,
          bytes: bytes,
          attachment: attachment,
        ),
      );
    } else if (request.method == 'GET' && segments.length == 2) {
      return _attachments.download(request, segments[1]);
    } else {
      request.response.statusCode = HttpStatus.notFound;
    }
    await request.response.close();
  }

  void _receive(_Connection connection, dynamic frame) {
    if (_closed || !_connections.contains(connection)) return;
    try {
      if (frame is! String || frame.length > 32768) {
        throw const FormatException();
      }
      final message = jsonDecode(frame);
      if (message is! Map<String, dynamic>) throw const FormatException();
      final id = connection.seat;
      if (id == null) {
        _join(connection, message);
      } else if (_members[id]?.connection == connection) {
        final member = _members[id]!;
        if (message['type'] == 'confirm') {
          member.confirmed = true;
          connection.handshakeTimer?.cancel();
        } else if (member.confirmed) {
          _command(id, message);
        } else {
          _error(connection, '请先确认房间连接。', fatal: true);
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
    final int id;
    if (token != null) {
      final member = _members.entries
          .where(
            (entry) => !entry.value.abandoned && entry.value.token == token,
          )
          .firstOrNull;
      if (member == null) throw const RoomException('成员身份已过期，请重新加入房间。');
      id = member.key;
    } else {
      if (_members.length >= (_fixed ? _seats.length : roomCapacity)) {
        throw const RoomException('房间已满。');
      }
      final nickname = message['nickname'];
      if (nickname is! String) throw const RoomException('请输入昵称。');
      id = _nextMember++;
      try {
        _members[id] = _Member(cleanNickname(nickname), _newCode(32));
      } on FormatException catch (error) {
        throw RoomException(error.message);
      }
      if (_fixed) _seats[_seats.indexOf(null)] = id;
    }
    final member = _members[id]!;
    final previous = member.connection;
    member.expiry?.cancel();
    member.connection = connection;
    connection.seat = id;
    if (member.confirmed) connection.handshakeTimer?.cancel();
    if (previous != null) _detach(previous);
    _send(connection, {
      'type': 'welcome',
      'seatToken': member.token,
      'view': _viewFor(id).toJson(),
    });
    for (final item in _history) {
      _send(connection, {'type': 'message', 'message': item.toJson()});
    }
    _broadcast(except: connection);
  }

  void _command(int id, Map<String, dynamic> message) {
    final member = _members[id]!;
    final seq = message['seq'];
    if (seq is! int || seq <= member.sequence) {
      throw const RoomException('这次操作已处理。');
    }
    member.sequence = seq;
    final seat = _seats.indexOf(id);
    switch (message['type']) {
      case 'message':
        final input = message['text'];
        if (input is! String || input.trim().isEmpty || input.length > 1800) {
          throw const RoomException('请发送 1–1800 个字符。');
        }
        _post(id, MessageKind.text, text: input.trim());
        return;
      case 'call':
        final joined = message['joined'];
        final camera = message['camera'];
        final session = message['session'];
        if (joined is! bool ||
            camera is! bool ||
            (joined &&
                (session is! String || !_callSession.hasMatch(session)))) {
          throw const FormatException();
        }
        if (joined &&
            !member.inCall &&
            _members.values.where((member) => member.inCall).length >= 6) {
          throw const RoomException('通话最多支持 6 人。');
        }
        member.inCall = joined;
        member.camera = joined && camera;
        member.session = joined ? session as String : null;
      case 'signal':
        final target = _members[message['to']];
        final signal = message['signal'];
        if (signal is! Map<String, dynamic>) throw const FormatException();
        if (target == member ||
            target?.connection == null ||
            !member.inCall ||
            !target!.inCall ||
            signal['session'] != member.session ||
            signal['remote'] != target.session) {
          return;
        }
        _send(target.connection!, {
          'type': 'signal',
          'from': id,
          'signal': signal,
        });
        return;
      case 'propose':
        if (id != 0 || _game != null || _fixed) {
          throw const RoomException('房主可在房间里发起新邀请。');
        }
        final mode = GameMode.parse(message['mode']);
        final count = message['players'];
        if (mode == null ||
            count is! int ||
            !mode.supports(count) ||
            count >
                _members.values
                    .where(
                      (member) => member.connection != null && member.confirmed,
                    )
                    .length) {
          throw const RoomException('请选择符合当前在线人数的玩法。');
        }
        _mode = mode;
        _proposal++;
        _roundNumber = 0;
        _nextStarter = null;
        _previousClimbing = null;
        _seats = List.filled(count, null)..[0] = id;
        for (final entry in _members.entries) {
          entry.value.ready = entry.key == id;
        }
        _post(
          id,
          MessageKind.game,
          mode: mode,
          proposal: _proposal,
          players: count,
        );
      case 'joinGame':
        if (_game != null ||
            _mode == null ||
            _fixed ||
            message['proposal'] != _proposal) {
          throw const RoomException('这条游戏邀请已经结束。');
        }
        if (seat >= 0) {
          member.ready = true;
          break;
        }
        final empty = _seats.indexOf(null);
        if (empty < 0) throw const RoomException('这张牌桌已满。');
        _seats[empty] = id;
        member.ready = true;
      case 'cancelGame':
        if (id != 0 || _game != null || _fixed) {
          throw const RoomException('当前无法取消邀请。');
        }
        _mode = null;
        _seats = [];
        _nextStarter = null;
        _previousClimbing = null;
      case 'ready':
        final ready = message['value'];
        if (_game != null || ready is! bool || seat <= 0) {
          throw const RoomException('目前无法更改准备状态。');
        }
        member.ready = ready;
      case 'leaveGame':
        if (_game != null || _fixed || seat <= 0) {
          throw const RoomException('当前无法退出游戏座位。');
        }
        _seats[seat] = null;
        member.ready = false;
      case 'start':
        if (!_viewFor(id).canStart) {
          throw const RoomException('请等入座的玩家到齐后再开始。');
        }
        final mode = _mode!;
        final players = _seats.length;
        _game = switch (mode) {
          GameMode.landlord => LandlordRound(
            firstBidder: _fixed ? _roundNumber % 3 : null,
          ),
          GameMode.fastThree ||
          GameMode.fastRanking ||
          GameMode.fastFour => FastRound(
            seats: players,
            ranking: _fixed || mode != GameMode.fastThree,
            reportSingle: !_fixed,
            first: mode == GameMode.fastThree && !_fixed ? _nextStarter : null,
          ),
          _ when mode.isMahjong => MahjongRound(
            seats: players,
            dealer: _nextStarter ?? (_fixed ? 0 : _random.nextInt(players)),
            exchange: !_fixed && mode != GameMode.guangdong,
            guangdong: mode == GameMode.guangdong,
            firstSelfDraw: mode == GameMode.mahjongFirst,
          ),
          _ when mode.isClimbing => ClimbingRound(
            mode,
            previous: _previousClimbing,
          ),
          _ when mode.isBoard => BoardRound(
            mode,
            firstSeat: _nextStarter ?? _random.nextInt(players),
          ),
          _ when mode.isComparison => ComparisonRound(
            mode,
            seats: players,
            dealer: _nextStarter ?? _random.nextInt(players),
          ),
          GameMode.sanguosha => SanguoshaRound(seats: players),
          _ => throw StateError('No engine for ${mode.name}'),
        };
        _effect = mode.isBoard || mode == GameMode.sanguosha ? null : 'deal';
        _roundNumber++;
        _turnVersion++;
      case 'bid' || 'play' || 'mahjong' || 'act':
        _gameCommand(id, seat, message);
      case 'reset':
        final game = _game;
        if (id != 0 ||
            game == null ||
            (game.phase != RoundPhase.finished &&
                !_viewFor(id).missingRequiredPlayer)) {
          throw const RoomException('当前无法返回房间。');
        }
        _previousClimbing =
            game is ClimbingRound && game.phase == RoundPhase.finished
            ? game
            : null;
        _game = null;
        _effect = null;
        _turnVersion++;
        for (var i = 1; i < _seats.length; i++) {
          final guestId = _seats[i];
          final guest = _members[guestId];
          if (guest == null) continue;
          if (guest.connection == null) {
            _remove(guestId!);
          } else {
            guest.ready = false;
          }
        }
        if (!_fixed) {
          _proposal++;
          _post(
            id,
            MessageKind.game,
            mode: _mode,
            proposal: _proposal,
            players: _seats.length,
          );
        }
      case 'leave':
        if (id == 0) {
          unawaited(close());
        } else {
          _detach(member.connection!, leaving: true);
        }
        return;
      default:
        throw const RoomException('无法识别这次操作。');
    }
    _broadcast();
  }

  void _gameCommand(int id, int seat, Map<String, dynamic> message) {
    final game = _game;
    if (game == null || seat < 0 || game.phase == RoundPhase.finished) {
      throw const RoomException('你当前没有进行中的牌局。');
    }
    if (_viewFor(id).paused) {
      throw const RoomException('牌局暂停，等玩家重新连接后继续。');
    }
    if (message['turnVersion'] != _turnVersion) {
      throw const RoomException('牌桌已更新，请重新操作。');
    }
    switch ((message['type'], game)) {
      case ('bid', LandlordRound round):
        final value = message['value'];
        if (value is! int) throw const FormatException();
        final deal = round.dealNumber;
        round.bid(seat, value);
        _effect = round.dealNumber != deal ? 'deal' : null;
        _turnVersion++;
      case ('play', CardRound round):
        final cards = message['cards'];
        if (cards is! List ||
            cards.length > 27 ||
            cards.any((card) => card is! int)) {
          throw const FormatException();
        }
        round.play(seat, cards.cast<int>());
        _effect = cards.isEmpty ? null : 'play';
        _turnVersion++;
      case ('mahjong', MahjongRound round):
        final action = MahjongAction.values
            .where((action) => action.name == message['action'])
            .firstOrNull;
        final value = message['value'];
        if (action == null || (value != null && value is! int)) {
          throw const FormatException();
        }
        final tiles = message['tiles'];
        if (tiles != null &&
            (tiles is! List ||
                tiles.length != 3 ||
                tiles.any((tile) => tile is! int))) {
          throw const FormatException();
        }
        final previous = round.actionVersion;
        round.act(
          seat,
          action,
          value as int?,
          tiles: (tiles as List?)?.cast<int>(),
        );
        if (previous != round.actionVersion) {
          _effect = round.effect;
          _turnVersion++;
        }
      case ('act', InteractiveRound round):
        final action = message['action'];
        final arguments = message['arguments'];
        if (action is! String || arguments is! Map<String, dynamic>) {
          throw const FormatException();
        }
        final before = round is BoardRound && action == 'place'
            ? (round.viewFor(seat)['board'] as List)
                  .where((piece) => piece != 0)
                  .length
            : 0;
        final destination = arguments['to'];
        final captured =
            round is BoardRound &&
            action == 'move' &&
            destination is int &&
            destination >= 0 &&
            ((round.viewFor(seat)['board'] as List).elementAtOrNull(
                      destination,
                    ) ??
                    0) !=
                0;
        round.act(seat, action, arguments);
        _effect = switch (round) {
          BoardRound() when action == 'move' => captured ? 'capture' : 'move',
          BoardRound() when action == 'place' =>
            (round.viewFor(seat)['board'] as List)
                        .where((piece) => piece != 0)
                        .length <=
                    before
                ? 'capture'
                : 'move',
          ClimbingRound()
              when action == 'play' &&
                  (arguments['cards'] as List).isNotEmpty =>
            'play',
          ComparisonRound()
              when ['reveal', 'hit', 'split', 'look'].contains(action) =>
            'play',
          BoardRound() || ClimbingRound() => null,
          _ => round.effect,
        };
        _turnVersion++;
      default:
        throw const RoomException('这次操作与当前玩法不符。');
    }
    if (game.phase == RoundPhase.finished) {
      _nextStarter = switch (game) {
        MahjongRound round => round.nextDealer,
        FastRound round => round.winner,
        BoardRound round => (round.firstSeat + 1) % _seats.length,
        ComparisonRound round =>
          _mode == GameMode.goldenFlower
              ? round.winner ?? round.dealer
              : (round.dealer + 1) % _seats.length,
        _ => null,
      };
      for (var i = 0; i < _seats.length; i++) {
        _scores.update(
          (_mode!, _seats[i]!),
          (value) => value + game.scores[i],
          ifAbsent: () => game.scores[i],
        );
      }
    }
  }

  RoomView _viewFor(int id) {
    final seat = _seats.indexOf(id);
    final game = _game;
    final cards = game is CardRound ? game : null;
    final landlord = game is LandlordRound ? game : null;
    final fast = game is FastRound ? game : null;
    final mahjong = game is MahjongRound ? game : null;
    final extra = game is InteractiveRound ? game : null;
    final gameData = seat < 0 ? null : extra?.viewFor(seat);
    final publicData = game is SanguoshaRound ? game.viewFor(-1) : null;
    final retired =
        (publicData?['retired'] as List?)?.cast<int>() ?? const <int>[];
    return RoomView(
      mode: _mode,
      roomId: roomId,
      localSeat: seat,
      localMember: id,
      members: [
        for (final entry in _members.entries)
          RoomMember(
            entry.key,
            entry.value.nickname,
            entry.value.connection != null,
            entry.value.inCall,
            entry.value.camera,
            entry.value.session,
          ),
      ],
      seatMembers: List.of(_seats),
      proposal: _mode == null || _fixed ? null : _proposal,
      seats: [
        for (final id in _seats)
          if (_members[id] case final member?)
            SeatView(
              nickname: member.nickname,
              connected: member.connection != null,
              ready: member.ready,
              score: _scores[(_mode!, id!)] ?? 0,
            )
          else
            null,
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
      winner:
          cards?.winner ?? mahjong?.finishedSeats.firstOrNull ?? extra?.winner,
      spring: landlord?.spring ?? false,
      hand: seat < 0 ? [] : game?.hand(seat) ?? [],
      bottom: landlord?.landlord == null ? [] : landlord!.bottom,
      lastCards: cards?.lastCards ?? [],
      trickPasses: cards?.trickPasses ?? [],
      bids: landlord?.bids,
      counts: [for (var i = 0; i < _seats.length; i++) game?.handCount(i) ?? 0],
      roundScores: game?.scores,
      finishOrder:
          fast?.finishOrder ??
          (gameData?['finishOrder'] as List?)?.cast<int>() ??
          const [],
      retiredSeats: retired,
      opening: fast?.opening ?? false,
      winningTeam: fast?.winningTeam,
      doubleShutout: fast?.doubleShutout ?? false,
      mahjong: seat < 0 ? null : mahjong?.viewFor(seat),
      gameData: gameData,
      effect: _effect,
      nextStarter: _nextStarter,
    );
  }

  void _post(
    int id,
    MessageKind kind, {
    String? text,
    String? fileName,
    int? bytes,
    String? attachment,
    GameMode? mode,
    int? proposal,
    int? players,
  }) {
    final item = RoomMessage(
      id: ++_messageId,
      author: id,
      name: _members[id]!.nickname,
      kind: kind,
      timestamp: DateTime.now(),
      text: text,
      fileName: fileName,
      bytes: bytes,
      attachment: attachment,
      mode: mode,
      proposal: proposal,
      players: players,
    );
    _history.add(item);
    if (_history.length > 150) _history.removeAt(0);
    final message = {'type': 'message', 'message': item.toJson()};
    for (final member in _members.values) {
      if (member.connection case final connection?) _send(connection, message);
    }
  }

  void _broadcast({_Connection? except}) {
    if (_closed) return;
    for (final entry in _members.entries) {
      final connection = entry.value.connection;
      if (connection != null && connection != except) {
        _send(connection, {
          'type': 'state',
          'view': _viewFor(entry.key).toJson(),
        });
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

  void _remove(int id) {
    _members.remove(id)?.expiry?.cancel();
    final seat = _seats.indexOf(id);
    if (seat >= 0) _seats[seat] = null;
  }

  void _detach(_Connection connection, {bool leaving = false}) {
    if (!_connections.remove(connection)) return;
    connection.handshakeTimer?.cancel();
    unawaited(_closeSocket(connection.socket));
    final id = connection.seat;
    if (id == null) return;
    final member = _members[id];
    if (member == null || member.connection != connection) return;
    member.connection = null;
    member.inCall = false;
    member.camera = false;
    member.session = null;
    if (id != 0) {
      if (_game != null && _seats.contains(id)) {
        member.abandoned = leaving;
      } else if (leaving || !member.confirmed) {
        _remove(id);
      } else {
        member.expiry = Timer(const Duration(seconds: 45), () {
          if (member.connection == null &&
              identical(_members[id], member) &&
              (_game == null || !_seats.contains(id))) {
            _remove(id);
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
    for (final member in _members.values) {
      member.expiry?.cancel();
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
    await _attachments.close();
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

class _Member {
  _Member(this.nickname, this.token);
  final String nickname;
  final String token;
  _Connection? connection;
  Timer? expiry;
  bool ready = false;
  bool confirmed = false;
  bool abandoned = false;
  bool inCall = false;
  bool camera = false;
  String? session;
  int sequence = 0;
}
