import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../room/view.dart';
import 'design.dart';
import 'table_effects.dart';

const _art = {
  '杀': 'slash',
  '闪': 'jink',
  '桃': 'peach',
  '诸葛连弩': 'Crossbow',
  '雌雄双股剑': 'DoubleSword',
  '青釭剑': 'QinggangSword',
  '青龙偃月刀': 'Blade',
  '丈八蛇矛': 'Spear',
  '贯石斧': 'Axe',
  '方天画戟': 'Halberd',
  '麒麟弓': 'KylinBow',
  '八卦阵': 'EightDiagram',
  '绝影': 'JueYing',
  '的卢': 'DiLu',
  '爪黄飞电': 'ZhuaHuangFeiDian',
  '赤兔': 'ChiTu',
  '大宛': 'DaYuan',
  '紫骍': 'ZiXing',
  '五谷丰登': 'amazing_grace',
  '桃园结义': 'god_salvation',
  '南蛮入侵': 'savage_assault',
  '万箭齐发': 'archery_attack',
  '决斗': 'duel',
  '无中生有': 'ex_nihilo',
  '顺手牵羊': 'snatch',
  '过河拆桥': 'dismantlement',
  '借刀杀人': 'collateral',
  '无懈可击': 'nullification',
  '乐不思蜀': 'indulgence',
  '闪电': 'lightning',
  '寒冰剑': 'IceSword',
  '仁王盾': 'RenwangShield',
};

class SanguoshaTable extends StatelessWidget {
  const SanguoshaTable({super.key, required this.view, required this.onAction});
  final RoomView view;
  final void Function(String action, Map<String, dynamic> arguments) onAction;

  void _choose(BuildContext context, List<Map> choices) {
    if (choices.length == 1) {
      onAction('choose', {'index': choices.single['index']});
    } else {
      _select(context, choices.first['group'] as String? ?? '选择行动', choices);
    }
  }

