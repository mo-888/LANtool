import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../game/mahjong_view.dart';
import '../game/mode.dart';
import 'invite.dart';
import 'message.dart';
import 'view.dart';

class RoomClient {
  RoomClient._(this.invite, this._nickname, this._seatToken);

  static Future<RoomClient> connect({
    required RoomInvite invite,
    required String nickname,
    String? seatToken,
  }) async {
    final client = RoomClient._(invite, cleanNickname(nickname), seatToken);
    try {
      await client._open();
      return client;
    } catch (_) {
      await client.close(leave: false);
      rethrow;
    }
  }

  final RoomInvite invite;
  final String _nickname;
  final _changes = StreamController<void>.broadcast();
  final _signals = StreamController<(int, Map<String, dynamic>)>.broadcast();
  final _messages = <RoomMessage>[];
  final _transfers = <HttpClient>{};
  String? _seatToken;
  String? _notice;
  String? endReason;
  RoomView? _view;
  WebSocket? _socket;
  Timer? _retry;
  DateTime? _retrySince;
  bool _disposed = false;
  bool _foreground = true;
  bool _dialing = false;
  bool _connected = false;
  int _sequence = 0;

  RoomView get view => _view!;
  Stream<void> get changes => _changes.stream;
  bool get connected => _connected;
  List<RoomMessage> get messages => List.unmodifiable(_messages);
  Stream<(int, Map<String, dynamic>)> get signals => _signals.stream;

  RoomInvite gameInvite(int proposal, {String? ip}) => RoomInvite(
    ip: ip ?? invite.ip,
    port: invite.port,
    roomId: view.roomId,
    game: proposal,
  );

  String? takeNotice() {
    final result = _notice;
    _notice = null;
    return result;
  }

  void setReady(bool ready) => _send('ready', {'value': ready});
  void startRound() => _send('start');
  void propose(GameMode mode, int players) =>
      _send('propose', {'mode': mode.name, 'players': players});
  void joinGame(int proposal) => _send('joinGame', {'proposal': proposal});
  void cancelGame() => _send('cancelGame');
  void leaveGame() => _send('leaveGame');
  void sendText(String text) => _send('message', {'text': text});
  void setCall({required bool joined, bool camera = false, String? session}) =>
      _send('call', {'joined': joined, 'camera': camera, 'session': ?session});
  void signal(int to, Map<String, dynamic> signal) =>
      _send('signal', {'to': to, 'signal': signal});

  void act(String action, Map<String, dynamic> arguments) => _send('act', {
    'turnVersion': view.turnVersion,
    'action': action,
    'arguments': arguments,
  });
  void bid(int value) =>
      _send('bid', {'turnVersion': view.turnVersion, 'value': value});
  void play(List<int> cards) =>
      _send('play', {'turnVersion': view.turnVersion, 'cards': cards});
  void mahjong(MahjongAction action, [int? value]) => _send('mahjong', {
    'turnVersion': view.turnVersion,
    'action': action.name,
    'value': ?value,
  });
  void exchange(List<int> tiles) => _send('mahjong', {
    'turnVersion': view.turnVersion,
    'action': MahjongAction.exchange.name,
    'tiles': tiles,
  });

  Future<void> upload(
    Stream<List<int>> contents, {
    required String name,
    required int bytes,
    required MessageKind kind,
  }) async {
    if (bytes < 0 || bytes > attachmentLimit) {
      throw const RoomException('单个附件不能超过 100 MB。');
    }
    final filename = cleanAttachmentName(name);
    await _transfer((client, token) async {
      final uri = Uri(
        scheme: 'http',
        host: invite.ip,
        port: invite.port,
        path: '/attachments',
        queryParameters: {'name': filename, 'kind': kind.name},
      );
      final request = await client.postUrl(uri);
      request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      request.headers.contentType = ContentType.binary;
      request.contentLength = bytes;
      await request.addStream(contents.timeout(const Duration(seconds: 20)));
      final response = await request.close().timeout(
        const Duration(seconds: 25),
      );
      await response.drain<void>();
      if (response.statusCode == HttpStatus.requestEntityTooLarge) {
        throw const RoomException('附件超出房间的文件容量。');
      }
      if (response.statusCode != HttpStatus.created) {
        throw const RoomException('附件未发送成功。');
      }
    });
  }

