import 'dart:convert';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:lantool/game/climbing.dart';
import 'package:lantool/game/game_round.dart';
import 'package:lantool/game/mode.dart';

List<int> deal(
  int size, {
  Map<int, List<int>> wanted = const {},
  int seed = 42,
}) {
  final width = size == 108 ? 27 : 13;
  final held = wanted.values.expand((v) => v).toSet();
  final rest = [
    for (int i = 0; i < size; i++)
      if (!held.contains(i)) i,
  ]..shuffle(Random(seed));
  return [
    for (int s = 0; s < 4; s++) ...[
      ...?wanted[s],
      for (int n = wanted[s]?.length ?? 0; n < width; n++) rest.removeLast(),
    ],
  ];
}

Map<String, dynamic> view(ClimbingRound r) => r.viewFor(r.turn);
List<int> choices(ClimbingRound r) => (view(r)['choices'] as List).cast<int>();
void declineAll(ClimbingRound r) {
  for (int i = 0; i < 4; i++) {
    r.act(r.turn, 'bid', {'yes': false});
  }
}

void passAround(ClimbingRound r) {
  for (
    int i = 0;
    r.phase == RoundPhase.playing && r.lastCombination != null && i < 4;
    i++
  ) {
    r.play(r.turn, []);
  }
}

// Everyone passes to each leader. The leader exits, then the team's partner
// (or the next live seat in a board game) gets a fresh lead.
void finishByLeading(ClimbingRound r) {
  for (int n = 0; n < 500 && r.phase == RoundPhase.playing; n++) {
    if (r.lastPlayer != null) {
      passAround(r);
    } else {
      r.play(r.turn, [r.hand(r.turn).first]);
    }
  }
  expect(r.phase, RoundPhase.finished);
  expect(r.scores.reduce((a, b) => a + b), 0);
}

void emptyLeader(ClimbingRound r, int leader) {
  expect(r.turn, leader);
  while (r.handCount(leader) > 0) {
    r.play(leader, [r.hand(leader).first]);
    if (r.phase == RoundPhase.playing) passAround(r);
  }
}

void yieldLead(ClimbingRound r, int from, int to) {
  expect(r.turn, from);
  final low = r.hand(from).first;
  r.play(from, [low]);
  while (r.turn != to) {
    r.play(r.turn, []);
  }
  r.play(to, [
    r
        .hand(to)
        .firstWhere((id) => (id % 54) ~/ 4 > (low % 54) ~/ 4 && (id % 54) < 48),
  ]);
  passAround(r);
}

