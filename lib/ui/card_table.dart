import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../game/cards.dart';
import '../game/fast.dart';
import '../game/mode.dart';
import '../room/view.dart';
import 'design.dart';
import 'table_effects.dart';

List<int> tableCardHint(RoomView view) {
  if (!view.mode.isFast) return suggestPlay(view.hand, view.lastCombination);
  int? next;
  for (var offset = 1; offset < view.counts.length; offset++) {
    final seat = (view.localSeat + offset) % view.counts.length;
    if (view.counts[seat] > 0) {
      next = seat;
      break;
    }
  }
  return suggestFastPlay(
    view.hand,
    view.lastCombination,
    opening: view.opening,
    nextHasOne: next != null && view.counts[next] == 1,
  );
}

String cardTableStatus(RoomView view) {
  if (view.retired(view.localSeat)) return '你已出完，等待结算';
  if (view.phase == TablePhase.bidding) {
    return view.myTurn ? '轮到你叫分' : '等待 ${view.seats[view.turn!]?.nickname} 叫分';
  }
  if (view.opening && view.myTurn) return '你先出牌，第一手需带黑桃 3';
  return view.myTurn ? '轮到你出牌' : '等待 ${view.seats[view.turn!]?.nickname} 出牌';
}

class CardCenter extends StatelessWidget {
  const CardCenter({super.key, required this.view});
  final RoomView view;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      final showBottom =
          view.mode == GameMode.landlord && bounds.maxWidth >= 275;
      final compact = bounds.maxHeight < 103;
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Row(
          children: [
            if (showBottom) ...[
              SizedBox(
                width: compact ? 92 : 111,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '底牌${view.landlord == null ? '' : ' · ${view.highBid}×${view.multiplier}'}',
                        style: const TextStyle(color: muted, fontSize: 11),
                      ),
                      const SizedBox(height: 3),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (var i = 0; i < 3; i++) ...[
                            if (i > 0) const SizedBox(width: 3),
                            CardFace(
                              card: i < view.bottom.length
                                  ? view.bottom[i]
                                  : null,
                              width: compact ? 21 : 26,
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
            Expanded(
              child: view.lastCards.isEmpty
                  ? Center(
                      child: Text(
                        view.phase == TablePhase.bidding &&
                                view.mode == GameMode.landlord
                            ? '叫分确定地主'
                            : '等待领出这一轮',
                        style: const TextStyle(color: muted),
                        textAlign: TextAlign.center,
                      ),
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          '${view.seats[view.lastPlayer!]?.nickname ?? '玩家'} · ${view.gameData?['combinationLabel'] ?? view.lastCombination!.kind.label}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Expanded(
                          child: pieceEntrance(
                            CardFan(
                              cards: view.lastCards,
                              limit: compact ? 37 : 48,
                            ),
                            key: ValueKey((
                              view.lastPlayer,
                              view.lastCards.join(','),
                            )),
                          ),
                        ),
                      ],
                    ),
            ),
            if (showBottom && bounds.maxWidth >= 510)
              SizedBox(width: compact ? 92 : 111),
          ],
        ),
      );
    },
  );
}

class CardHand extends StatelessWidget {
  const CardHand({
    super.key,
    required this.cards,
    required this.selected,
    required this.onCard,
    required this.compact,
  });

  final List<int> cards;
  final Set<int> selected;
  final ValueChanged<int>? onCard;
  final bool compact;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      final twoRows = !compact && bounds.maxWidth < 539 && cards.length > 11;
      final split = twoRows ? (cards.length + 1) ~/ 2 : cards.length;
      return Column(
        children: [
          Expanded(
            child: CardFan(
              cards: cards.take(split).toList(),
              selected: selected,
              onCard: onCard,
              limit: 75,
              hand: true,
            ),
          ),
          if (twoRows)
            Expanded(
              child: CardFan(
                cards: cards.skip(split).toList(),
                selected: selected,
                onCard: onCard,
                limit: 75,
                hand: true,
              ),
            ),
        ],
      );
    },
  );
}

class CardFan extends StatelessWidget {
  const CardFan({
    super.key,
    required this.cards,
    required this.limit,
    this.selected = const {},
    this.onCard,
    this.hand = false,
  });

  final List<int> cards;
  final double limit;
  final Set<int> selected;
  final ValueChanged<int>? onCard;
  final bool hand;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      if (cards.isEmpty || bounds.maxHeight < 12) {
        return const SizedBox.shrink();
      }
      final lift = hand ? 7.0 : 0.0;
      final gaps = math.max(0, cards.length - 1);
      final cardWidth = math.min(
        limit,
        math.min(
          (bounds.maxHeight - lift) / 1.37,
          bounds.maxWidth / (1 + gaps * (hand ? .46 : .35)),
        ),
      );
      if (cardWidth <= 0) return const SizedBox.shrink();
      final step = math.min(
        cardWidth + 3,
        (bounds.maxWidth - cardWidth) / math.max(1, gaps),
      );
      return Center(
        child: SizedBox(
          width: cardWidth + step * gaps,
          height: cardWidth * 1.37 + lift,
          child: Stack(
            children: [
              for (var i = 0; i < cards.length; i++)
                AnimatedPositioned(
                  key: hand
                      ? ValueKey(cards[i])
                      : ValueKey('played-${cards[i]}'),
                  duration: const Duration(milliseconds: 115),
                  left: i * step,
                  top: selected.contains(cards[i]) ? 0 : lift,
                  child: CardFace(
                    card: cards[i],
                    width: cardWidth,
                    edgeIndex: step < cardWidth * .85,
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