  Future<void> download(RoomMessage message, File destination) async {
    final id = message.attachment;
    final bytes = message.bytes;
    if (id == null || bytes == null || bytes < 0 || bytes > attachmentLimit) {
      throw const RoomException('附件信息无效。');
    }
    final staging = await destination.parent.createTemp('.lantool-download-');
    try {
      final part = File('${staging.path}${Platform.pathSeparator}data');
      await _transfer((client, token) async {
        final uri = Uri(
          scheme: 'http',
          host: invite.ip,
          port: invite.port,
          pathSegments: ['attachments', id],
        );
        final request = await client.getUrl(uri);
        request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
        final response = await request.close().timeout(
          const Duration(seconds: 20),
        );
        if (response.statusCode != HttpStatus.ok ||
            response.contentLength != bytes) {
          throw const RoomException('附件已失效或无法读取。');
        }
        var received = 0;
        final sink = part.openWrite();
        try {
          await sink.addStream(
            response.timeout(const Duration(seconds: 20)).map((chunk) {
              received += chunk.length;
              if (received > bytes) throw const FormatException();
              return chunk;
            }),
          );
        } finally {
          await sink.close();
        }
        if (received != bytes) throw const RoomException('附件接收不完整。');
      });
      await part.rename(destination.path);
    } finally {
      await staging.delete(recursive: true);
    }
  }

  Future<void> _transfer(
    Future<void> Function(HttpClient, String) action,
  ) async {
    final token = _seatToken;
    if (!_connected || _disposed || token == null) {
      throw const RoomException('与房主的连接已中断。');
    }
    final client = HttpClient()
      ..findProxy = null
      ..connectionTimeout = const Duration(seconds: 5);
    _transfers.add(client);
    try {
      await action(client, token);
    } on TimeoutException {
      throw const RoomException('附件传输超时。');
    } finally {
      _transfers.remove(client);
      client.close(force: true);
    }
  }

  void resetRound() => _send('reset');

  void setForeground(bool foreground, {bool disconnect = true}) {
    if (_disposed || _foreground == foreground) return;
    _foreground = foreground;
    _retry?.cancel();
    _retry = null;
    _retrySince = null;
    if (foreground) {
      _scheduleReconnect(immediately: true);
    } else if (disconnect) {
      final socket = _socket;
      if (socket != null) _lost(socket);
    }
  }

  Future<void> _open() async {
    _dialing = true;
    final transport = HttpClient()
      ..findProxy = null
      ..connectionTimeout = const Duration(seconds: 4);
    WebSocket? opened;
    try {
      final socket = opened = await WebSocket.connect(
        invite.socketUri.toString(),
        customClient: transport,
      ).timeout(const Duration(seconds: 5));
      if (_disposed || !_foreground) throw const RoomException('连接已取消。');
      _socket = socket;
      socket.pingInterval = const Duration(seconds: 5);
      final welcome = Completer<void>();
      socket.listen(
        (frame) => _receive(socket, frame, welcome),
        onDone: () {
          if (!welcome.isCompleted) {
            welcome.completeError(const RoomException('房主关闭了连接。'));
          }
          _lost(socket);
        },
        onError: (Object error) {
          if (!welcome.isCompleted) {
            welcome.completeError(const RoomException('与房主的连接中断。'));
          }
          _lost(socket);
        },
        cancelOnError: true,
      );
      socket.add(
        jsonEncode({
          'type': 'hello',
          'v': roomProtocolVersion,
          'roomId': _view?.roomId ?? invite.roomId,
          'nickname': _nickname,
          'seatToken': _seatToken,
        }),
      );
      await welcome.future.timeout(const Duration(seconds: 5));
    } on TimeoutException {
      throw const RoomException('连接超时。请确认设备在同一网络，房主仍在房间。');
    } on IOException {
      throw const RoomException('无法连接房主。请检查房间地址和局域网权限。');
    } finally {
      _dialing = false;
      transport.close(force: opened == null);
      if (opened != null && (!_connected || _socket != opened)) {
        if (_socket == opened) _lost(opened);
        await _closeSocket(opened);
      }
    }
  }

