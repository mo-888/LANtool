import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../game/cards.dart';
import '../game/mode.dart';
import '../room/view.dart';
import 'design.dart';

class ComparisonTable extends StatefulWidget {
  const ComparisonTable({
    super.key,
    required this.view,
    required this.onAction,
  });
  final RoomView view;
  final void Function(String, Map<String, dynamic>) onAction;

  @override
  State<ComparisonTable> createState() => _ComparisonTableState();
}

class _ComparisonTableState extends State<ComparisonTable> {
  RoomView get view => widget.view;
  Map<String, dynamic> get data => view.gameData!;
  String name(int s) => view.seats[s]?.nickname ?? '${s + 1} 号位';

  String label(String action) => switch (action) {
    'reveal' => '确认亮牌',
    'wager' => '选择积分',
    'hit' => '要牌',
    'stand' => '停牌',
    'double' => '加倍',
    'split' => '分牌',
    'look' => '看牌',
    'call' => '跟 ${data['call']}',
    'check' => '过牌',
    'open' => '开牌 ${data['openCost']}',
    'raise' => view.mode == GameMode.texas && data['target'] == 0 ? '下注' : '加注',
    'fold' => '弃牌',
    'allIn' => '全下',
    _ => action,
  };

  Future<void> play(String action) async {
    if (action != 'raise' && action != 'wager') {
      widget.onAction(action, {});
      return;
    }
    final version = view.turnVersion;
    final min = data['min'] as int;
    final max = data['max'] as int;
    final step = data['step'] as int? ?? 1;
    var amount = action == 'wager' ? 10.clamp(min, max) : min;
    final answer = await showDialog<int>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
          titlePadding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 4,
          ),
          actionsPadding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
          title: Text(
            action == 'wager'
                ? '起手积分'
                : view.mode == GameMode.goldenFlower
                ? '基础注提高至'
                : '本轮总投入',
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '$amount 分',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              if (max > min)
                Slider(
                  semanticFormatterCallback: (v) => '${v.round()} 分',
                  min: min.toDouble(),
                  max: max.toDouble(),
                  value: amount.toDouble(),
                  divisions: (max - min) ~/ step,
                  onChanged: (v) => update(
                    () => amount = min + ((v - min) / step).round() * step,
                  ),
                ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, amount),
              child: const Text('确认'),
            ),
          ],
        ),
      ),
    );
    if (mounted &&
        answer != null &&
        view.turnVersion == version &&
        view.myTurn) {
      widget.onAction(action, {'amount': answer});
    }
  }

  Widget faces(List<int> cards, int count, double width) => FittedBox(
    fit: BoxFit.scaleDown,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < math.max(cards.length, count); i++)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: CardFace(
              card: i < cards.length ? cards[i] : null,
              width: width,
            ),
          ),
      ],
    ),
  );

  String pips(List<dynamic> cards) => cards
      .cast<int>()
      .map((c) => '${cardSuit(c)}${cardRankLabel(c)}')
      .join(' ');

  @override
  Widget build(BuildContext context) {
    if (view.gameData == null || !view.seated) return const SizedBox.shrink();
    final players = (data['players'] as List).cast<Map<String, dynamic>>();
    final my = players[view.localSeat];
    final cards = (my['cards'] as List).cast<int>();
    final hands = (my['hands'] as List?)?.cast<Map<String, dynamic>>() ?? [];
    final board = (data['board'] as List?)?.cast<int>() ?? [];
    final actions = (data['actions'] as List).cast<String>();
    final playing = view.phase != TablePhase.finished;
    final index = data['activeHand'] as int? ?? 0;
    final activeHand = hands.isEmpty
        ? null
        : hands[view.turn == view.localSeat && playing ? index : 0];
    final seat = view.turn;
    final phase = view.paused ? '牌局暂停' : data['stage'] as String;
    final turnText = playing && seat != null && !view.paused
        ? seat == view.localSeat
              ? '轮到你'
              : '等${name(seat)}'
        : '';
    final pots = (data['pots'] as List?)?.cast<Map<String, dynamic>>() ?? [];
    final title = [
      phase,
      if (turnText.isNotEmpty) turnText,
      if (data.containsKey('pot')) '底池 ${data['pot']}',
    ].join('  ·  ');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: const TextStyle(color: lime, fontWeight: FontWeight.bold),
        ),
        Expanded(
          child: Row(
            children: [
              Expanded(
                flex: 5,
                child: Column(
                  children: [
                    for (var s = 0; s < players.length; s++)
                      Expanded(child: _seat(s, players[s], playing)),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 6,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: surfaceRaised,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(6),
                    child: Column(
                      children: [
                        if (board.isNotEmpty)
                          Expanded(child: faces(board, board.length, 48)),
                        if (view.mode == GameMode.blackjack &&
                            view.localSeat != data['dealer'] &&
                            playing &&
                            (players[data['dealer'] as int]['cards'] as List)
                                .isNotEmpty)
                          Text(
                            '庄家明牌  ${pips(players[data['dealer'] as int]['cards'] as List)}',
                            style: const TextStyle(color: gold),
                          ),
                        Expanded(
                          flex: 2,
                          child: cards.isEmpty && my['count'] == 0
                              ? const Center(child: Text('等待发牌'))
                              : faces(cards, my['count'] as int, 72),
                        ),
                        Text(
                          [
                            if (hands.length > 1)
                              '第 ${view.turn == view.localSeat && playing ? index + 1 : 1}/${hands.length} 手',
                            if (activeHand != null)
                              '${activeHand['total']} 点 · 投入 ${activeHand['bet']}',
                            if (my['rank'] != null) my['rank'],
                            if (data['limit'] != null) data['limit'],
                          ].join('   '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: gold,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        if (!playing && pots.isNotEmpty)
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              [
                for (var i = 0; i < pots.length; i++)
                  '${i == 0 ? "主池" : "分池$i"} ${pots[i]["amount"]} → ${(pots[i]["seats"] as List).cast<int>().map(name).join("、")}',
              ].join('   '),
              style: const TextStyle(color: gold),
            ),
          ),
        if (actions.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: SizedBox(
              height: 40,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (final action in actions)
                    Flexible(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 2),
                        child: FilledButton.tonal(
                          onPressed: view.myTurn ? () => play(action) : null,
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(48, 38),
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                          ),
                          child: FittedBox(child: Text(label(action))),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _seat(int s, Map<String, dynamic> player, bool playing) {
    final cards = player['cards'] as List;
    final hands = player['hands'] as List?;
    final amount = view.roundScores[s];
    final info = [
      if (player['status'] != null && playing) player['status'],
      if (player['stack'] != null && playing) '余${player['stack']}',
      if (player['streetBet'] != null && playing) '本轮${player['streetBet']}',
      if (player['contribution'] != null &&
          player['streetBet'] == null &&
          playing)
        '投${player['contribution']}',
      if (!playing && cards.isNotEmpty && (hands == null || hands.isEmpty))
        pips(cards),
      if (!playing && player['rank'] != null) player['rank'],
      if (!playing && hands != null)
        for (final hand in hands) '${hand['total']}点(${hand['net']})',
      if (!playing) '${amount >= 0 ? '+' : ''}$amount 分',
    ];
    return Container(
      alignment: Alignment.centerLeft,
      width: double.infinity,
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: line.withValues(alpha: .6))),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text:
                    '${s == data['dealer'] ? '庄 ' : ''}${name(s)}${s == view.localSeat ? ' (我)' : ''}  ',
                style: TextStyle(
                  color: playing && s == view.turn ? lime : ink,
                  fontWeight: FontWeight.bold,
                ),
              ),
              TextSpan(
                text: info.join('  '),
                style: const TextStyle(color: muted),
              ),
            ],
          ),
          maxLines: 1,
        ),
      ),
    );
  }
}
