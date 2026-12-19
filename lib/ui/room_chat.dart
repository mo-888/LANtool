import 'dart:async';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:video_player/video_player.dart';

import '../room/client.dart';
import '../room/invite.dart';
import '../room/message.dart';
import '../room/view.dart';
import 'design.dart';

const _androidFiles = MethodChannel('lantool/files');

const _videoTypes = XTypeGroup(
  label: '视频',
  extensions: ['mp4', 'mov', 'm4v', 'webm', 'mkv', 'avi'],
  mimeTypes: ['video/*'],
  uniformTypeIdentifiers: ['public.movie'],
);

class RoomChat extends StatelessWidget {
  const RoomChat({
    super.key,
    required this.client,
    required this.onCopyGame,
    required this.inCall,
    this.onVoiceRecordingChanged,
  });
  final RoomClient client;
  final ValueChanged<int> onCopyGame;
  final bool inCall;
  final ValueChanged<bool>? onVoiceRecordingChanged;

  @override
  Widget build(BuildContext context) =>
      _ChatBody(key: ObjectKey(client), chat: this);
}

class _ChatBody extends StatefulWidget {
  const _ChatBody({super.key, required this.chat});
  final RoomChat chat;
  @override
  State<_ChatBody> createState() => _ChatBodyState();
}