  void _receive(WebSocket socket, dynamic frame, Completer<void> welcome) {
    if (_disposed || !identical(socket, _socket)) return;
    try {
      if (frame is! String || frame.length > 131072) {
        throw const FormatException();
      }
      final message = jsonDecode(frame) as Map<String, dynamic>;
      switch (message['type']) {
        case 'welcome':
          if (welcome.isCompleted) throw const FormatException();
          final view = _readView(message);
          _seatToken = message['seatToken'] as String;
          socket.add(jsonEncode({'type': 'confirm'}));
          _view = view;
          _connected = true;
          _retrySince = null;
          welcome.complete();
        case 'state':
          if (!_connected) throw const FormatException();
          _view = _readView(message);
        case 'message':
          if (!_connected) throw const FormatException();
          final item = RoomMessage.fromJson(
            message['message'] as Map<String, dynamic>,
          );
          if (_messages.isEmpty || item.id > _messages.last.id) {
            _messages.add(item);
            if (_messages.length > 150) _messages.removeAt(0);
          }
        case 'signal':
          if (!_connected) throw const FormatException();
          _signals.add((
            message['from'] as int,
            message['signal'] as Map<String, dynamic>,
          ));
          return;
        case 'error':
          final reason = message['message'] as String;
          if (!welcome.isCompleted) {
            if (_view != null && message['fatal'] == true) endReason = reason;
            welcome.completeError(RoomException(reason));
          } else {
            _notice = reason;
          }
        case 'closed':
          endReason = message['message'] as String;
          if (!welcome.isCompleted) {
            welcome.completeError(RoomException(endReason!));
          }
          _lost(socket);
        default:
          throw const FormatException();
      }
      _notify();
    } on Object {
      const reason = '收到无法识别的牌桌消息，请确认双方版本一致。';
      if (!welcome.isCompleted) {
        welcome.completeError(const RoomException(reason));
      }
      if (_view != null) endReason = reason;
      _lost(socket);
    }
  }

  RoomView _readView(Map<String, dynamic> message) {
    final next = RoomView.fromJson(message['view'] as Map<String, dynamic>);
    final roomId = _view?.roomId ?? invite.roomId;
    if ((roomId != null && roomId != next.roomId) ||
        (next.selectedMode?.supports(next.seats.length) != true &&
            next.seats.isNotEmpty) ||
        next.localSeat < -1 ||
        next.localSeat >= next.seats.length ||
        next.seatMembers.length != next.seats.length ||
        !next.members.any((member) => member.id == next.localMember) ||
        (next.seated && next.seatMembers[next.localSeat] != next.localMember) ||
        next.bids.length != next.seats.length ||
        next.counts.length != next.seats.length ||
        next.roundScores.length != next.seats.length ||
        ((next.mahjong != null) !=
            (next.selectedMode?.isMahjong == true && next.inTable)) ||
        (_view != null && next.localMember != _view!.localMember)) {
      throw const FormatException();
    }
    return next;
  }

  void _send(String type, [Map<String, dynamic> data = const {}]) {
    final socket = _socket;
    if (!_connected || socket == null || socket.readyState != WebSocket.open) {
      _notice = '与房主的连接已中断。';
      _notify();
      return;
    }
    socket.add(jsonEncode({'type': type, 'seq': ++_sequence, ...data}));
  }

  void _lost(WebSocket socket) {
    if (!identical(socket, _socket)) return;
    _socket = null;
    _connected = false;
    unawaited(_closeSocket(socket));
    _notify();
    _scheduleReconnect();
  }

  void _scheduleReconnect({bool immediately = false}) {
    if (_disposed ||
        !_foreground ||
        _connected ||
        endReason != null ||
        _view == null ||
        _retry != null) {
      return;
    }
    _retrySince ??= DateTime.now();
    if (DateTime.now().difference(_retrySince!) >=
        const Duration(seconds: 45)) {
      endReason = '暂时连不上房主，请返回大厅后重新加入。';
      _notify();
      return;
    }
    _retry = Timer(
      immediately ? Duration.zero : const Duration(seconds: 2),
      () async {
        _retry = null;
        if (_disposed || !_foreground || _connected) return;
        if (_dialing) {
          _scheduleReconnect();
          return;
        }
        try {
          await _open();
        } on RoomException {
          _scheduleReconnect();
        }
      },
    );
  }

  void _notify() {
    if (!_changes.isClosed) _changes.add(null);
  }

  Future<void> close({bool leave = true}) async {
    if (_disposed) return;
    if (leave && _connected) _send('leave');
    _disposed = true;
    _retry?.cancel();
    final socket = _socket;
    _socket = null;
    _connected = false;
    if (socket != null) await _closeSocket(socket);
    for (final transfer in _transfers.toList()) {
      transfer.close(force: true);
    }
    await _signals.close();
    await _changes.close();
  }
}

Future<void> _closeSocket(WebSocket socket) async {
  try {
    await socket
        .close(WebSocketStatus.normalClosure)
        .timeout(const Duration(seconds: 1));
  } on TimeoutException {
    // An unreachable peer cannot acknowledge the close.
  } on IOException {
    // The transport is already gone.
  }
}