  Future<void> _select(
    BuildContext context,
    String title,
    List<Map> actions,
  ) async {
    final choice = await showDialog<int>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(title),
        children: [
          for (final item in actions)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, item['index'] as int),
              child: Text(item['label'] as String),
            ),
        ],
      ),
    );
    if (!context.mounted || choice == null) return;
    final current = (context.widget as SanguoshaTable).view;
    if (current.turnVersion == view.turnVersion && current.myTurn) {
      onAction('choose', {'index': choice});
    }
  }

  void _details(BuildContext context, String title, Iterable<String> lines) {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        scrollable: true,
        content: Text(lines.join('\n')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('关闭'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final data = view.gameData;
    if (data == null) return const Center(child: Text('等待牌桌状态'));
    final players = (data['players'] as List).cast<Map>();
    final cards = (data['cards'] as List).cast<Map>();
    final actions = (data['actions'] as List).cast<Map>();
    final logs = (data['log'] as List).cast<String>();
    final local = view.localSeat;
    String nick(int seat) => view.seats[seat]?.nickname ?? '${seat + 1}号';
    final handIds = cards.map((card) => card['id']).toSet();
    final groups = <Object, List<Map>>{};
    for (final action in actions) {
      final key = action['card'] ?? action['group'] ?? action['index'];
      groups
          .putIfAbsent(action['card'] == null ? (key,) : key, () => [])
          .add(action);
    }
    final tableActions = groups.entries
        .where((entry) => !handIds.contains(entry.key))
        .map((entry) => entry.value)
        .toList();
    final played = data['playedCard'] as String?;
    final turn = view.turn;
    final title = data['result'] != null
        ? '${data['result']}获胜'
        : [
            data['stage'],
            if (turn != null) turn == local ? '轮到你' : nick(turn),
          ].join(' · ');

    return LayoutBuilder(
      builder: (context, bounds) {
        final landscape =
            bounds.maxWidth >= 470 || bounds.maxWidth > bounds.maxHeight * 1.3;
        final compact = bounds.maxHeight < 370;
        final handHeight = compact ? 76.0 : 113.0;
        final visibleCount = (bounds.maxWidth ~/ 38).clamp(1, cards.length + 1);
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: lime,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Text(
                    '牌堆 ${data['drawCount']} · 弃牌 ${data['discardCount']}',
                    style: const TextStyle(fontSize: 11, color: muted),
                  ),
                  IconButton(
                    tooltip: '牌局记录',
                    visualDensity: VisualDensity.compact,
                    onPressed: logs.isEmpty
                        ? null
                        : () => _details(context, '牌局记录', logs.reversed),
                    icon: const Icon(Icons.history, size: 19),
                  ),
                ],
              ),
              Expanded(
                child: Flex(
                  direction: landscape ? Axis.horizontal : Axis.vertical,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: Column(
                        children: [
                          for (var i = 0; i < players.length; i += 2)
                            Expanded(
                              child: Row(
                                children: [
                                  for (var seat = i; seat < i + 2; seat++)
                                    Expanded(
                                      child: seat < players.length
                                          ? _seat(
                                              context,
                                              players[seat],
                                              nick(seat),
                                              seat,
                                            )
                                          : const SizedBox.shrink(),
                                    ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 6, height: 6),
                    Expanded(
                      child: Column(
                        children: [
                          Expanded(
                            child: Row(
                              children: [
                                if (played != null)
                                  Expanded(
                                    child: Padding(
                                      padding: const EdgeInsets.all(3),
                                      child: pieceEntrance(
                                        _CardArt(played),
                                        key: ValueKey(data['playNumber']),
                                        fromAbove: true,
                                      ),
                                    ),
                                  ),
                                if (tableActions.isNotEmpty)
                                  Expanded(
                                    flex: 3,
                                    child: _actionPanel(context, tableActions),
                                  ),
                              ],
                            ),
                          ),
                          if (logs.isNotEmpty)
                            Text(
                              logs.last,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 11,
                                color: muted,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              if (cards.isNotEmpty)
                SizedBox(
                  height: handHeight,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (final card in cards.take(visibleCount))
                        Flexible(
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(2, 3, 2, 0),
                            child: _handCard(context, card, groups[card['id']]),
                          ),
                        ),
                      if (cards.length > visibleCount)
                        IconButton(
                          tooltip: '全部手牌',
                          onPressed: () => _showHand(context, cards, groups),
                          icon: const Icon(Icons.style_outlined),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _seat(BuildContext context, Map player, String name, int seat) {
    final label = '$name${seat == view.localSeat ? '（你）' : ''}';
    final identity =
        "${player['general'] ?? '待亮将'} · ${player['role'] ?? '身份未知'}";
    final health = player['hp'] == null
        ? ''
        : player['alive'] == true
        ? '体力 ${player['hp']}/${player['max']} · ${player['count']} 牌'
        : '已阵亡';
    return Card(
      color: seat == view.turn ? surfaceRaised : surface,
      margin: const EdgeInsets.all(2),
      child: InkWell(
        onTap: () => _details(context, label, [
          identity,
          if (health.isNotEmpty) health,
          if (player['skills'] case final String skills) skills,
          ...player['equipment'].cast<String>(),
          ...player['delayed'].cast<String>(),
        ]),
        child: Align(
          alignment: Alignment.centerLeft,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 5),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      color: seat == view.turn ? lime : ink,
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                    ),
                  ),
                  Text(
                    [identity, if (health.isNotEmpty) health].join(' · '),
                    style: const TextStyle(color: muted, fontSize: 11),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _actionPanel(BuildContext context, List<List<Map>> groups) {
    return LayoutBuilder(
      builder: (context, size) {
        final capacity = (size.maxHeight ~/ 32).clamp(1, 3) * 2;
        final visible = groups.length <= capacity
            ? groups.length
            : capacity - 1;
        final count = math.min(groups.length, capacity);
        final width = math.max(0.0, size.maxWidth / (count == 1 ? 1 : 2) - 3);
        final height = (size.maxHeight / ((count + 1) ~/ 2) - 2).clamp(
          0.0,
          38.0,
        );
        return Center(
          child: Wrap(
            alignment: WrapAlignment.center,
            spacing: 3,
            runSpacing: 2,
            children: [
              for (final choices in groups.take(visible))
                _action(
                  width,
                  height,
                  (choices.length == 1
                          ? choices.first['label']
                          : choices.first['group'] ?? choices.first['label'])
                      as String,
                  view.myTurn ? () => _choose(context, choices) : null,
                ),
              if (groups.length > visible)
                _action(
                  width,
                  height,
                  '更多行动',
                  !view.myTurn
                      ? null
                      : () {
                          _select(
                            context,
                            '更多行动',
                            groups.skip(visible).expand((g) => g).toList(),
                          );
                        },
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _action(double width, double height, String name, VoidCallback? tap) =>
      SizedBox(
        width: width,
        height: height,
        child: FilledButton.tonal(
          onPressed: tap,
          style: FilledButton.styleFrom(
            minimumSize: Size.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            padding: const EdgeInsets.symmetric(horizontal: 5),
          ),
          child: Tooltip(
            message: name,
            child: Text(
              name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12),
            ),
          ),
        ),
      );

  Widget _handCard(BuildContext context, Map card, List<Map>? choices) {
    final canUse = view.myTurn && choices != null;
    final label = card['label'] as String;
    return Tooltip(
      message: label,
      child: InkWell(
        onTap: canUse ? () => _choose(context, choices) : null,
        borderRadius: BorderRadius.circular(6),
        child: Opacity(
          opacity: view.myTurn && !canUse ? .64 : 1,
          child: Stack(
            alignment: Alignment.topCenter,
            children: [
              _CardArt(card['name'] as String? ?? label.split(' ').last),
              if (card['pip'] case final String pip)
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: const Color(0xfff7e6c5),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    child: Text(
                      pip,
                      style: TextStyle(
                        color: card['red'] == true
                            ? const Color(0xff961c19)
                            : backdrop,
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  void _showHand(
    BuildContext context,
    List<Map> cards,
    Map<Object, List<Map>> groups,
  ) {
    final labels = {
      for (final card in cards) card['id']: card['label'] as String,
    };
    if (!view.myTurn || !labels.keys.any(groups.containsKey)) {
      _details(context, '全部手牌', labels.values);
      return;
    }
    _select(context, '全部手牌', [
      for (final entry in labels.entries)
        for (final action in groups[entry.key] ?? const <Map>[])
          {...action, 'label': '${entry.value} · ${action['label']}'},
    ]);
  }
}

class _CardArt extends StatelessWidget {
  const _CardArt(this.name);
  final String name;

  @override
  Widget build(BuildContext context) => Image.asset(
    'assets/sanguosha/${_art[name]}.png',
    fit: BoxFit.contain,
    semanticLabel: name,
    errorBuilder: (_, _, _) => Center(child: Text(name)),
  );
}
