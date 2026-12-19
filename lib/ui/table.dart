import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../game/cards.dart';
import '../room/view.dart';
import 'design.dart';

class TablePage extends StatefulWidget {
  const TablePage({
    super.key,
    required this.view,
    required this.connected,
    required this.onBid,
    required this.onPlay,
    required this.onReset,
  });
  final RoomView view;
  final bool connected;
  final ValueChanged<int> onBid;
  final ValueChanged<List<int>> onPlay;
  final VoidCallback onReset;

  @override
  State<TablePage> createState() => _TablePageState();
}

class _TablePageState extends State<TablePage> {
  final _selected = <int>{};

  @override
  void didUpdateWidget(TablePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    final old = oldWidget.view;
    final view = widget.view;
    if (old.dealNumber != view.dealNumber ||
        old.roundNumber != view.roundNumber ||
        old.turn != view.turn) {
      _selected.clear();
    } else {
      _selected.removeWhere((card) => !view.hand.contains(card));
    }
  }

  @override
  Widget build(BuildContext context) {
    final view = widget.view;
    final myTurn = widget.connected && view.myTurn;
    final status = !widget.connected
        ? '正在重新连接房主'
        : view.hostPaused && view.active
        ? '房主切到了后台，牌局暂停'
        : view.paused
        ? '有玩家掉线，牌局暂停'
        : view.phase == TablePhase.finished
        ? '本局已结算'
        : view.turn == view.localSeat
        ? (view.phase == TablePhase.bidding ? '轮到你叫分' : '轮到你出牌')
        : '等待 ${view.seats[view.turn!]?.nickname ?? '玩家'}${view.phase == TablePhase.bidding ? '叫分' : '出牌'}';
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 13, 16, 23),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1000),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '第 ${view.roundNumber} 局',
                      style: const TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  if (view.active && view.landlord != null)
                    StatusPill(
                      label: '${view.highBid} 分 × ${view.multiplier}',
                      color: gold,
                    ),
                  IconButton(
                    onPressed: () => showRules(context),
                    tooltip: '游戏规则',
                    icon: const Icon(Icons.help_outline_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 7),
              _Felt(view: view, status: status),
              const SizedBox(height: 13),
              if (view.phase == TablePhase.finished)
                _Results(
                  view: view,
                  onReset: widget.connected ? widget.onReset : null,
                )
              else
                Panel(
                  padding: const EdgeInsets.fromLTRB(13, 12, 13, 13),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              '我的手牌 · ${view.hand.length} 张',
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 15,
                              ),
                            ),
                          ),
                          if (view.landlord != null)
                            StatusPill(
                              label: view.landlord == view.localSeat
                                  ? '地主'
                                  : '农民',
                              color: view.landlord == view.localSeat
                                  ? gold
                                  : lime,
                            ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      _Hand(
                        cards: view.hand,
                        selected: _selected,
                        onCard: view.phase == TablePhase.playing && myTurn
                            ? _toggle
                            : null,
                      ),
                      const SizedBox(height: 12),
                      if (view.phase == TablePhase.bidding)
                        Wrap(
                          spacing: 7,
                          runSpacing: 7,
                          children: [
                            OutlinedButton(
                              onPressed: myTurn ? () => widget.onBid(0) : null,
                              child: const Text('不叫'),
                            ),
                            for (var bid = 1; bid <= 3; bid++)
                              FilledButton.tonal(
                                onPressed: myTurn && view.highBid < bid
                                    ? () => widget.onBid(bid)
                                    : null,
                                child: Text('$bid 分'),
                              ),
                          ],
                        )
                      else
                        Wrap(
                          spacing: 7,
                          runSpacing: 7,
                          children: [
                            OutlinedButton(
                              onPressed: myTurn && view.lastCombination != null
                                  ? () => widget.onPlay([])
                                  : null,
                              child: const Text('不出'),
                            ),
                            OutlinedButton(
                              onPressed: myTurn ? _suggest : null,
                              child: const Text('提示'),
                            ),
                            FilledButton(
                              onPressed: myTurn && _selected.isNotEmpty
                                  ? () => widget.onPlay(_selected.toList())
                                  : null,
                              child: const Text('出牌'),
                            ),
                          ],
                        ),
                      if (view.isHost &&
                          view.paused &&
                          view.seats.any(
                            (seat) => seat?.connected != true,
                          )) ...[
                        const SizedBox(height: 9),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton(
                            onPressed: widget.connected ? _confirmReset : null,
                            child: const Text('结束本局并返回准备大厅'),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  void _toggle(int card) => setState(() {
    if (!_selected.add(card)) _selected.remove(card);
  });

  void _suggest() {
    final view = widget.view;
    final suggestion = suggestPlay(view.hand, view.lastCombination);
    if (suggestion.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('没有能压过的牌，可以选择不出。')));
    }
    setState(
      () => _selected
        ..clear()
        ..addAll(suggestion),
    );
  }

  Future<void> _confirmReset() async {
    final accepted = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('结束本局？'),
        content: const Text('本局不计分，在线玩家会回到准备大厅。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('继续等待'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('结束本局'),
          ),
        ],
      ),
    );
    if (mounted && accepted == true) widget.onReset();
  }
}

