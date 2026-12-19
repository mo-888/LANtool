import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:window_manager/window_manager.dart';

import '../room/call.dart';
import '../room/client.dart';
import '../room/discovery.dart';
import '../room/invite.dart';
import '../room/message.dart';
import '../room/server.dart';
import '../room/view.dart';
import 'background_music.dart';
import 'call_panel.dart';
import 'design.dart';
import 'home.dart';
import 'invitation.dart';
import 'lobby.dart';
import 'room_chat.dart';
import 'table.dart';
import 'table_effects.dart';

class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> with WindowListener {
  static const _presentation = MethodChannel('lantool/presentation');
  final _nickname = TextEditingController(
    text: '玩家${100 + Random().nextInt(900)}',
  );
  final _address = TextEditingController();
  final _discovery = RoomDiscovery();
  final _music = BackgroundMusic();
  final _sounds = TableSounds();
  late final StreamSubscription<void> _discoveryEvents;
  late final AppLifecycleListener _lifecycle;
  StreamSubscription<void>? _roomEvents;
  RoomServer? _server;
  RoomClient? _client;
  RoomCall? _call;
  RoomView? _previousView;
  bool _recording = false;
  bool _chatOpen = false;
  int _readMessage = 0;
  bool _busy = false;
  bool _foreground = true;
  bool _fullscreen = false;
  bool _musicOn = true;
  bool _wasInTable = false;
  bool _changingDesktopFullscreen = false;
  Future<void> _presenting = Future<void>.value();

  bool get _inTable {
    final client = _client;
    return client != null && client.endReason == null && client.view.inTable;
  }

