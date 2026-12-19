import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

import '../room/call.dart';
import '../room/message.dart';
import 'design.dart';

Future<void> showRoomCall(
  BuildContext context,
  RoomCall call, {
  required bool recording,
}) => showDialog<void>(
  context: context,
  builder: (context) => ListenableBuilder(
    listenable: call,
    builder: (context, _) {
      final participants = call.client.view.members
          .where((member) => member.inCall)
          .toList();
      return AlertDialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        titlePadding: const EdgeInsets.fromLTRB(18, 13, 8, 3),
        contentPadding: const EdgeInsets.fromLTRB(18, 8, 18, 8),
        actionsPadding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
        title: Row(
          children: [
            const Expanded(child: Text('房间通话')),
            IconButton(
              tooltip: '关闭通话面板',
              onPressed: () => Navigator.pop(context),
              icon: const Icon(Icons.close_rounded),
            ),
          ],
        ),
        content: SizedBox(
          width: 640,
          height: math.min(
            360,
            math.max(70, MediaQuery.sizeOf(context).height - 157),
          ),
          child: !call.joined
              ? Center(
                  child: Text(
                    call.error ??
                        (recording
                            ? '语音消息正在录制。发送或取消后可以加入通话。'
                            : participants.isEmpty
                            ? '选择语音或视频加入通话。'
                            : '${participants.map((member) => member.name).join('、')} 正在通话'),
                    textAlign: TextAlign.center,
                    style: TextStyle(color: call.error == null ? muted : gold),
                  ),
                )
              : Column(
                  children: [
                    if (call.error case final error?)
                      Text(
                        error,
                        style: const TextStyle(color: gold, fontSize: 12),
                      ),
                    Expanded(
                      child: LayoutBuilder(
                        builder: (context, size) {
                          final count =
                              1 +
                              participants
                                  .where(
                                    (member) =>
                                        member.id !=
                                        call.client.view.localMember,
                                  )
                                  .length;
                          final columns = size.maxWidth >= 445
                              ? math.min(3, count)
                              : math.min(2, count);
                          final rows = (count + columns - 1) ~/ columns;
                          return GridView.count(
                            crossAxisCount: columns,
                            crossAxisSpacing: 5,
                            mainAxisSpacing: 5,
                            mainAxisExtent: math.max(
                              40,
                              (size.maxHeight - (rows - 1) * 5) / rows,
                            ),
                            children: [
                              _Participant(
                                name: '你',
                                video: call.localVideo,
                                status: call.muted ? '已静音' : '麦克风开启',
                                mirror: true,
                              ),
                              for (final member in participants)
                                if (member.id != call.client.view.localMember)
                                  _remote(call, member),
                            ],
                          );
                        },
                      ),
                    ),
                  ],
                ),
        ),
        actions: [
          if (call.busy)
            const SizedBox.square(
              dimension: 17,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          if (!call.joined) ...[
            OutlinedButton.icon(
              onPressed: call.busy || recording || !call.client.connected
                  ? null
                  : () => call.join(video: false),
              icon: const Icon(Icons.call_outlined, size: 17),
              label: const Text('加入语音'),
            ),
            FilledButton.icon(
              onPressed: call.busy || recording || !call.client.connected
                  ? null
                  : () => call.join(video: true),
              icon: const Icon(Icons.videocam_outlined, size: 17),
              label: const Text('加入视频'),
            ),
          ] else ...[
            IconButton(
              tooltip: call.muted ? '开启麦克风' : '静音',
              onPressed: call.busy ? null : call.toggleMute,
              icon: Icon(
                call.muted ? Icons.mic_off_outlined : Icons.mic_none_outlined,
              ),
            ),
            IconButton(
              tooltip: call.camera ? '关闭摄像头' : '开启摄像头',
              onPressed: call.busy
                  ? null
                  : () => call.join(video: !call.camera),
              icon: Icon(
                call.camera
                    ? Icons.videocam_outlined
                    : Icons.videocam_off_outlined,
              ),
            ),
            FilledButton.tonalIcon(
              onPressed: call.busy ? null : call.leave,
              icon: const Icon(Icons.call_end_rounded, size: 17),
              label: const Text('退出通话'),
            ),
          ],
        ],
      );
    },
  ),
);

Widget _remote(RoomCall call, RoomMember member) => _Participant(
  name: member.name,
  video: call.videoFor(member.id),
  status: call.connectedTo(member.id)
      ? (member.camera ? '视频已连接' : '语音已连接')
      : '正在连接',
);

class _Participant extends StatelessWidget {
  const _Participant({
    required this.name,
    this.video,
    required this.status,
    this.mirror = false,
  });
  final String name;
  final RTCVideoRenderer? video;
  final String status;
  final bool mirror;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(8),
    child: ColoredBox(
      color: backdrop,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (video case final renderer?)
            RTCVideoView(renderer, mirror: mirror)
          else
            const Center(
              child: Icon(Icons.person_outline_rounded, color: muted),
            ),
          Align(
            alignment: Alignment.bottomLeft,
            child: DecoratedBox(
              decoration: const BoxDecoration(color: Color(0xC8202824)),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                child: Text(
                  '$name · $status',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: ink, fontSize: 10),
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