class _Felt extends StatelessWidget {
  const _Felt({required this.view, required this.status});
  final RoomView view;
  final String status;

  @override
  Widget build(BuildContext context) {
    final first = (view.localSeat + 1) % 3;
    final second = (view.localSeat + 2) % 3;
    return Container(
      padding: const EdgeInsets.fromLTRB(11, 11, 11, 15),
      decoration: BoxDecoration(
        gradient: const RadialGradient(
          radius: 1.1,
          colors: [Color(0xFF335C45), Color(0xFF203B30)],
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFF496C57)),
      ),
      child: Column(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _Opponent(view: view, seat: first),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _Opponent(view: view, seat: second),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (view.phase != TablePhase.finished) ...[
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('底牌', style: TextStyle(color: muted, fontSize: 12)),
                const SizedBox(width: 6),
                for (var i = 0; i < 3; i++) ...[
                  if (i != 0) const SizedBox(width: 4),
                  CardFace(
                    card: i < view.bottom.length ? view.bottom[i] : null,
                    width: 26,
                  ),
                ],
              ],
            ),
            const SizedBox(height: 10),
            if (view.lastCards.isNotEmpty)
              Column(
                children: [
                  Text(
                    '${view.seats[view.lastPlayer!]?.nickname ?? '玩家'} · ${view.lastCombination!.kind.label}',
                    style: const TextStyle(
                      color: ink,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 5),
                  _PlayedCards(cards: view.lastCards),
                  const SizedBox(height: 8),
                ],
              )
            else if (view.phase == TablePhase.playing)
              const Padding(
                padding: EdgeInsets.only(bottom: 9),
                child: Text(
                  '等待这一轮的首手牌',
                  style: TextStyle(color: muted, fontSize: 12),
                ),
              ),
          ],
          Text(
            status,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: view.paused ? gold : lime,
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _Opponent extends StatelessWidget {
  const _Opponent({required this.view, required this.seat});
  final RoomView view;
  final int seat;

  @override
  Widget build(BuildContext context) {
    final player = view.seats[seat];
    final current = view.active && view.turn == seat && !view.paused;
    final bid = view.bids[seat];
    final role = view.landlord == null
        ? ''
        : view.landlord == seat
        ? '地主 · '
        : '农民 · ';
    final extra = player?.connected != true
        ? '离线'
        : view.trickPasses.contains(seat)
        ? '不出'
        : view.phase == TablePhase.bidding && bid != null
        ? (bid == 0 ? '不叫' : '$bid 分')
        : '$role${view.counts[seat]} 张';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFF1C3328),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: current ? lime : const Color(0xFF4C6B58)),
      ),
      child: Row(
        children: [
          Icon(
            current
                ? Icons.play_circle_outline_rounded
                : Icons.person_outline_rounded,
            size: 19,
            color: current ? lime : muted,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  player?.nickname ?? '空座位',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 3),
                Text(
                  extra,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11, color: current ? lime : muted),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PlayedCards extends StatelessWidget {
  const _PlayedCards({required this.cards});
  final List<int> cards;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      const width = 35.0;
      final step = math.min(
        37.0,
        (bounds.maxWidth - width) / math.max(1, cards.length - 1),
      );
      return SizedBox(
        width: width + step * (cards.length - 1),
        height: width * 1.37,
        child: Stack(
          children: [
            for (var i = 0; i < cards.length; i++)
              Positioned(
                left: step * i,
                child: CardFace(card: cards[i], width: width),
              ),
          ],
        ),
      );
    },
  );
}

class _Hand extends StatelessWidget {
  const _Hand({required this.cards, required this.selected, this.onCard});
  final List<int> cards;
  final Set<int> selected;
  final ValueChanged<int>? onCard;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      final width = bounds.maxWidth > 620 ? 65.0 : 51.0;
      final step = math.max(
        26.0,
        math.min(
          width + 2,
          (bounds.maxWidth - width) / math.max(1, cards.length - 1),
        ),
      );
      final totalWidth = width + step * math.max(0, cards.length - 1);
      final height = width * 1.37 + 14;
      return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: SizedBox(
          width: totalWidth,
          height: height,
          child: Stack(
            children: [
              for (var i = 0; i < cards.length; i++)
                AnimatedPositioned(
                  key: ValueKey(cards[i]),
                  duration: const Duration(milliseconds: 125),
                  left: i * step,
                  top: selected.contains(cards[i]) ? 0 : 13,
                  child: CardFace(
                    card: cards[i],
                    width: width,
                    selected: selected.contains(cards[i]),
                    onPressed: onCard == null ? null : () => onCard!(cards[i]),
                  ),
                ),
            ],
          ),
        ),
      );
    },
  );
}

