import 'package:flutter/material.dart';

import '../game/mode.dart';
import '../room/view.dart';
import 'design.dart';
import 'rules.dart';

class LobbyPage extends StatelessWidget {
  const LobbyPage({
    super.key,
    required this.view,
    required this.connected,
    required this.onInvite,
    required this.onStart,
    required this.onReady,
  });

  final RoomView view;
  final bool connected;
  final VoidCallback onInvite;
  final VoidCallback onStart;
  final ValueChanged<bool> onReady;

  @override
  Widget build(BuildContext context) {
    final ready = view.seats[view.localSeat]!.ready;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 840),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 9),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 7,
                children: [
                  Text(
                    view.mode.label,
                    style: const TextStyle(
                      fontSize: 27,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  StatusPill(label: '房间 ${view.roomId}', color: lime),
                ],
              ),
              const SizedBox(height: 17),
              Panel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    PanelHeading(
                      '玩家座位',
                      icon: Icons.groups_outlined,
                      trailing: Text(
                        '${view.seats.whereType<SeatView>().length} / ${view.seats.length}',
                        style: const TextStyle(color: muted),
                      ),
                    ),
                    const SizedBox(height: 15),
                    for (var i = 0; i < view.seats.length; i++) ...[
                      if (i > 0) const SizedBox(height: 9),
                      _LobbySeat(
                        seat: view.seats[i],
                        index: i,
                        local: i == view.localSeat,
                        team: view.mode == GameMode.fastFour
                            ? fastTeamName(i)
                            : null,
                      ),
                    ],
                    const SizedBox(height: 19),
                    Text(
                      !connected
                          ? '正在尝试重新连接房主。'
                          : view.hostPaused
                          ? '请等待房主回到应用。'
                          : view.isHost
                          ? (view.canStart
                                ? '玩家已就绪，可以发牌。'
                                : '${view.seats.length} 位玩家都准备好后即可开始。')
                          : (ready ? '已准备，等待房主开始。' : '入座成功，准备好就可以开始。'),
                      style: const TextStyle(color: muted, fontSize: 14),
                    ),
                    const SizedBox(height: 14),
                    Wrap(
                      spacing: 9,
                      runSpacing: 9,
                      children: [
                        if (view.isHost) ...[
                          FilledButton.icon(
                            onPressed: view.canStart && connected
                                ? onStart
                                : null,
                            icon: const Icon(Icons.play_arrow_rounded),
                            label: Text(view.mode.isMahjong ? '开始摸牌' : '开始发牌'),
                          ),
                          OutlinedButton.icon(
                            onPressed: onInvite,
                            icon: const Icon(Icons.qr_code_rounded, size: 19),
                            label: const Text('邀请好友'),
                          ),
                        ] else
                          FilledButton.icon(
                            onPressed: connected ? () => onReady(!ready) : null,
                            icon: Icon(
                              ready ? Icons.undo_rounded : Icons.check_rounded,
                            ),
                            label: Text(ready ? '取消准备' : '准备'),
                          ),
                        TextButton.icon(
                          onPressed: () => showRules(context, view.mode),
                          icon: const Icon(
                            Icons.help_outline_rounded,
                            size: 19,
                          ),
                          label: const Text('规则'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LobbySeat extends StatelessWidget {
  const _LobbySeat({
    required this.seat,
    required this.index,
    required this.local,
    this.team,
  });
  final SeatView? seat;
  final int index;
  final bool local;
  final String? team;

  @override
  Widget build(BuildContext context) {
    final player = seat;
    final color = player?.connected != true
        ? muted
        : player!.ready
        ? lime
        : gold;
    return Container(
      decoration: BoxDecoration(
        color: backdrop,
        border: Border.all(color: line),
        borderRadius: BorderRadius.circular(12),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
      child: Row(
        children: [
          CircleAvatar(
            radius: 18,
            backgroundColor: surfaceRaised,
            foregroundColor: color,
            child: Icon(
              player == null
                  ? Icons.person_add_alt_1_outlined
                  : Icons.person_outline_rounded,
              size: 19,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              player == null
                  ? '空座位'
                  : '${player.nickname}${local ? '（你）' : ''}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
          if (team != null) ...[
            Text(
              team!,
              style: TextStyle(color: index.isEven ? lime : gold, fontSize: 12),
            ),
            const SizedBox(width: 6),
          ],
          if (index == 0) ...[
            const Text('房主', style: TextStyle(color: muted, fontSize: 12)),
            const SizedBox(width: 6),
          ],
          StatusPill(
            label: player == null
                ? '等待加入'
                : !player.connected
                ? '离线'
                : player.ready
                ? '已准备'
                : '未准备',
            color: color,
          ),
        ],
      ),
    );
  }
}
