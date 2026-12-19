import 'package:flutter_test/flutter_test.dart';
import 'package:lantool/game/cards.dart';
import 'package:lantool/game/round.dart';

List<int> cards(List<int> ranks) {
  final slots = <int, int>{};
  return [
    for (final rank in ranks)
      if (rank >= 16)
        rank + 36
      else
        (rank - 3) * 4 + (slots.update(rank, (n) => n + 1, ifAbsent: () => 0)),
  ];
}

void main() {
  test('recognises each supported combination', () {
    final examples = <ComboKind, List<int>>{
      ComboKind.single: [16],
      ComboKind.pair: [7, 7],
      ComboKind.triple: [3, 3, 3],
      ComboKind.tripleSingle: [3, 3, 3, 4],
      ComboKind.triplePair: [3, 3, 3, 4, 4],
      ComboKind.straight: [10, 11, 12, 13, 14],
      ComboKind.pairRun: [3, 3, 4, 4, 5, 5],
      ComboKind.plane: [3, 3, 3, 4, 4, 4],
      ComboKind.planeSingles: [3, 3, 3, 4, 4, 4, 5, 5],
      ComboKind.planePairs: [3, 3, 3, 4, 4, 4, 5, 5, 6, 6],
      ComboKind.fourSingles: [3, 3, 3, 3, 4, 5],
      ComboKind.fourPairs: [3, 3, 3, 3, 4, 4, 5, 5],
      ComboKind.bomb: [3, 3, 3, 3],
      ComboKind.rocket: [16, 17],
    };
    for (final entry in examples.entries) {
      expect(Combination.identify(cards(entry.value))?.kind, entry.key);
    }
    expect(Combination.identify(cards([11, 12, 13, 14, 15])), isNull);
    expect(Combination.identify(cards([3, 3, 3, 3, 4, 4, 4, 4]))?.kind, isNull);
    expect(Combination.identify(cards([3, 3, 3, 3, 4, 4])), isNull);
    expect(Combination.identify(cards([3, 3, 3, 3, 16, 17])), isNull);
    expect(Combination.identify(cards([3, 3, 3, 4, 4, 4, 16, 17])), isNull);
    expect(Combination.identify([0, 0]), isNull);
    expect(Combination.identify([54]), isNull);
  });

  test('compares complete shapes and suggests a legal response', () {
    final pair = Combination.identify(cards([8, 8]))!;
    final bomb = Combination.identify(cards([4, 4, 4, 4]))!;
    final rocket = Combination.identify(cards([16, 17]))!;
    final straight = Combination.identify(cards([3, 4, 5, 6, 7]))!;
    expect(bomb.beats(pair), isTrue);
    expect(rocket.beats(bomb), isTrue);
    expect(rocket.beats(rocket), isFalse);
    expect(
      Combination.identify(cards([4, 5, 6, 7, 8, 9]))!.beats(straight),
      isFalse,
    );
    expect(suggestPlay(cards([4, 4, 4, 4, 9, 9]), pair), cards([9, 9]));
    expect(suggestPlay(cards([4, 4, 4, 4]), pair), cards([4, 4, 4, 4]));
    expect(suggestPlay(cards([4, 8]), pair), isEmpty);
    final plane = Combination.identify(cards([3, 3, 3, 4, 4, 4, 8, 9]))!;
    final response = suggestPlay(cards([4, 4, 4, 5, 5, 5, 6, 7, 7]), plane);
    expect(Combination.identify(response)!.beats(plane), isTrue);
  });

  test('redeals after three passes and validates the bidding turn', () {
    final round = LandlordRound(firstBidder: 1);
    expect(round.hand(1), hasLength(17));
    expect(round.bottom, hasLength(3));
    expect(() => round.bid(0, 1), throwsA(isA<GameRuleException>()));
    round.bid(1, 0);
    round.bid(2, 0);
    round.bid(0, 0);
    expect(round.dealNumber, 2);
    expect(round.turn, 2);
    round.bid(2, 1);
    expect(() => round.bid(0, 1), throwsA(isA<GameRuleException>()));
    round.bid(0, 2);
    round.bid(1, 0);
    expect(round.phase, RoundPhase.bidding);
    round.bid(2, 0);
    expect(round.landlord, 0);
    expect(round.hand(0), hasLength(20));
    expect(round.turn, 0);
  });

  test(
    'two passes reset the trick and keep the lead with the previous player',
    () {
      final round = LandlordRound(firstBidder: 0);
      round.bid(0, 3);
      expect(() => round.play(0, []), throwsA(isA<GameRuleException>()));
      final lead = round.hand(0).first;
      final foreign = round.hand(1).first;
      expect(() => round.play(0, [foreign]), throwsA(isA<GameRuleException>()));
      round.play(0, [lead]);
      expect(() => round.play(2, []), throwsA(isA<GameRuleException>()));
      round.play(1, []);
      round.play(2, []);
      expect(round.turn, 0);
      expect(round.lastCards, isEmpty);
      expect(round.lastPlayer, isNull);
    },
  );

  test('landlord victory counts bombs, rocket and spring', () {
    final deck = List<int>.generate(54, (id) => id);
    final round = LandlordRound(firstBidder: 0, deckForDeal: () => deck);
    round.bid(0, 3);
    for (final play in [
      for (var i = 0; i < 16; i += 4) [i, i + 1, i + 2, i + 3],
      [51],
      [52, 53],
      [16],
    ]) {
      round.play(0, play);
      if (round.phase == RoundPhase.playing) {
        round.play(1, []);
        round.play(2, []);
      }
    }
    expect(round.phase, RoundPhase.finished);
    expect(round.winner, 0);
    expect(round.spring, isTrue);
    expect(round.multiplier, 64);
    expect(round.scores, [384, -192, -192]);
    expect(round.scores.reduce((a, b) => a + b), 0);
  });

  test('farmer victory counts counter-spring and rewards both farmers', () {
    final deck = List<int>.generate(54, (id) => id);
    final round = LandlordRound(firstBidder: 0, deckForDeal: () => deck);
    round.bid(0, 3);
    round.play(0, [0]);
    round.play(1, [17]);
    round.play(2, []);
    round.play(0, []);
    for (final play in [
      for (var i = 20; i < 32; i += 4) [i, i + 1, i + 2, i + 3],
      [18],
      [19],
      [32, 33],
    ]) {
      round.play(1, play);
      if (round.phase == RoundPhase.playing) {
        round.play(2, []);
        round.play(0, []);
      }
    }
    expect(round.winner, 1);
    expect(round.spring, isTrue);
    expect(round.scores, [-96, 48, 48]);
  });
}
