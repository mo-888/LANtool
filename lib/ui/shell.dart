import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:window_manager/window_manager.dart';

import '../game/mode.dart';
import '../room/client.dart';
import '../room/discovery.dart';
import '../room/invite.dart';
import '../room/server.dart';
import '../room/view.dart';
import 'background_music.dart';
import 'design.dart';
import 'home.dart';
import 'invitation.dart';
import 'lobby.dart';
import 'table.dart';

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
  late final StreamSubscription<void> _discoveryEvents;
  late final AppLifecycleListener _lifecycle;
  StreamSubscription<void>? _roomEvents;
  RoomServer? _server;
  RoomClient? _client;
  bool _busy = false;
  bool _foreground = true;
  bool _fullscreen = false;
  bool _musicOn = true;
  bool _wasInTable = false;
  bool _changingDesktopFullscreen = false;
  Future<void> _presenting = Future<void>.value();

  bool get _inTable {
    final client = _client;
    return client != null &&
        client.endReason == null &&
        client.view.phase != TablePhase.lobby;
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
    if (_server == null) _client?.setForeground(_foreground);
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

  Future<void> _create(GameMode mode) => _perform(() async {
    final nickname = cleanNickname(_nickname.text);
    final server = await RoomServer.open(nickname, mode: mode);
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
    client.setForeground(_foreground);
    _enter(client);
  });

  void _enter(RoomClient client) {
    _client = client;
    _roomEvents = client.changes.listen((_) {
      if (!mounted || _client != client) return;
      final notice = client.takeNotice();
      if (notice != null) _showMessage(notice);
      _syncAdvertisement();
      _syncPresentation();
      setState(() {});
    });
    _syncAdvertisement();
  }

  void _syncAdvertisement() {
    final server = _server;
    final client = _client;
    if (server != null &&
        client != null &&
        client.connected &&
        !client.view.hostPaused &&
        client.view.phase == TablePhase.lobby &&
        client.view.seats.any((seat) => seat == null)) {
      _discovery.advertise(
        roomId: server.roomId,
        port: server.port,
        nickname: client.view.seats[0]!.nickname,
        mode: client.view.mode,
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
      _address.text = invite.address;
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
        content: Text(isHost ? '其他玩家会断开连接，房间积分将清空。' : '你将退出当前牌桌。'),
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
    await _roomEvents?.cancel();
    _roomEvents = null;
    _server = null;
    _client = null;
    _syncAdvertisement();
    _syncPresentation();
    await client?.close();
    await server?.close();
    unawaited(_discovery.refresh());
  });

  void _syncMusic() {
    _music.update(
      _inTable && _foreground && _musicOn ? _client!.view.mode : null,
    );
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
    if (client.view.phase == TablePhase.lobby) {
      return LobbyPage(
        view: client.view,
        connected: client.connected,
        onInvite: _showInvite,
        onStart: client.startRound,
        onReady: client.setReady,
      );
    }
    return TablePage(
      view: client.view,
      connected: client.connected,
      onBid: client.bid,
      onPlay: client.play,
      onReset: client.resetRound,
      onMahjong: client.mahjong,
      onLeave: _busy ? null : _confirmLeave,
      fullscreen: _fullscreen,
      onToggleFullscreen: _toggleFullscreen,
      musicOn: _musicOn,
      onToggleMusic: _toggleMusic,
    );
  }
}
