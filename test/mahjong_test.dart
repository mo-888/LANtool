import 'package:flutter_test/flutter_test.dart';
import 'package:lantool/game/game_round.dart';
import 'package:lantool/game/mahjong.dart';
import 'package:lantool/game/mahjong_view.dart';

List<int> _deck(List<List<int>> hands, List<int> draws) {
  final prefix = [...hands.expand((hand) => hand), ...draws];
  expect(prefix.toSet(), hasLength(prefix.length));
  for (final hand in hands) {
    expect(hand, hasLength(13));
  }
  return [
    ...prefix,
    for (var id = 0; id < 108; id++)
      if (!prefix.contains(id)) id,
  ];
}

void _choose(MahjongRound round, List<TileSuit> suits) {
  for (final (seat, suit) in suits.indexed) {
    round.act(seat, MahjongAction.selectSuit, suit.index);
  }
}

List<int> _prepared(
  List<List<int>> start,
  List<int> draws, {
  int size = 136,
  int? tail,
}) {
  final reserved = [...start.expand((h) => h), ...draws, ?tail];
  expect(reserved.toSet(), hasLength(reserved.length));
  final rest = [
    for (var id = 0; id < size; id++)
      if (!reserved.contains(id)) id,
  ];
  final deck = <int>[];
  for (final hand in start) {
    deck.addAll(hand);
    final fill = 13 - hand.length;
    deck.addAll(rest.take(fill));
    rest.removeRange(0, fill);
  }
  return [...deck, ...draws, ...rest, ?tail];
}

void _respond(MahjongRound round, {Map<int, MahjongAction> calls = const {}}) {
  for (var seat = round.seats - 1; seat >= 0; seat--) {
    final actions = round.viewFor(seat).actions;
    if (actions.contains(MahjongAction.pass)) {
      round.act(seat, calls[seat] ?? MahjongAction.pass, null);
    }
  }
}

List<int> _physical(List<int> kinds) {
  final counts = List.filled(34, 0);
  return [for (final k in kinds) k * 4 + counts[k]++];
}

