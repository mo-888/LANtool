import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../game/mahjong_view.dart';
import '../room/view.dart';
import 'design.dart';
import 'table_effects.dart';

String mahjongTableStatus(RoomView view) {
  final table = view.mahjong!;
  if (view.retired(view.localSeat)) return '你已胡牌，等待其他玩家结算';
  return switch (table.stage) {
    MahjongStage.exchange =>
      table.actions.contains(MahjongAction.exchange)
          ? '选择同一门的三张麻将牌'
          : '等待其他玩家换三张',
    MahjongStage.selectSuit =>
      table.actions.contains(MahjongAction.selectSuit)
          ? '选择定缺的花色'
          : '已定缺，等待其他玩家',
    MahjongStage.claim =>
      table.actions.isEmpty
          ? '等待其他玩家响应'
          : table.robbingGang
          ? '可以抢杠胡'
          : '请响应这张牌',
    MahjongStage.discard =>
      view.myTurn ? '轮到你打牌' : '等待 ${view.seats[view.turn!]?.nickname} 打牌',
  };
}

class MahjongCenter extends StatelessWidget {
  const MahjongCenter({super.key, required this.view});
  final RoomView view;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      final table = view.mahjong!;
      final tile = table.claimTile ?? table.lastDiscard;
      final wide = bounds.maxWidth >= 520;
      final singleRow = wide || bounds.maxHeight < 125;
      final groupCount = singleRow ? view.seats.length : 2;
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 5),
        child: Row(
          children: [
            Expanded(
              child: Column(
                children: [
                  for (
                    var offset = 0;
                    offset < view.seats.length;
                    offset += groupCount
                  )
                    Expanded(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (var i = 0; i < groupCount; i++)
                            Expanded(
                              child: offset + i < view.seats.length
                                  ? Padding(
                                      padding: const EdgeInsets.all(2),
                                      child: _River(
                                        view: view,
                                        seat:
                                            (view.localSeat + offset + i + 1) %
                                            view.seats.length,
                                      ),
                                    )
                                  : const SizedBox.shrink(),
                            ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            if (wide || bounds.maxHeight > 134)
              SizedBox(
                width: wide ? 77 : 58,
                child: Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '余 ${table.wallCount} 张',
                          style: const TextStyle(color: muted, fontSize: 13),
                        ),
                        if (tile != null) ...[
                          const SizedBox(height: 4),
                          TileFace(
                            kind: tileKind(tile),
                            width: 29,
                            selected: true,
                          ),
                          const SizedBox(height: 3),
                          Text(
                            table.robbingGang ? '补杠' : '最近出牌',
                            style: const TextStyle(color: muted, fontSize: 10),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      );
    },
  );
}

class _River extends StatelessWidget {
  const _River({required this.view, required this.seat});
  final RoomView view;
  final int seat;

  @override
  Widget build(BuildContext context) {
    final table = view.mahjong!;
    final melds = table.melds[seat];
    final tiles = [
      for (final tile in table.rivers[seat])
        (tileKind(tile), tile == table.lastDiscard),
      if (table.robbingGang && table.claimSeat == seat)
        (tileKind(table.claimTile!), true),
    ];
    final name = seat == view.localSeat ? '你的牌河' : view.seats[seat]!.nickname;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0x3021362E),
        borderRadius: BorderRadius.circular(7),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: ink, fontSize: 11),
            ),
            if (melds.isNotEmpty)
              Text(
                melds
                    .map(
                      (m) =>
                          '${m.type.label}${m.kind == null ? '' : TileSuit.labelFor(m.kind!)}',
                    )
                    .join('  '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: gold, fontSize: 10),
              ),
            Expanded(
              child: LayoutBuilder(
                builder: (context, bounds) {
                  const gap = 2.0;
                  if (tiles.isEmpty || bounds.maxHeight < 9) {
                    return const SizedBox.shrink();
                  }
                  var width = math.min(20.0, bounds.maxHeight / 1.27);
                  var across = math.max(
                    1,
                    ((bounds.maxWidth + gap) / (width + gap)).floor(),
                  );
                  var rows = (tiles.length / across).ceil();
                  while (rows * (width * 1.27 + gap) - gap > bounds.maxHeight &&
                      width > 9) {
                    width -= 1;
                    across = math.max(
                      1,
                      ((bounds.maxWidth + gap) / (width + gap)).floor(),
                    );
                    rows = (tiles.length / across).ceil();
                  }
                  final visibleRows = math.max(
                    1,
                    ((bounds.maxHeight + gap) / (width * 1.27 + gap)).floor(),
                  );
                  final first = math.max(
                    0,
                    tiles.length - across * visibleRows,
                  );
                  return ClipRect(
                    child: Wrap(
                      spacing: gap,
                      runSpacing: gap,
                      children: [
                        for (final (kind, last) in tiles.skip(first))
                          if (last)
                            pieceEntrance(
                              TileFace(
                                kind: kind,
                                width: width,
                                selected: true,
                              ),
                              key: ValueKey((
                                seat,
                                table.lastDiscard,
                                table.claimTile,
                              )),
                              fromAbove: true,
                            )
                          else
                            TileFace(kind: kind, width: width),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class MahjongHand extends StatelessWidget {
  const MahjongHand({
    super.key,
    required this.view,
    required this.selected,
    required this.onTile,
    required this.compact,
    this.exchanging = const {},
  });
  final RoomView view;
  final int? selected;
  final Set<int> exchanging;
  final ValueChanged<int>? onTile;
  final bool compact;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      final drawn = view.mahjong!.drawnTile;
      final hand = [
        ...view.hand.where((tile) => tile != drawn),
        if (drawn != null && view.hand.contains(drawn)) drawn,
      ];
      final twoRows = !compact && bounds.maxWidth < 520 && hand.length > 8;
      final across = twoRows ? (hand.length + 1) ~/ 2 : hand.length;
      final tiles = [
        hand.take(across).toList(),
        if (twoRows) hand.skip(across).toList(),
      ];
      final missing = view.mahjong!.suits[view.localSeat];
      final mustDiscardMissing =
          missing != null && hand.any((tile) => tileSuit(tile) == missing);
      return Column(
        children: [
          for (final row in tiles)
            Expanded(
              child: LayoutBuilder(
                builder: (context, bounds) {
                  const gap = 2.0;
                  final width = math.min(
                    58.0,
                    math.min(
                      (bounds.maxHeight - 8) / 1.27,
                      (bounds.maxWidth -
                              gap * math.max(0, row.length - 1) -
                              5) /
                          math.max(1, row.length),
                    ),
                  );
                  if (width <= 0) return const SizedBox.shrink();
                  return Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (final (i, tile) in row.indexed)
                        Padding(
                          padding: EdgeInsets.only(
                            left: i == 0
                                ? 0
                                : tile == drawn
                                ? 5
                                : gap,
                            bottom:
                                tile == selected || exchanging.contains(tile)
                                ? 8
                                : 0,
                          ),
                          child: TileFace(
                            key: ValueKey(tile),
                            kind: tileKind(tile),
                            width: width,
                            isMissing:
                                missing != null && tileSuit(tile) == missing,
                            selected:
                                tile == selected || exchanging.contains(tile),
                            onTap:
                                onTile == null ||
                                    (mustDiscardMissing &&
                                        tileSuit(tile) != missing)
                                ? null
                                : () => onTile!(tile),
                          ),
                        ),
                    ],
                  );
                },
              ),
            ),
        ],
      );
    },
  );
}

class TileFace extends StatelessWidget {
  const TileFace({
    super.key,
    required this.kind,
    required this.width,
    this.selected = false,
    this.isMissing = false,
    this.onTap,
  });

  final int kind;
  final double width;
  final bool selected;
  final bool isMissing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final label = TileSuit.labelFor(kind);
    return Semantics(
      label: label,
      selected: onTap == null ? null : selected,
      button: onTap == null ? null : true,
      excludeSemantics: true,
      onTap: onTap,
      child: SizedBox(
        width: width,
        height: width * 1.27,
        child: Material(
          color: const Color(0xFFF5F3E1),
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(width * .13),
            side: BorderSide(
              width: selected ? 2 : 1,
              color: selected
                  ? gold
                  : isMissing
                  ? const Color(0xFFBD8836)
                  : const Color(0xFFA9A88D),
            ),
          ),
          child: Ink.image(
            image: AssetImage('assets/tiles/$kind.png'),
            fit: BoxFit.fill,
            child: InkWell(onTap: onTap),
          ),
        ),
      ),
    );
  }
}
