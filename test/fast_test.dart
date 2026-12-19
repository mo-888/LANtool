import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:lantool/game/cards.dart';
import 'package:lantool/game/fast.dart';
import 'package:lantool/game/game_round.dart';
import 'package:lantool/game/mode.dart';

void main() {
  test('Fast deals use 16 cards or 13 cards and the black three must lead', () {
    for (final seats in [3, 4]) {
      final round = FastRound(seats: seats, deck: fastDeck(seats));
      expect(round.turn, 0);
      expect(round.hand(0), hasLength(seats == 3 ? 16 : 13));
      expect(fastDeck(seats).toSet(), hasLength(seats == 3 ? 48 : 52));
      expect(() => round.play(0, [1]), throwsA(isA<GameRuleException>()));
      round.play(0, [0]);
      expect(() => round.play(1, []), throwsA(isA<GameRuleException>()));
    }
  });

  test(
    'triple attachments, finishing exceptions and paired runs are distinct',
    () {
      final triple = fastCombination([0, 1, 2, 4, 8], finishing: false)!;
      expect(triple.kind, ComboKind.tripleTwo);
      expect(fastCombination([4, 5, 6], finishing: false), isNull);
      expect(
        fastCombination([4, 5, 6], finishing: true, against: triple)?.rank,
        4,
      );
      expect(
        fastCombination([0, 1, 4, 5], finishing: false)?.kind,
        ComboKind.pairRun,
      );
      expect(fastCombination([48, 49, 44, 45], finishing: false), isNull);
    },
  );

  test('when a runner is unanswered, the partner takes the next lead', () {
    const runner = [0, 1, 2, 4, 5, 6, 8, 9, 10, 12, 16, 20, 24];
    final rest = fastDeck(4).where((card) => !runner.contains(card)).toList();
    final deck = [
      ...runner,
      for (var seat = 0; seat < 3; seat++)
        for (var i = seat; i < rest.length; i += 3) rest[i],
    ];
    final round = FastRound(seats: 4, deck: deck);
    round.play(0, runner);
    expect(round.finishOrder, [0]);
    for (final seat in [1, 2, 3]) {
      expect(round.turn, seat);
      round.play(seat, []);
    }
    expect(round.turn, 2);
    expect(round.lastCombination, isNull);
  });

  test('ranking and both team settlement paths complete and balance', () {
    final doubleCases = <bool>{};
    for (final seats in [3, 4]) {
      for (var seed = 0; seed < 32; seed++) {
        final deck = fastDeck(seats)..shuffle(Random(seed));
        final round = FastRound(seats: seats, deck: deck);
        for (
          var turn = 0;
          turn < 200 && round.phase != RoundPhase.finished;
          turn++
        ) {
          final active = round.turn;
          final cards = suggestFastPlay(
            round.hand(active),
            round.lastCombination,
            opening: round.opening,
          );
          round.play(active, cards);
        }
        expect(round.phase, RoundPhase.finished);
        expect(round.scores.reduce((a, b) => a + b), 0);
        if (seats == 3) {
          final [top, middle, bottom] = round.finishOrder;
          expect({top, middle, bottom}, {0, 1, 2});
          expect(
            [round.scores[top], round.scores[middle], round.scores[bottom]],
            [2, 0, -2],
          );
          expect(round.handCount(bottom), greaterThan(0));
        } else {
          final team = round.winningTeam!;
          final losers = [
            for (var i = 0; i < seats; i++)
              if (fastTeam(i) != team) round.handCount(i),
          ];
          final double = losers.every((count) => count != 0);
          expect(round.doubleShutout, double);
          doubleCases.add(double);
          final points = (losers[0] + losers[1]) * (double ? 2 : 1);
          for (var seat = 0; seat < seats; seat++) {
            expect(
              round.scores[seat],
              fastTeam(seat) == team ? points : -points,
            );
          }
        }
      }
    }
    expect(doubleCases, {true, false});
  });
}