void main() {
  const b = TileSuit.bamboo;
  const d = TileSuit.dots;
  const dealer = [0, 4, 8, 12, 16, 20, 24, 28, 32, 36, 40, 44, 48];

  test(
    'ordinary, seven pairs and all-pungs scores respect the missing suit',
    () {
      expect(mahjongHuPoints([...dealer, 49], [], b), 1);
      expect(mahjongHuPoints([...dealer, 49], [], d), 0);
      expect(
        mahjongHuPoints(
          [0, 1, 4, 5, 8, 9, 12, 13, 16, 17, 20, 21, 24, 25],
          [],
          d,
        ),
        16,
      );
      expect(mahjongHuPoints([0, 1, 4, 5, 6, 28, 29, 30], [2, 6], d), 8);
      expect(mahjongHuPoints([32, 36, 40, 48, 49], [0, 1, 2], b), 0);
    },
  );

  test(
    'three-player blood battle retires winners and continues until two self-draws',
    () {
      final round = MahjongRound(
        seats: 3,
        dealer: 0,
        deck: _deck(
          [
            dealer,
            [1, 5, 9, 13, 17, 21, 25, 29, 33, 37, 41, 45, 52],
            List.generate(13, (i) => 72 + i),
          ],
          [49, 53],
        ),
      );
      round.act(0, MahjongAction.selectSuit, b.index);
      expect(round.viewFor(0).suits[0], b);
      expect(round.viewFor(1).suits[0], isNull);
      round.act(1, MahjongAction.selectSuit, b.index);
      round.act(2, MahjongAction.selectSuit, d.index);
      expect(round.viewFor(0).actions, contains(MahjongAction.hu));
      expect(round.viewFor(1).drawnTile, isNull);
      round.act(0, MahjongAction.hu, null);
      expect(round.phase, RoundPhase.playing);
      expect(round.turn, 1);
      expect(round.finishedSeats, [0]);
      expect(round.scores, [4, -2, -2]);
      round.act(1, MahjongAction.hu, null);
      expect(round.phase, RoundPhase.finished);
      expect(round.finishedSeats, [0, 1]);
      expect(round.scores, [4, 0, -4]);
      expect(round.nextDealer, 0);
    },
  );

  test(
    'missing suit tiles must go first and a concealed gang stays private',
    () {
      const hand = [0, 1, 2, 3, 4, 8, 12, 16, 20, 24, 28, 32, 36];
      final round = MahjongRound(
        seats: 3,
        dealer: 0,
        deck: _deck(
          [
            hand,
            List.generate(13, (i) => 39 + i),
            List.generate(13, (i) => 72 + i),
          ],
          [37],
        ),
      );
      _choose(round, [d, b, b]);
      expect(round.viewFor(0).gangTiles, [0]);
      expect(
        () => round.act(0, MahjongAction.discard, 4),
        throwsA(isA<GameRuleException>()),
      );
      final gangRound = MahjongRound(
        seats: 3,
        dealer: 0,
        deck: _deck(
          [
            hand,
            List.generate(13, (i) => 39 + i),
            List.generate(13, (i) => 72 + i),
          ],
          [37],
        ),
      );
      _choose(gangRound, [b, b, d]);
      expect(gangRound.viewFor(0).gangTiles, [0]);
      final wall = gangRound.viewFor(0).wallCount;
      gangRound.act(0, MahjongAction.gang, 0);
      expect(gangRound.viewFor(0).melds[0].single.kind, 0);
      expect(gangRound.viewFor(1).melds[0].single.kind, isNull);
      expect(gangRound.viewFor(0).wallCount, wall - 1);
      expect(gangRound.scores, [4, -2, -2]);
    },
  );

  test('two discard wins resolve together, then the next seat self-draws', () {
    const firstWait = [1, 4, 8, 12, 16, 20, 24, 36, 40, 44, 48, 52, 56];
    const secondWait = [2, 5, 9, 13, 17, 21, 25, 37, 41, 45, 49, 53, 57];
    const thirdWait = [72, 76, 80, 84, 88, 92, 96, 100, 104, 97, 101, 105, 85];
    final opening = [
      0,
      ...List.generate(70, (i) => i + 3)
          .where(
            (tile) => !firstWait.contains(tile) && !secondWait.contains(tile),
          )
          .take(12),
    ];
    final round = MahjongRound(
      seats: 4,
      dealer: 0,
      deck: _deck([opening, firstWait, secondWait, thirdWait], [60, 86]),
    );
    _choose(round, [b, b, b, d]);
    round.act(0, MahjongAction.discard, 0);
    final version = round.actionVersion;
    expect(round.viewFor(1).claimTile, 0);
    round.act(2, MahjongAction.hu, null);
    expect(round.actionVersion, version);
    expect(round.finishedSeats, isEmpty);
    round.act(1, MahjongAction.hu, null);
    expect(round.finishedSeats, [1, 2]);
    expect(round.nextDealer, 0);
    expect(round.phase, RoundPhase.playing);
    expect(round.turn, 3);
    expect(round.viewFor(1).actions, isEmpty);
    expect(round.viewFor(3).actions, contains(MahjongAction.hu));
    round.act(3, MahjongAction.hu, null);
    expect(round.finishedSeats, [1, 2, 3]);
    expect(round.phase, RoundPhase.finished);
    expect(round.scores, [-7, 1, 1, 5]);
  });

  test('three players may never call hu on a discard', () {
    const waiting = [1, 4, 8, 12, 16, 20, 24, 36, 40, 44, 48, 52, 56];
    final opening = [
      0,
      ...List.generate(
        71,
        (i) => i + 1,
      ).where((id) => !waiting.contains(id)).take(12),
    ];
    final round = MahjongRound(
      seats: 3,
      dealer: 0,
      deck: _deck(
        [opening, waiting, List.generate(13, (i) => 72 + i)],
        [60, 61],
      ),
    );
    _choose(round, [b, b, d]);
    round.act(0, MahjongAction.discard, 0);
    expect(round.viewFor(1).stage, MahjongStage.discard);
    expect(round.viewFor(1).actions, isNot(contains(MahjongAction.hu)));
  });

  for (final seats in [3, 4]) {
    test(
      '$seats seats exchange three physical tiles of one suit simultaneously',
      () {
        final round = MahjongRound(
          seats: seats,
          dealer: 0,
          exchange: true,
          deck: List.generate(108, (n) => n),
        );
        final initial = [for (var i = 0; i < seats; i++) round.hand(i)];
        final outgoing = [for (final hand in initial) hand.take(3).toList()];
        for (final invalid in [
          [0, 1],
          [0, 0, 1],
          [0, 1, seats * 13],
          [0, 1, 107],
        ]) {
          expect(
            () => round.act(0, MahjongAction.exchange, null, tiles: invalid),
            throwsA(isA<GameRuleException>()),
          );
        }
        for (var i = 0; i < seats; i++) {
          expect(round.viewFor(i).stage, MahjongStage.exchange);
          round.act(i, MahjongAction.exchange, null, tiles: outgoing[i]);
          if (i < seats - 1) {
            expect(round.hand(i), initial[i]);
            expect(round.viewFor(i).actions, isEmpty);
            final remote = MahjongView.fromJson(
              round.viewFor(seats - 1).toJson(),
            );
            expect(remote.exchangedSeats, [for (var n = 0; n <= i; n++) n]);
          }
        }
        final offset = List.generate(
          seats,
          (n) => n,
        ).singleWhere((i) => round.hand(i).contains(outgoing[0].first));
        expect(offset, isNot(0));
        for (var i = 0; i < seats; i++) {
          expect(
            round.hand(i),
            unorderedEquals([
              ...initial[i].where((id) => !outgoing[i].contains(id)),
              ...outgoing[(i - offset) % seats],
            ]),
          );
          expect(round.viewFor(i).actions, {MahjongAction.selectSuit});
        }
        _choose(round, List.filled(seats, b));
        expect(round.viewFor(0).stage, MahjongStage.discard);
      },
    );
  }

  test('Guangdong honors, legal structures and every big-hand category', () {
    int score(
      List<int> kinds, {
      List<MahjongMeld> melds = const [],
      int? robbed,
      bool heavenly = false,
    }) => guangdongHuPoints(
      _physical(kinds),
      melds,
      robbedTile: robbed == null ? null : robbed * 4,
      heavenly: heavenly,
    );
    expect(List.generate(7, (i) => TileSuit.labelFor(i + 27)), [
      '东',
      '南',
      '西',
      '北',
      '中',
      '发',
      '白',
    ]);
    expect(tileSuit(135), isNull);
    const small = [0, 1, 2, 9, 10, 11, 18, 19, 20, 30, 30, 30, 33, 33];
    expect(score(small), 2);
    expect(score(small, heavenly: true), 4);
    expect(score([0, 1, 2, 9, 10, 11, 18, 19, 20, 27, 28, 29, 33, 33]), 0);
    expect(score([0, 1, 2, 3, 4, 5, 6, 7, 8, 2, 3, 4, 8, 8]), 4);
    expect(score([27, 27, 27, 28, 28, 28, 29, 29, 29, 33, 33, 33, 32, 32]), 4);
    expect(score([0, 0, 0, 0, 2, 2, 28, 28, 30, 30, 8, 8, 33, 33]), 4);
    const pungs = [0, 0, 0, 9, 9, 9, 18, 18, 18, 29, 29, 29, 33, 33];
    expect(score(pungs), 4);
    expect(score(pungs, robbed: 0), 2);
    expect(score(pungs, robbed: 33), 4);
    expect(
      score(
        [33, 33],
        melds: [
          for (final k in [0, 9, 18, 21]) MahjongMeld(MeldType.openGang, k),
        ],
      ),
      4,
    );
    expect(score([31, 31, 31, 32, 32, 32, 33, 33, 33, 6, 7, 8, 28, 28]), 4);
    expect(
      score([27, 27, 27, 28, 28, 28, 29, 29, 29, 30, 30, 30, 8, 8], robbed: 27),
      4,
    );
    expect(score([27, 27, 27, 28, 28, 28, 29, 29, 29, 30, 30, 6, 7, 8]), 4);
    const orphans = [0, 8, 9, 17, 18, 26, 27, 28, 29, 30, 31, 32, 33];
    expect(score([...orphans, 0]), 4);
    expect(score([...orphans, 1]), 0);
  });

  test(
    'Guangdong heavenly win deals 136 tiles, pays four per opponent and retains dealer',
    () {
      final deck = _prepared([[], [], dealer, []], [49]);
      final round = MahjongRound(
        seats: 4,
        dealer: 2,
        guangdong: true,
        deck: deck,
      );
      final view = MahjongView.fromJson(round.viewFor(2).toJson());
      expect(view.guangdong, isTrue);
      expect(view.stage, MahjongStage.discard);
      expect(view.wallCount, 83);
      expect(view.actions, contains(MahjongAction.hu));
      round.act(2, MahjongAction.hu, null);
      expect(round.scores, [-4, -4, 12, -4]);
      expect(round.nextDealer, 2);
      expect(round.phase, RoundPhase.finished);
    },
  );

  for (final gd in [false, true]) {
    test('Open gang replacement pays exact scores, Sichuan=${!gd}', () {
      final round = MahjongRound(
        seats: 4,
        dealer: 0,
        guangdong: gd,
        deck: _prepared(
          [
            [0],
            [1, 2, 3, 4, 8, 12, 36, 40, 44, 48, 52, 56, 60],
            [],
            [],
          ],
          [70],
          size: gd ? 136 : 108,
          tail: 61,
        ),
      );
      if (!gd) _choose(round, [b, b, b, b]);
      round.act(0, MahjongAction.discard, 0);
      _respond(round, calls: {1: MahjongAction.gang});
      expect(round.viewFor(1).drawnTile, 61);
      expect(round.scores, gd ? [-3, 3, 0, 0] : [-2, 2, 0, 0]);
      round.act(1, MahjongAction.hu, null);
      expect(round.scores, gd ? [-9, 9, 0, 0] : [-7, 17, -5, -5]);
      expect(round.effect, 'hu');
      expect(round.nextDealer, 1);
      expect(round.phase, gd ? RoundPhase.finished : RoundPhase.playing);
    });

    test(
      'Added gang robbery chooses winners and payer by variant, Sichuan=${!gd}',
      () {
        final waiting = _physical([1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 12]);
        final waiting2 = [for (final tile in waiting) tile + 2];
        final round = MahjongRound(
          seats: 4,
          dealer: 0,
          guangdong: gd,
          deck: _prepared(
            [
              [0],
              [1, 2, 68],
              waiting,
              waiting2,
            ],
            [71, 65, 66, 67, 3],
            size: gd ? 136 : 108,
          ),
        );
        if (!gd) _choose(round, [b, b, b, b]);
        round.act(0, MahjongAction.discard, 0);
        if (gd) {
          expect(round.viewFor(2).actions, isNot(contains(MahjongAction.hu)));
        }
        _respond(round, calls: {1: MahjongAction.peng});
        round.act(1, MahjongAction.discard, 68);
        _respond(round);
        for (final seat in [2, 3, 0]) {
          round.act(seat, MahjongAction.discard, round.viewFor(seat).drawnTile);
          _respond(round);
        }
        expect(round.viewFor(1).gangTiles, contains(0));
        round.act(1, MahjongAction.gang, 0);
        expect(round.viewFor(3).robbingGang, isTrue);
        _respond(round, calls: {2: MahjongAction.hu, 3: MahjongAction.hu});
        expect(round.finishedSeats, gd ? [2] : [2, 3]);
        expect(round.scores, gd ? [0, -6, 6, 0] : [0, -4, 2, 2]);
        expect(round.nextDealer, gd ? 2 : 1);
        expect(round.viewFor(1).melds[1].single.type, MeldType.peng);
        expect(round.hand(1), isNot(contains(3)));
      },
    );
  }

  for (final gd in [false, true]) {
    test(
      'Wall exhaustion settles exact flower, waits and gang refunds, Sichuan=${!gd}',
      () {
        final hands = [
          [36, 37, 38, 39, ...List.generate(9, (i) => 72 + i)],
          _physical([0, 0, 1, 1, 3, 3, 4, 4, 6, 6, 7, 7, 8]),
          [33, 2, 9, 19, 22, 30, 40, 44, 53, 56, 60, 64, 68],
          [34, 3, 10, 18, 23, 31, 41, 45, 54, 57, 61, 65, 69],
        ];
        final size = gd ? 136 : 108;
        final rest = [
          for (var i = 0; i < size; i++)
            if (!hands.expand((h) => h).contains(i)) i,
        ];
        final wall = <int>[];
        // Keep the dealer holding the missing suit through the final turn.
        final replacement = rest.singleWhere((id) => id == 107);
        rest.remove(replacement);
        for (var turn = 0; rest.isNotEmpty; turn++) {
          final index = turn % 4 == 0
              ? rest.indexWhere((id) => id >= 81 && id < 107)
              : rest.indexWhere((id) => id < 72 || id >= 108);
          wall.add(rest.removeAt(index < 0 ? 0 : index));
        }
        final round = MahjongRound(
          seats: 4,
          dealer: 0,
          guangdong: gd,
          deck: [...hands.expand((h) => h), ...wall, replacement],
        );
        if (!gd) _choose(round, [b, b, b, b]);
        round.act(0, MahjongAction.gang, 9);
        expect(round.scores, [6, -2, -2, -2]);
        var discards = 0;
        while (round.phase == RoundPhase.playing && discards < size) {
          final seat = round.turn;
          final view = round.viewFor(seat);
          final hand = round.hand(seat);
          final missing = hand.where((id) => !gd && tileSuit(id) == b);
          final id = missing.isNotEmpty && !missing.contains(view.drawnTile)
              ? missing.first
              : view.drawnTile!;
          round.act(seat, MahjongAction.discard, id);
          _respond(round);
          discards++;
        }
        expect(round.phase, RoundPhase.finished);
        expect(round.viewFor(1).wallCount, 0);
        expect(round.nextDealer, 0);
        expect(round.scores, gd ? [6, -2, -2, -2] : [-48, 48, 0, 0]);
      },
    );
  }

  test('Sichuan ready settlement excludes four publicly exhausted tiles', () {
    final waiting = _physical([0, 0, 2, 2, 4, 4, 9, 9, 12, 12, 14, 14, 16]);
    final hands = [
      waiting,
      [5, 7, 12, 20, 24, 28, 32, 40, 44, 52, 60, 68, 69],
      [6, 13, 18, 21, 25, 29, 33, 41, 45, 53, 61, 70, 71],
    ];
    final round = MahjongRound(
      seats: 3,
      dealer: 0,
      deck: _prepared(hands, [65, 66, 67], size: 108),
    );
    _choose(round, [b, b, b]);
    var count = 0;
    while (round.phase == RoundPhase.playing && count++ < 108) {
      final seat = round.turn;
      round.act(seat, MahjongAction.discard, round.viewFor(seat).drawnTile!);
      _respond(round);
    }
    final rivers = round.viewFor(0).rivers.expand((r) => r);
    expect(rivers.where((id) => tileKind(id) == 16).length, 3);
    expect(round.phase, RoundPhase.finished);
    expect(round.scores, [0, 0, 0]);
  });

  test('Sichuan gang discard adds one fan and resumes after the discarder', () {
    final round = MahjongRound(
      seats: 4,
      dealer: 0,
      deck: _prepared(
        [
          [0],
          [1, 2, 3],
          [],
          [4, 8, 12, 16, 20, 24, 36, 40, 44, 48, 52, 56, 61],
        ],
        [63],
        size: 108,
        tail: 60,
      ),
    );
    _choose(round, [b, b, b, b]);
    round.act(0, MahjongAction.discard, 0);
    _respond(round, calls: {1: MahjongAction.gang});
    expect(round.effect, 'gang');
    round.act(1, MahjongAction.discard, 60);
    _respond(round, calls: {3: MahjongAction.hu});
    expect(round.scores, [-2, 0, 0, 2]);
    expect(round.turn, 2);
    expect(round.nextDealer, 3);
  });
}