void main() {
  const climb = GameMode.climb, gd = GameMode.guandan, dr = GameMode.doubleRun;
  const bd = GameMode.banziFour;
  final invalid = throwsA(isA<GameRuleException>());

  test('争上游双点序、同花顺、飞机和张数比较', () {
    ClimbingCombination? c(List<int> cards) =>
        climbingCombination(climb, cards);
    expect(c([44, 48, 0, 4, 8])!.rank, 5);
    expect(c([24, 28, 32, 36, 40, 44, 48])!.rank, 15);
    expect(c([32, 36, 40, 44, 48, 0]), isNull);
    expect(c([0, 4, 8, 12, 16])!.beats(c([24, 28, 32, 36, 41])!), isTrue);
    expect(c([0, 4, 8, 12, 16])!.beats(c([20, 24, 28, 32, 36, 41])!), isFalse);
    expect(c([0, 1, 2, 4, 5, 6, 8, 9, 12, 13])!.label, '飞机带对');
    expect(c([0, 1, 2, 4, 5, 6, 8, 9, 10, 12]), isNull);
  });
  test('争上游黑桃3持有人任意领出、三家过和未出牌四倍结算', () {
    final r = ClimbingRound(
      climb,
      first: 1,
      deck: deal(
        52,
        wanted: {
          2: [0],
        },
      ),
    );
    expect(r.turn, 2);
    r.play(2, [r.hand(2).last]);
    passAround(r);
    expect(r.turn, 2);
    finishByLeading(r);
    expect(r.scores, [-52, -52, 156, -52]);
  });
  test('双扣限制连牌、炸弹张数和四王', () {
    ClimbingCombination? d(List<int> cards) => climbingCombination(dr, cards);
    expect(d([0, 1, 4, 5]), isNull);
    expect(d([0, 1, 2, 4, 5, 6]), isNull);
    expect(d([44, 48, 0, 4, 8]), isNull);
    expect(d([0, 1, 2, 3, 54])!.beats(d([48, 49, 50, 51])!), isTrue);
    expect(
      d([52, 53, 106, 107])!.beats(d([0, 1, 2, 3, 54, 55, 56, 57])!),
      isTrue,
    );
    expect(d([53, 107])!.label, '对子');
  });
  test('双扣仅胜方最高倍数、接风、双扣结算', () {
    final r = ClimbingRound(
      dr,
      first: 1,
      deck: deal(
        108,
        wanted: {
          1: [0, 1, 2, 3, 54, 55],
        },
      ),
    );
    r.play(1, [0, 1, 2, 3, 54, 55]);
    passAround(r);
    finishByLeading(r);
    expect(view(r)['finishOrder'], [1, 3, 0, 2]);
    expect(r.scores, [-12, 12, -12, 12]);
    expect(ClimbingRound(dr, first: 2, previous: r).turn, 2);
  });

  test('掼蛋接级顺序、定长牌型、同花顺和十张炸', () {
    ClimbingCombination? g(List<int> cards, {Map<int, int> wild = const {}}) =>
        climbingCombination(gd, cards, level: 8, wildcards: wild);
    expect(g([20])!.beats(g([44])!), isTrue);
    expect(g([44, 45, 48, 49, 0, 1])!.rank, 3);
    expect(g([44, 48, 0, 4, 8])!.rank, 5);
    expect(g([44, 48, 0, 4, 8])!.beats(g([0, 1, 2, 3, 54])!), isTrue);
    expect(g([44, 48, 0, 4, 8])!.beats(g([0, 1, 2, 3, 54, 55])!), isFalse);
    expect(g([20, 24, 28, 32, 36, 40]), isNull);
    expect(
      g([0, 1, 2, 3, 54, 55, 56, 57, 21, 75], wild: {21: 0, 75: 0})!.size,
      10,
    );
    expect(g([21], wild: {21: 44}), isNull);
    expect(g([21, 75])!.rank, 15);
    expect(g([21, 53], wild: {21: 53}), isNull);
    expect(g([4, 8, 12, 16, 21]), isNull);
  });

  test('掼蛋声明真实 ID，拒绝非法声明不改变牌局', () {
    final r = ClimbingRound(
      gd,
      first: 0,
      deck: deal(
        108,
        wanted: {
          0: [4, 8, 12, 16, 103],
        },
      ),
    );
    final before = r.hand(0);
    final cards = [4, 8, 12, 16, 103];
    expect(
      () => r.act(0, 'play', {
        'cards': cards,
        'wildcards': {'103': 52},
      }),
      invalid,
    );
    expect(r.hand(0), before);
    r.act(0, 'play', {
      'cards': cards,
      'wildcards': {'103': 0},
    });
    expect(r.lastCombination!.label, '同花顺');
    expect(view(r)['lastWildcards'], {'103': 0});
    expect(jsonDecode(jsonEncode(view(r)))['combinationLabel'], '同花顺');
  });

  test('掼蛋双上升级、同点双贡、原手还贡、抗贡和过A', () {
    var r = ClimbingRound(gd, first: 0, deck: deal(108));
    finishByLeading(r);
    final previous = r;
    expect(view(r)['levels'], [5, 2]);
    final deck = deal(
      108,
      wanted: {
        1: [53],
        3: [107],
      },
    );
    final resist = ClimbingRound(gd, previous: r, deck: deck);
    expect(resist.effect, '抗贡');
    expect(resist.turn, 0);
    expect(resist.phase, RoundPhase.playing);

    final gifts = deal(
      108,
      wanted: {
        0: [53, 107],
        1: [52],
        3: [106],
      },
    );
    r = ClimbingRound(gd, previous: previous, deck: gifts);
    expect(r.level, 5);
    for (final gift in [52, 106]) {
      expect(choices(r), [gift]);
      r.act(r.turn, 'tribute', {'card': gift});
    }
    expect(view(r)['stage'], 'chooseTribute');
    expect(r.turn, 0);
    r.act(0, 'chooseTribute', {'card': 106});
    expect(r.hand(0), contains(106));
    expect(() => r.act(0, 'return', {'card': 106}), invalid);
    r.act(0, 'return', {'card': choices(r).first});
    r.act(2, 'return', {'card': choices(r).first});
    expect(r.turn, 3);
    expect([for (int s = 0; s < 4; s++) r.handCount(s)], [27, 27, 27, 27]);

    r = resist;
    for (int i = 0; i < 4; i++) {
      finishByLeading(r);
      if (i < 3) r = ClimbingRound(gd, previous: r, deck: deck);
    }
    expect(r.level, 14);
    expect(view(r)['matchWinner'], 0);
  });

  test('双扣搭档第三和第四分别单扣、平扣，续局由头游首出', () {
    for (final single in [false, true]) {
      final deck = deal(
        108,
        wanted: {
          1: [4],
          2: [0, 24],
          3: [12],
        },
      );
      final r = ClimbingRound(dr, first: 0, deck: deck);
      emptyLeader(r, 0);
      yieldLead(r, 2, 3);
      emptyLeader(r, 3);
      if (single) yieldLead(r, 1, 2);
      finishByLeading(r);
      expect(view(r)['finishOrder'], single ? [0, 3, 2, 1] : [0, 3, 1, 2]);
      expect(r.scores, single ? [2, -2, 2, -2] : [0, 0, 0, 0]);
      expect(ClimbingRound(dr, first: 1, previous: r).turn, 0);
    }
  });
  test('掼蛋单贡可以由自己的搭档出贡；三次打A未过回到2', () {
    final resist = deal(
      108,
      wanted: {
        1: [4],
        2: [0, 24, 53, 107],
        3: [12],
      },
    );
    final doubleResist = deal(
      108,
      wanted: {
        1: [4, 53],
        2: [0, 24],
        3: [12, 107],
      },
    );
    var r = ClimbingRound(gd, first: 0, deck: doubleResist);
    for (int n = 0; n < 4; n++) {
      finishByLeading(r);
      r = ClimbingRound(gd, previous: r, deck: doubleResist);
    }
    expect(r.level, 14);
    for (int attempt = 1; attempt <= 3; attempt++) {
      emptyLeader(r, 0);
      yieldLead(r, 2, 3);
      finishByLeading(r);
      expect(view(r)['finishOrder'], [0, 3, 1, 2]);
      expect(view(r)['matchWinner'], isNull);
      expect(view(r)['aceAttempts'], [attempt == 3 ? 0 : attempt, 0]);
      if (attempt < 3) {
        r = ClimbingRound(gd, previous: r, deck: resist);
        expect(r.effect, '抗贡');
      }
    }
    expect(view(r)['levels'], [2, 2]);
    final next = ClimbingRound(
      gd,
      previous: r,
      deck: deal(
        108,
        wanted: {
          0: [53, 107],
          2: [52, 106],
        },
      ),
    );
    expect(next.turn, 2);
    expect(choices(next), containsAll([52, 106]));
    next.tribute(2, 106);
    expect(view(next)['stage'], 'return');
    expect(next.turn, 0);
    final giveBack = choices(next).first;
    next.returnTribute(0, giveBack);
    expect(next.hand(2), contains(giveBack));
    expect(next.turn, 2);
  });
  test('板子炸弹、板子炮、豆、滚筒和天牌优先级', () {
    ClimbingCombination? b(List<int> c) => climbingCombination(bd, c);
    final chain = [
      b([48])!,
      b([48, 49, 50])!,
      b([0, 1, 4, 5, 8, 9])!,
      b([0, 1, 2, 3])!,
      b([0, 1, 2, 4, 5, 6, 8, 9, 10])!,
    ];
    for (int i = 1; i < chain.length; i++) {
      expect(chain[i].beats(chain[i - 1]), isTrue);
    }
    final dragon = [for (int i = 0; i < 12; i++) i, 16];
    final higher = [for (int i = 32; i < 44; i++) i, 51];
    final r = ClimbingRound(bd, deck: deal(52, wanted: {0: dragon, 2: higher}));
    expect(r.phase, RoundPhase.finished);
    expect(r.winner, 2);
    expect(r.effect, '滚龙');
    expect(r.scores, [-12, -12, 36, -12]);
    final unique = ClimbingRound(
      bd,
      deck: [
        for (int suit = 0; suit < 4; suit++)
          for (int rank = 0; rank < 13; rank++) rank * 4 + suit,
      ],
    );
    expect(unique.effect, '十三烂');
    expect(unique.winner, 0);
    expect(unique.scores, [18, -6, -6, -6]);
  });
  test('板子包与反包含旁观者限制，压豆实际抓牌才加分', () {
    final deck = deal(
      52,
      wanted: {
        0: [0, 1, 2, 3, 16],
        1: [4, 5, 6, 7],
      },
    );
    for (final counter in [false, true]) {
      final r = ClimbingRound(bd, deck: deck);
      r.act(0, 'bid', {'yes': true});
      r.act(1, 'counter', {'yes': counter});
      r.play(0, [0, 1, 2, 3]);
      r.play(1, [4, 5, 6, 7]);
      passAround(r);
      expect(view(r)['captured'], [0, 8, 0, 0]);
      expect(r.scores, counter ? [-1, 1, 0, 0] : [-1, 3, -1, -1]);
      finishByLeading(r);
      expect(r.winner, 1);
      expect(r.scores, counter ? [-10, 10, 0, 0] : [-10, 6, 2, 2]);
    }
  });
  test('板子叫具体牌和双飞，拒叫庄家自有牌', () {
    final deck = deal(
      52,
      wanted: {
        0: [16],
        1: [25],
      },
    );
    final r = ClimbingRound(bd, deck: deck);
    declineAll(r);
    expect(view(r)['stage'], 'partner');
    expect(() => r.choosePartner(0, 16), invalid);
    r.act(0, 'partner', {'card': 25});
    expect(r.viewFor(0)['teams'], isNull);
    expect(r.viewFor(1)['teams'], [0, 0, 1, 1]);
    finishByLeading(r);
    expect(r.effect, '双飞');
    expect(r.scores, [2, 2, -2, -2]);
  });
  test('板子抓牌总数结算，第四名已抓牌转给头游', () {
    final deck = deal(
      52,
      wanted: {
        0: [16, 0],
        1: [4],
        2: [25],
        3: [48],
      },
    );
    final r = ClimbingRound(bd, deck: deck);
    declineAll(r);
    r.choosePartner(0, 25);
    r.play(0, [0]);
    r.play(1, [4]);
    r.play(2, []);
    r.play(3, [48]);
    passAround(r);
    expect(view(r)['captured'], [0, 0, 0, 3]);
    // Give the lead back to 0. Fourth place keeps its earlier captures until settlement.
    final low = r.hand(3).first;
    r.play(3, [low]);
    r.play(0, [r.hand(0).firstWhere((id) => id ~/ 4 > low ~/ 4)]);
    passAround(r);
    finishByLeading(r);
    expect(view(r)['finishOrder'], [0, 1, 2, 3]);
    final captured = (view(r)['captured'] as List).cast<int>();
    expect(captured[3], 0);
    expect(captured.reduce((a, b) => a + b), 52 - r.handCount(3));
    expect(r.scores, [1, -1, 1, -1]);
  });
  test('三人板子炮去黑桃 3 发完 51 张，按上中下游结算和续局', () {
    final allRanks = [
      1,
      5,
      9,
      13,
      17,
      for (var card = 4; card < 52; card += 4) card,
    ];
    final deck = [
      ...allRanks,
      for (var card = 0; card < 52; card++)
        if (!allRanks.contains(card)) card,
    ];
    final r = ClimbingRound(GameMode.banzi, first: 2, deck: deck);
    expect(r.phase, RoundPhase.playing);
    expect(r.turn, 2);
    expect([for (int s = 0; s < 3; s++) r.handCount(s)], [17, 17, 17]);
    expect(r.hand(0), unorderedEquals(allRanks));
    expect([
      for (var seat = 0; seat < 3; seat++) ...r.hand(seat),
    ], unorderedEquals(deck.where((card) => card != 0)));
    finishByLeading(r);
    expect(view(r)['finishOrder'], [2, 0, 1]);
    expect(r.scores, [0, -1, 1]);
    final next = ClimbingRound(GameMode.banzi, previous: r, deck: deck);
    expect(next.turn, 1);
  });
}
