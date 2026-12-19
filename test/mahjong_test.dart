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

  test('three players end immediately on the first self-draw', () {
    final round = MahjongRound(
      seats: 3,
      dealer: 0,
      deck: _deck(
        [
          dealer,
          List.generate(13, (i) => 52 + i),
          List.generate(13, (i) => 72 + i),
        ],
        [49],
      ),
    );
    round.act(0, MahjongAction.selectSuit, b.index);
    expect(round.viewFor(0).suits[0], b);
    expect(round.viewFor(1).suits[0], isNull);
    round.act(1, MahjongAction.selectSuit, d.index);
    round.act(2, MahjongAction.selectSuit, d.index);
    expect(round.viewFor(0).actions, contains(MahjongAction.hu));
    expect(round.viewFor(1).drawnTile, isNull);
    round.act(0, MahjongAction.hu, null);
    expect(round.phase, RoundPhase.finished);
    expect(round.finishedSeats, [0]);
    expect(round.scores, [4, -2, -2]);
  });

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
      expect(round.viewFor(0).gangTiles, isEmpty);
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
}