class _ChatBodyState extends State<_ChatBody> with WidgetsBindingObserver {
  final _input = TextEditingController();
  RoomClient get client => widget.chat.client;
  Future<void>? _pending;
  String? _busy;
  Directory? _tempDir;
  AudioRecorder? _recorder;
  AudioPlayer? _audio;
  StreamSubscription<void>? _audioEvents;
  VideoPlayerController? _video;
  int? _mediaId;
  bool _mic = false, _recording = false, _closing = false;
  Timer? _timer;
  bool get alive => mounted && !_closing;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused && _recording) _finishRecord(false);
  }

  @override
  void didUpdateWidget(covariant _ChatBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.chat.inCall && !oldWidget.chat.inCall && _recording) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (alive && _recording) _finishRecord(false);
      });
    }
  }

  void _notice(String message) {
    if (alive) {
      ScaffoldMessenger.maybeOf(
        context,
      )?.showSnackBar(SnackBar(content: Text(message)));
    }
  }

  void _run(
    String status,
    Future<void> Function() action, {
    bool finishing = false,
  }) {
    if (!alive || _busy != null || (_recording && !finishing)) return;
    setState(() => _busy = status);
    _pending = () async {
      try {
        await action();
      } catch (error) {
        _notice('$status失败 · $error');
      } finally {
        if (alive) setState(() => _busy = null);
      }
    }();
  }

  Future<File> _temp(String leaf) async {
    final dir = _tempDir ??= await Directory.systemTemp.createTemp(
      'lantool-chat-',
    );
    return File('${dir.path}${Platform.pathSeparator}$leaf');
  }

  Future<void> _pick(bool video) async {
    final picked = await openFile(
      acceptedTypeGroups: video ? [_videoTypes] : [],
    );
    if (picked == null || !alive) return;
    final bytes = await picked.length();
    if (!alive) return;
    await client.upload(
      picked.openRead(),
      name: picked.name,
      bytes: bytes,
      kind: video ? MessageKind.video : MessageKind.file,
    );
  }

  Future<File> _reserve(Directory directory, String name) async {
    final dot = name.lastIndexOf('.');
    final stem = dot > 0 ? name.substring(0, dot) : name;
    final ext = dot > 0 ? name.substring(dot) : '';
    await directory.create(recursive: true);
    for (var i = 0; ; i++) {
      final filename = i == 0 ? name : '$stem ($i)$ext';
      final file = File('${directory.path}${Platform.pathSeparator}$filename');
      try {
        return await file.create(exclusive: true);
      } on FileSystemException {
        if (await FileSystemEntity.type(file.path, followLinks: false) ==
            FileSystemEntityType.notFound) {
          rethrow;
        }
      }
    }
  }

  Future<void> _save(RoomMessage message) async {
    final name = cleanAttachmentName(message.fileName ?? '附件');
    final File destination;
    if (Platform.isAndroid) {
      final temp = await _temp('download-${message.id}');
      try {
        await client.download(message, temp);
        if (!alive) return;
        final saved = await _androidFiles.invokeMethod<bool>('save', {
          'name': name,
          'path': temp.absolute.path,
        });
        if (saved == true) _notice('附件已保存。');
      } finally {
        if (await temp.exists()) await temp.delete();
      }
      return;
    }
    if (Platform.isIOS) {
      final directory = await getApplicationDocumentsDirectory();
      destination = await _reserve(
        Directory('${directory.path}${Platform.pathSeparator}LANtool'),
        name,
      );
    } else {
      final location = await getSaveLocation(suggestedName: name);
      if (location == null || !alive) return;
      final chosen = File(location.path);
      destination = await _reserve(chosen.parent, chosen.uri.pathSegments.last);
    }
    var saved = false;
    try {
      if (!alive) return;
      await client.download(message, destination);
      saved = true;
      _notice('已保存到 ${destination.path}');
    } finally {
      if (!saved && await destination.exists()) await destination.delete();
    }
  }

  void _setMic(bool value) {
    if (_mic == value) return;
    _mic = value;
    if (alive) widget.chat.onVoiceRecordingChanged?.call(value);
  }

  Future<void> _startRecord() async {
    await _stopMedia();
    if (!alive || widget.chat.inCall) return;
    _setMic(true);
    try {
      final recorder = _recorder ??= AudioRecorder();
      if (!await recorder.hasPermission()) {
        throw const RoomException('请允许使用麦克风。');
      }
      final file = await _temp('voice.wav');
      if (!alive || widget.chat.inCall) return;
      await recorder.start(
        const RecordConfig(
          encoder: AudioEncoder.wav,
          sampleRate: 16000,
          numChannels: 1,
        ),
        path: file.path,
      );
      if (!alive || widget.chat.inCall) {
        await recorder.cancel();
        return;
      }
      setState(() => _recording = true);
      _timer = Timer(const Duration(seconds: 60), () => _finishRecord(true));
    } finally {
      if (!_recording) _setMic(false);
    }
  }

  void _finishRecord(bool send) {
    if (!_recording) return;
    _run(send ? '发送语音' : '取消录音', () async {
      _timer?.cancel();
      final file = await _temp('voice.wav');
      try {
        if (send) {
          final path = await _recorder!.stop();
          if (path == null) throw const RoomException('录音为空。');
          _setMic(false);
          if (!alive) return;
          await client.upload(
            file.openRead(),
            name: '语音.wav',
            bytes: await file.length(),
            kind: MessageKind.voice,
          );
        } else {
          await _recorder!.cancel();
        }
      } finally {
        _recording = false;
        _setMic(false);
        if (await file.exists()) await file.delete();
      }
    }, finishing: true);
  }

  Future<void> _stopMedia() async {
    final audio = _audio;
    final video = _video;
    final sub = _audioEvents;
    _audio = null;
    _video = null;
    _audioEvents = null;
    _mediaId = null;
    await sub?.cancel();
    await audio?.dispose();
    await video?.dispose();
  }

  Future<void> _play(RoomMessage message) async {
    final stop = _mediaId == message.id;
    await _stopMedia();
    if (stop || !alive) return;
    final voice = message.kind == MessageKind.voice;
    final suffix = (message.fileName ?? '').split('.').last.toLowerCase();
    final ext = voice
        ? 'wav'
        : _videoTypes.extensions!.contains(suffix)
        ? suffix
        : 'mp4';
    final file = await _temp('media-${message.id}.$ext');
    if (!alive) return;
    if (!await file.exists()) await client.download(message, file);
    if (!alive) return;
    _mediaId = message.id;
    try {
      if (voice) {
        final player = _audio = AudioPlayer();
        _audioEvents = player.onPlayerComplete.listen(
          (_) {
            if (alive && identical(player, _audio)) {
              setState(() => _mediaId = null);
            }
          },
          onError: (Object error) {
            if (alive && identical(player, _audio)) {
              setState(() => _mediaId = null);
              _notice('语音播放失败 · $error');
            }
          },
        );
        await player.play(DeviceFileSource(file.path, mimeType: 'audio/wav'));
      } else if (Platform.isWindows || Platform.isLinux) {
        final exe = Platform.isWindows
            ? '${Platform.environment['SystemRoot'] ?? r'C:\Windows'}\\explorer.exe'
            : '/usr/bin/xdg-open';
        final process = await Process.start(exe, [
          file.absolute.path,
        ], mode: ProcessStartMode.normal);
        unawaited(process.stdout.drain<void>());
        unawaited(process.stderr.drain<void>());
        unawaited(
          process.exitCode.then((code) {
            if (code != 0 && !(Platform.isWindows && code == 1)) {
              _notice('系统播放器未能打开视频。');
            }
          }),
        );
        _mediaId = null;
      } else {
        final controller = _video = VideoPlayerController.file(file);
        await controller.initialize();
        if (alive) await controller.play();
      }
    } catch (_) {
      await _stopMedia();
      rethrow;
    }
  }

  @override
  void dispose() {
    _closing = true;
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    final notify = _mic ? widget.chat.onVoiceRecordingChanged : null;
    // A parent may be removing its chat pane during build.
    if (notify != null) scheduleMicrotask(() => notify(false));
    _input.dispose();
    unawaited(_cleanup());
    super.dispose();
  }

  Future<void> _cleanup() async {
    await _pending;
    try {
      await _stopMedia();
    } finally {
      try {
        await _recorder?.dispose();
      } finally {
        final dir = _tempDir;
        if (dir != null && await dir.exists()) {
          await dir.delete(recursive: true);
        }
      }
    }
  }

  void _send() {
    final text = _input.text.trim();
    if (text.isEmpty || !client.connected) return;
    if (text.length > 1800) {
      _notice('消息最多 1800 个字符。');
      return;
    }
    client.sendText(text);
    _input.clear();
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<void>(
    stream: client.changes,
    builder: (context, _) {
      final messages = client.messages;
      final can = client.connected && _busy == null && !_recording;
      return Column(
        children: [
          Expanded(
            child: messages.isEmpty
                ? const Center(
                    child: Text('暂无消息', style: TextStyle(color: muted)),
                  )
                : ListView.builder(
                    reverse: true,
                    padding: const EdgeInsets.all(8),
                    itemCount: messages.length,
                    itemBuilder: (context, i) =>
                        _bubble(messages[messages.length - 1 - i], can),
                  ),
          ),
          if (_video case final video?)
            Flexible(
              child: _VideoPreview(
                controller: video,
                onClose: () => _run('关闭视频', _stopMedia),
              ),
            ),
          if (_busy != null)
            Semantics(
              liveRegion: true,
              child: Text(
                _busy!,
                style: const TextStyle(color: muted, fontSize: 12),
              ),
            ),
          if (_recording)
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Flexible(child: Text('录音中 · 最长 60 秒')),
                IconButton(
                  tooltip: '取消录音',
                  onPressed: _busy == null ? () => _finishRecord(false) : null,
                  icon: const Icon(Icons.close),
                ),
                IconButton(
                  tooltip: '发送语音',
                  onPressed: _busy == null ? () => _finishRecord(true) : null,
                  icon: const Icon(Icons.send),
                ),
              ],
            )
          else
            Row(
              children: [
                PopupMenuButton<String>(
                  tooltip: '添加附件',
                  enabled: can,
                  icon: const Icon(Icons.add_circle_outline),
                  onSelected: (v) {
                    if (v == 'voice') {
                      _run('启动录音', _startRecord);
                    } else {
                      _run('发送附件', () => _pick(v == 'video'));
                    }
                  },
                  itemBuilder: (_) => [
                    const PopupMenuItem(value: 'file', child: Text('发送文件')),
                    const PopupMenuItem(value: 'video', child: Text('发送视频')),
                    PopupMenuItem(
                      value: 'voice',
                      enabled: !widget.chat.inCall,
                      child: Text(widget.chat.inCall ? '通话中无法录音' : '录制语音'),
                    ),
                  ],
                ),
                Expanded(
                  child: TextField(
                    controller: _input,
                    enabled: client.connected,
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) => _send(),
                    decoration: const InputDecoration(
                      hintText: '发送消息',
                      isDense: true,
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: '发送消息',
                  onPressed: client.connected ? _send : null,
                  icon: const Icon(Icons.send_rounded),
                ),
              ],
            ),
        ],
      );
    },
  );

  Widget _bubble(RoomMessage m, bool can) {
    final mine = m.author == client.view.localMember;
    final time = MaterialLocalizations.of(
      context,
    ).formatTimeOfDay(TimeOfDay.fromDateTime(m.timestamp.toLocal()));
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        constraints: const BoxConstraints(maxWidth: 520),
        decoration: BoxDecoration(
          color: mine ? surfaceRaised : surface,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${m.name}  ·  $time',
              style: const TextStyle(fontSize: 11, color: muted),
            ),
            if (m.kind == MessageKind.text)
              SelectableText(m.text ?? '')
            else if (m.kind == MessageKind.game)
              _invitation(m)
            else ...[
              Text(
                m.fileName ?? '附件',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    _size(m.bytes ?? 0),
                    style: const TextStyle(color: muted, fontSize: 12),
                  ),
                  if (m.kind == MessageKind.voice ||
                      m.kind == MessageKind.video)
                    IconButton(
                      tooltip: _mediaId == m.id
                          ? '停止播放'
                          : m.kind == MessageKind.voice
                          ? '播放语音'
                          : '播放视频',
                      onPressed: can
                          ? () => _run('播放附件', () => _play(m))
                          : null,
                      icon: Icon(
                        _mediaId == m.id
                            ? Icons.stop_circle_outlined
                            : Icons.play_circle_outline,
                      ),
                    ),
                  IconButton(
                    tooltip: '保存附件',
                    onPressed: can ? () => _run('保存附件', () => _save(m)) : null,
                    icon: const Icon(Icons.download_outlined),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _invitation(RoomMessage m) {
    final view = client.view;
    final id = m.proposal;
    final current =
        id != null && view.proposal == id && view.phase == TablePhase.lobby;
    final available = current && client.connected;
    final seated = view.seated;
    final ready = seated && view.seats[view.localSeat]?.ready == true;
    final full = view.seats.every((s) => s != null);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${m.mode?.title ?? "游戏"} · ${m.players ?? 0} 人',
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            TextButton(
              onPressed: available && !ready && (seated || !full)
                  ? () {
                      if (client.view.phase == TablePhase.lobby &&
                          client.view.proposal == id) {
                        client.joinGame(id);
                      }
                    }
                  : null,
              child: Text(
                !current
                    ? '邀请已结束'
                    : ready
                    ? '已准备'
                    : seated
                    ? '准备'
                    : full
                    ? '座位已满'
                    : '接受邀请',
              ),
            ),
            IconButton(
              tooltip: '复制游戏邀请',
              onPressed: available ? () => widget.chat.onCopyGame(id) : null,
              icon: const Icon(Icons.copy_outlined, size: 18),
            ),
          ],
        ),
      ],
    );
  }

  String _size(int n) => n < 1024
      ? '$n B'
      : n < 1024 * 1024
      ? '${(n / 1024).toStringAsFixed(1)} KB'
      : '${(n / (1024 * 1024)).toStringAsFixed(1)} MB';
}

class _VideoPreview extends StatelessWidget {
  const _VideoPreview({required this.controller, required this.onClose});
  final VideoPlayerController controller;
  final VoidCallback onClose;
  @override
  Widget build(BuildContext context) =>
      ValueListenableBuilder<VideoPlayerValue>(
        valueListenable: controller,
        builder: (context, value, _) => Row(
          children: [
            Expanded(
              child: value.hasError
                  ? Text('视频播放失败 · ${value.errorDescription ?? "无法解码"}')
                  : Center(
                      child: AspectRatio(
                        aspectRatio: value.aspectRatio,
                        child: VideoPlayer(controller),
                      ),
                    ),
            ),
            IconButton(
              onPressed: onClose,
              tooltip: '关闭视频',
              icon: const Icon(Icons.close),
            ),
          ],
        ),
      );
}