  bool get _mobile => Platform.isAndroid || Platform.isIOS;
  bool get _canScan => _mobile || Platform.isMacOS;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onStateChange: _onLifecycle);
    if (!_mobile) windowManager.addListener(this);
    _discoveryEvents = _discovery.changes.listen((_) {
      if (mounted && _client == null) setState(() {});
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_discovery.refresh());
    });
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    if (!_mobile) windowManager.removeListener(this);
    unawaited(_music.dispose());
    unawaited(_sounds.dispose());
    final call = _call;
    call?.removeListener(_onCallChanged);
    unawaited(call?.close());
    _nickname.dispose();
    _address.dispose();
    unawaited(_discoveryEvents.cancel());
    unawaited(_roomEvents?.cancel());
    unawaited(_client?.close());
    unawaited(_server?.close());
    unawaited(_discovery.close());
    super.dispose();
  }

  void _onLifecycle(AppLifecycleState state) {
    if (!_mobile) return;
    if (state == AppLifecycleState.resumed) {
      _foreground = true;
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      _foreground = false;
    } else {
      return;
    }
    _server?.setHostPaused(!_foreground);
    if (_server == null) _client?.setForeground(_foreground, disconnect: false);
    if (!_foreground) {
      _sounds.silence();
      unawaited(_call?.leave());
    }
    if (_foreground && _client == null) unawaited(_discovery.refresh());
    _syncMusic();
  }

  Future<void> _perform(Future<void> Function() action) async {
    if (_busy) return;
    FocusScope.of(context).unfocus();
    setState(() => _busy = true);
    try {
      await action();
    } on RoomException catch (error) {
      _showMessage(error.message);
    } on FormatException catch (error) {
      _showMessage(error.message);
    } on IOException {
      _showMessage('无法使用局域网。请检查网络连接和系统权限。');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _create() => _perform(() async {
    final nickname = cleanNickname(_nickname.text);
    final server = await RoomServer.open(nickname);
    try {
      final client = await RoomClient.connect(
        invite: server.loopback,
        nickname: nickname,
        seatToken: server.hostToken,
      );
      if (!mounted) {
        await client.close();
        await server.close();
        return;
      }
      _server = server;
      server.setHostPaused(!_foreground);
      _enter(client);
    } catch (_) {
      await server.close();
      rethrow;
    }
  });

  Future<void> _join([RoomInvite? invite]) => _perform(() async {
    final target = invite ?? RoomInvite.parse(_address.text);
    final client = await RoomClient.connect(
      invite: target,
      nickname: _nickname.text,
    );
    if (!mounted) {
      await client.close();
      return;
    }
    client.setForeground(_foreground, disconnect: false);
    _enter(client);
    if (target.game case final game?) {
      if (game == client.view.proposal &&
          !client.view.active &&
          client.view.phase == TablePhase.lobby) {
        client.joinGame(game);
      } else {
        _showMessage('已进入房间。这条游戏邀请已经结束。');
      }
    }
  });

  void _enter(RoomClient client) {
    _client = client;
    _previousView = client.view;
    _readMessage = 0;
    _call = RoomCall(client)..addListener(_onCallChanged);
    _roomEvents = client.changes.listen((_) {
      if (!mounted || _client != client) return;
      final notice = client.takeNotice();
      if (notice != null) _showMessage(notice);
      if (!_inTable || _chatOpen) _markChatRead(client);
      _sounds.update(
        _previousView,
        client.view,
        audible: _foreground && _call?.joined != true && !_recording,
      );
      _previousView = client.view;
      _syncAdvertisement();
      _syncPresentation();
      setState(() {});
    });
    _syncAdvertisement();
    _syncPresentation();
  }

  void _syncAdvertisement() {
    final server = _server;
    final client = _client;
    if (server != null &&
        client != null &&
        client.connected &&
        !client.view.hostPaused &&
        client.view.members.length < roomCapacity) {
      _discovery.advertise(
        roomId: server.roomId,
        port: server.port,
        nickname: client.view.members
            .firstWhere((member) => member.id == 0)
            .name,
      );
    } else {
      _discovery.advertise();
    }
  }

  Future<void> _scan() async {
    try {
      cleanNickname(_nickname.text);
    } on FormatException catch (error) {
      _showMessage(error.message);
      return;
    }
    final invite = await Navigator.of(
      context,
    ).push<RoomInvite>(MaterialPageRoute(builder: (_) => const ScanPage()));
    if (mounted && invite != null) {
      _address.text = invite.shareLink;
      await _join(invite);
    }
  }

  Future<void> _showInvite() async {
    final server = _server;
    if (server == null) return;
    final ips = await localIpv4Addresses();
    if (!mounted || _server != server) return;
    await showDialog<void>(
      context: context,
      builder: (_) =>
          InvitationDialog(invites: ips.map(server.inviteFor).toList()),
    );
  }

  Future<void> _confirmLeave() async {
    final client = _client;
    if (client == null || _busy) return;
    if (client.endReason != null) {
      await _leave();
      return;
    }
    final isHost = client.view.isHost;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(isHost ? '结束房间？' : '离开房间？'),
        content: Text(isHost ? '其他成员会断开连接，房间记录将清空。' : '你将离开这间房。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(isHost ? '结束房间' : '离开房间'),
          ),
        ],
      ),
    );
    if (mounted && confirmed == true) await _leave();
  }

  Future<void> _leave() => _perform(() async {
    final client = _client;
    final server = _server;
    final call = _call;
    _call = null;
    call?.removeListener(_onCallChanged);
    await _roomEvents?.cancel();
    _roomEvents = null;
    _server = null;
    _client = null;
    _previousView = null;
    _recording = false;
    _sounds.silence();
    _syncAdvertisement();
    _syncPresentation();
    await call?.close();
    await client?.close();
    await server?.close();
    unawaited(_discovery.refresh());
  });

  void _syncMusic() {
    _music.update(
      _inTable &&
              _foreground &&
              _musicOn &&
              _call?.joined != true &&
              !_recording
          ? _client!.view.mode
          : null,
    );
  }

  void _markChatRead(RoomClient client) {
    _readMessage = client.messages.lastOrNull?.id ?? 0;
  }

  void _onCallChanged() {
    if (!mounted) return;
    if (_call?.joined == true) _sounds.silence();
    _syncMusic();
    setState(() {});
  }

  Future<void> _openCall() async {
    final call = _call;
    if (call != null) {
      await showRoomCall(context, call, recording: _recording);
    }
  }

  Future<void> _copyGameLink(RoomClient client, int proposal) async {
    final hostIp = client.view.isHost
        ? (await localIpv4Addresses()).firstOrNull
        : null;
    if (!mounted || _client != client) return;
    if (client.view.isHost && hostIp == null) {
      _showMessage('找不到可分享的局域网地址。');
      return;
    }
    await Clipboard.setData(
      ClipboardData(text: client.gameInvite(proposal, ip: hostIp).shareLink),
    );
    if (mounted) _showMessage('已复制游戏邀请链接。');
  }

  Widget _chat(RoomClient client, {bool liveCallStatus = false}) {
    Widget body() => RoomChat(
      client: client,
      inCall: _call?.joined == true || _call?.busy == true,
      onCopyGame: (proposal) => _copyGameLink(client, proposal),
      onVoiceRecordingChanged: (recording) {
        if (!mounted || _client != client || recording == _recording) return;
        _recording = recording;
        if (recording) _sounds.silence();
        _syncMusic();
      },
    );
    final call = _call;
    return liveCallStatus && call != null
        ? ListenableBuilder(listenable: call, builder: (_, _) => body())
        : body();
  }

  Future<void> _openChat(RoomClient client) async {
    if (_chatOpen) return;
    setState(() {
      _chatOpen = true;
      _markChatRead(client);
    });
    try {
      await showDialog<void>(
        context: context,
        builder: (context) => Dialog(
          insetPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 700, maxHeight: 650),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(9, 3, 9, 9),
              child: Column(
                children: [
                  Row(
                    children: [
                      const SizedBox(width: 7),
                      const Expanded(
                        child: Text(
                          '房间聊天',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                      IconButton(
                        tooltip: '关闭房间聊天',
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ],
                  ),
                  Expanded(child: _chat(client, liveCallStatus: true)),
                ],
              ),
            ),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _chatOpen = false);
    }
  }

  void _syncPresentation() {
    final inTable = _inTable;
    if (_wasInTable != inTable) {
      _wasInTable = inTable;
      if (_mobile) {
        _fullscreen = inTable;
        _presentMobile(inTable, _fullscreen);
      } else if (!inTable && _fullscreen) {
        unawaited(_setDesktopFullscreen(false));
      }
    }
    _syncMusic();
  }

  void _presentMobile(bool landscape, bool fullscreen) {
    _presenting = _presenting.then((_) async {
      if (!mounted) return;
      try {
        await SystemChrome.setPreferredOrientations(
          landscape
              ? const [
                  DeviceOrientation.landscapeLeft,
                  DeviceOrientation.landscapeRight,
                ]
              : const [],
        );
        if (Platform.isAndroid) {
          await _presentation.invokeMethod<void>('setFullscreen', fullscreen);
        } else {
          await SystemChrome.setEnabledSystemUIMode(
            SystemUiMode.manual,
            overlays: fullscreen ? const [] : SystemUiOverlay.values,
          );
        }
      } on Exception catch (error) {
        debugPrint('画面模式切换失败：$error');
      }
    });
  }

  Future<void> _setDesktopFullscreen(bool fullscreen) async {
    if (_changingDesktopFullscreen) return;
    _changingDesktopFullscreen = true;
    try {
      await windowManager.ensureInitialized();
      await windowManager.setFullScreen(fullscreen);
      _updateFullscreen(fullscreen);
      if (fullscreen && !_inTable) {
        await windowManager.setFullScreen(false);
        _updateFullscreen(false);
      }
    } on Exception {
      _showMessage('无法切换全屏。');
    } finally {
      _changingDesktopFullscreen = false;
    }
  }

  void _updateFullscreen(bool value) {
    if (mounted && value != _fullscreen) {
      setState(() => _fullscreen = value);
    }
  }

  @override
  void onWindowEnterFullScreen() => _updateFullscreen(true);

  @override
  void onWindowLeaveFullScreen() => _updateFullscreen(false);

  void _toggleFullscreen() {
    final next = !_fullscreen;
    if (_mobile) {
      _updateFullscreen(next);
      _presentMobile(true, next);
    } else {
      unawaited(_setDesktopFullscreen(next));
    }
  }

  void _toggleMusic() {
    setState(() => _musicOn = !_musicOn);
    _syncMusic();
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final client = _client;
    return PopScope(
      canPop: client == null,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) unawaited(_confirmLeave());
      },
      child: Scaffold(
        body: SafeArea(
          child: Column(
            children: [
              if (!_inTable)
                AppHeader(
                  connected: client?.connected,
                  onLeave: client == null || _busy ? null : _confirmLeave,
                ),
              if (_busy) const LinearProgressIndicator(minHeight: 2),
              Expanded(child: _body(client)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _body(RoomClient? client) {
    if (client == null) {
      return HomePage(
        nickname: _nickname,
        address: _address,
        rooms: _discovery.rooms,
        searching: _discovery.searching,
        searchUnavailable: _discovery.unavailable,
        joining: _busy,
        canScan: _canScan,
        onCreate: _create,
        onJoin: _join,
        onScan: _scan,
        onRefresh: _discovery.refresh,
        onNearby: (room) => _join(room.invite),
      );
    }
    if (client.endReason case final reason?) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(18),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 430),
            child: Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  const PanelHeading('房间已断开', icon: Icons.link_off_rounded),
                  const SizedBox(height: 12),
                  Text(reason),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: _busy ? null : _leave,
                    child: const Text('返回首页'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }
    if (!client.view.inTable) {
      return LobbyPage(
        client: client,
        chat: _chat(client),
        onInvite: _showInvite,
        onCall: _openCall,
        onCopyGame: (proposal) => _copyGameLink(client, proposal),
      );
    }
    return TablePage(
      view: client.view,
      connected: client.connected,
      onBid: client.bid,
      onPlay: client.play,
      onReset: client.resetRound,
      onMahjong: client.mahjong,
      onExchange: client.exchange,
      onAction: client.act,
      onChat: () => _openChat(client),
      onCall: _openCall,
      inCall: _call?.joined == true,
      unread: (client.messages.lastOrNull?.id ?? 0) > _readMessage,
      onLeave: _busy ? null : _confirmLeave,
      fullscreen: _fullscreen,
      onToggleFullscreen: _toggleFullscreen,
      musicOn: _musicOn,
      onToggleMusic: _toggleMusic,
    );
  }
}
