import 'package:flutter/material.dart';

import '../room/client.dart';
import '../room/view.dart';
import 'design.dart';
import 'game_picker.dart';
import 'rules.dart';

class LobbyPage extends StatelessWidget {
  const LobbyPage({
    super.key,
    required this.client,
    required this.chat,
    required this.onInvite,
    required this.onCall,
    required this.onCopyGame,
  });

  final RoomClient client;
  final Widget chat;
  final VoidCallback onInvite;
  final VoidCallback onCall;
  final ValueChanged<int> onCopyGame;

  RoomView get view => client.view;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      final wide = bounds.maxWidth >= 890;
      final compact = bounds.maxHeight < 430;
      final proposal = _RoomSetup(
        client: client,
        onCopyGame: onCopyGame,
        compact: compact,
      );
      return Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1360),
          child: Padding(
            padding: EdgeInsets.all(compact ? 8 : 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '房间 ${view.roomId}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: compact ? 16 : 22,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Text(
                            client.connected
                                ? '${view.onlineCount} 人在线'
                                : '正在重新连接…',
                            style: const TextStyle(fontSize: 12, color: muted),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: '房间成员',
                      onPressed: () => _showMembers(context),
                      icon: const Icon(Icons.groups_outlined),
                    ),
                    if (view.isHost)
                      IconButton(
                        tooltip: '邀请好友',
                        onPressed: onInvite,
                        icon: const Icon(Icons.qr_code_rounded),
                      ),
                    IconButton(
                      tooltip: '语音和视频通话',
                      onPressed: client.connected ? onCall : null,
                      icon: Badge(
                        isLabelVisible: view.members.any(
                          (member) => member.inCall,
                        ),
                        label: Text(
                          '${view.members.where((member) => member.inCall).length}',
                        ),
                        child: const Icon(Icons.call_outlined),
                      ),
                    ),
                    if (view.isHost && view.phase == TablePhase.lobby)
                      IconButton(
                        tooltip: '选择游戏',
                        onPressed: client.connected
                            ? () => _choose(context)
                            : null,
                        icon: const Icon(Icons.sports_esports_outlined),
                      ),
                  ],
                ),
                SizedBox(height: compact ? 6 : 12),
                if (wide)
                  Expanded(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(child: chat),
                        const SizedBox(width: 14),
                        SizedBox(
                          width: 307,
                          child: ListView(
                            children: [
                              proposal,
                              const SizedBox(height: 12),
                              Panel(
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    const PanelHeading(
                                      '房间成员',
                                      icon: Icons.groups_outlined,
                                    ),
                                    const SizedBox(height: 8),
                                    for (final member in view.members)
                                      _memberRow(member.id),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  )
                else ...[
                  if (MediaQuery.viewInsetsOf(context).bottom == 0 &&
                      (!compact ||
                          (view.proposal != null &&
                              view.phase == TablePhase.lobby)))
                    proposal,
                  const SizedBox(height: 7),
                  Expanded(child: chat),
                ],
              ],
            ),
          ),
        ),
      );
    },
  );

  Future<void> _choose(BuildContext context) async {
    final selected = await pickGame(context, view.onlineCount);
    if (selected != null && context.mounted) {
      client.propose(selected.$1, selected.$2);
    }
  }

  Widget _memberRow(int id) {
    final member = view.members.firstWhere((item) => item.id == id);
    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      leading: Icon(
        member.camera
            ? Icons.videocam_outlined
            : member.inCall
            ? Icons.mic_none_rounded
            : Icons.person_outline_rounded,
        color: member.online ? lime : muted,
      ),
      title: Text(member.name, maxLines: 1, overflow: TextOverflow.ellipsis),
      trailing: Text(
        !member.online
            ? '离线'
            : id == 0
            ? '房主'
            : id == view.localMember
            ? '你'
            : '',
        style: const TextStyle(color: muted),
      ),
    );
  }

  Future<void> _showMembers(BuildContext context) => showDialog<void>(
    context: context,
    builder: (context) => StreamBuilder<void>(
      stream: client.changes,
      builder: (context, _) => AlertDialog(
        title: const Text('房间成员'),
        scrollable: true,
        content: SizedBox(
          width: 320,
          child: Column(
            children: [
              for (final member in view.members) _memberRow(member.id),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('关闭'),
          ),
        ],
      ),
    ),
  );
}

class _RoomSetup extends StatelessWidget {
  const _RoomSetup({
    required this.client,
    required this.onCopyGame,
    required this.compact,
  });
  final RoomClient client;
  final ValueChanged<int> onCopyGame;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final view = client.view;
    final mode = view.selectedMode;
    final joining = view.phase == TablePhase.lobby;
    final filled = view.seats.whereType<SeatView>().length;
    final proposal = view.proposal;
    return Panel(
      padding: EdgeInsets.all(compact ? 8 : 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PanelHeading(
            mode?.label ?? '游戏',
            icon: mode == null
                ? Icons.sports_esports_outlined
                : gameCategoryIcon(mode.category),
            trailing: mode == null
                ? null
                : Text(
                    '$filled / ${view.seats.length}',
                    style: const TextStyle(color: muted),
                  ),
          ),
          const SizedBox(height: 5),
          if (mode == null)
            Text(
              view.isHost ? '邀请好友进房，再选择游戏。' : '房主发出游戏邀请后，可在房间内入座。',
              style: const TextStyle(color: muted, fontSize: 13),
            )
          else ...[
            if (!compact)
              Wrap(
                spacing: 5,
                runSpacing: 4,
                children: [
                  for (final (index, seat) in view.seats.indexed)
                    StatusPill(
                      label: seat?.nickname ?? '${index + 1} 号空座',
                      color: seat?.connected == true
                          ? (seat!.ready ? lime : gold)
                          : muted,
                    ),
                ],
              ),
            const SizedBox(height: 4),
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 6,
              runSpacing: 2,
              children: [
                if (joining && view.isHost)
                  FilledButton(
                    onPressed: client.connected && view.canStart
                        ? client.startRound
                        : null,
                    child: const Text('开始游戏'),
                  ),
                if (joining && !view.isHost && proposal != null)
                  if (!view.seated || !view.seats[view.localSeat]!.ready)
                    FilledButton.tonal(
                      onPressed:
                          client.connected &&
                              (view.seated || filled < view.seats.length)
                          ? () => client.joinGame(proposal)
                          : null,
                      child: Text(view.seated ? '准备' : '点击入座'),
                    )
                  else
                    TextButton(
                      onPressed: client.connected ? client.leaveGame : null,
                      child: const Text('退出座位'),
                    ),
                if (!joining)
                  const Text('游戏进行中', style: TextStyle(color: lime)),
                if (joining && proposal != null)
                  IconButton(
                    tooltip: '复制游戏链接',
                    onPressed: () => onCopyGame(proposal),
                    icon: const Icon(Icons.link_rounded, size: 20),
                  ),
                IconButton(
                  tooltip: '游戏规则',
                  onPressed: () => showRules(context, mode),
                  icon: const Icon(Icons.help_outline_rounded, size: 20),
                ),
                if (joining && view.isHost && proposal != null)
                  IconButton(
                    tooltip: '取消游戏邀请',
                    onPressed: client.connected ? client.cancelGame : null,
                    icon: const Icon(Icons.close_rounded, size: 20),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