class _Results extends StatelessWidget {
  const _Results({required this.view, this.onReset});
  final RoomView view;
  final VoidCallback? onReset;

  @override
  Widget build(BuildContext context) {
    final landlordWon = view.winner == view.landlord;
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PanelHeading(
            landlordWon ? '地主获胜' : '农民获胜',
            icon: Icons.emoji_events_outlined,
          ),
          const SizedBox(height: 9),
          Text(
            '底分 ${view.highBid} · ${view.multiplier} 倍${view.spring ? (landlordWon ? ' · 春天' : ' · 反春') : ''}',
            style: const TextStyle(color: muted),
          ),
          const SizedBox(height: 9),
          for (var i = 0; i < view.seats.length; i++)
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              title: Text(
                '${view.seats[i]?.nickname ?? '已离开'}${i == view.localSeat ? '（你）' : ''}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Text(
                '${i == view.landlord ? '地主' : '农民'} · 累计 ${view.seats[i]?.score ?? '—'}',
              ),
              trailing: Text(
                view.roundScores[i] > 0
                    ? '+${view.roundScores[i]}'
                    : '${view.roundScores[i]}',
                style: TextStyle(
                  color: view.roundScores[i] > 0 ? lime : danger,
                  fontWeight: FontWeight.w800,
                  fontSize: 17,
                ),
              ),
            ),
          if (view.isHost)
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton(
                onPressed: onReset,
                child: const Text('再来一局'),
              ),
            )
          else
            const Text('等待房主开启下一局', style: TextStyle(color: muted)),
        ],
      ),
    );
  }
}

Future<void> showRules(BuildContext context) => showDialog<void>(
  context: context,
  builder: (context) => AlertDialog(
    title: const Text('斗地主规则'),
    scrollable: true,
    content: const Text(
      '三人轮流叫 1 至 3 分，也可以不叫。叫到 3 分直接成为地主，三人都不叫就重新发牌。\n\n地主先出。跟牌时牌型和张数要相同，且点数更大。炸弹可压普通牌，王炸最大。两家都不出后，上一手出牌者重新领出。\n\n支持单张、对子、三张、三带一、三带对、顺子、连对、飞机、四带二、炸弹和王炸。2 和大小王不能参加顺子、连对或飞机的主体。\n\n任一农民先出完，农民队获胜。炸弹、王炸、春天或反春会翻倍。积分仅在这间房内累计。',
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('关闭'),
      ),
    ],
  ),
);
