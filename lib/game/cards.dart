enum ComboKind {
  single('单张'),
  pair('对子'),
  triple('三张'),
  tripleSingle('三带一'),
  triplePair('三带对'),
  tripleTwo('三带二'),
  straight('顺子'),
  pairRun('连对'),
  plane('飞机'),
  planeSingles('飞机带单'),
  planePairs('飞机带对'),
  planeTwo('飞机带翅膀'),
  fourSingles('四带二'),
  fourPairs('四带两对'),
  bomb('炸弹'),
  rocket('王炸');

  const ComboKind(this.label);
  final String label;
}

const smallJoker = 52;
const bigJoker = 53;

int cardRank(int card) => card < smallJoker ? 3 + card ~/ 4 : card - 36;

String cardRankLabel(int card) {
  final rank = cardRank(card);
  return switch (rank) {
    11 => 'J',
    12 => 'Q',
    13 => 'K',
    14 => 'A',
    15 => '2',
    16 => '小王',
    17 => '大王',
    _ => '$rank',
  };
}

String cardSuit(int card) => card >= smallJoker ? '' : '♠♥♣♦'[card % 4];
bool cardIsRed(int card) =>
    card == bigJoker || (card < smallJoker && card.isOdd);

class Combination {
  const Combination(this.kind, this.rank, this.size, {this.bodyLength = 1});

  final ComboKind kind;
  final int rank;
  final int size;
  final int bodyLength;

  bool beats(Combination other) {
    if (other.kind == ComboKind.rocket) return false;
    if (kind == ComboKind.rocket) return true;
    if (kind == ComboKind.bomb && other.kind != ComboKind.bomb) return true;
    return kind == other.kind && size == other.size && rank > other.rank;
  }

  static Combination? identify(List<int> cards, {Combination? against}) {
    if (cards.isEmpty || cards.length > 20) return null;
    if (cards.any((card) => card < 0 || card > bigJoker) ||
        cards.toSet().length != cards.length) {
      return null;
    }
    for (final shape in _combinations(cards)) {
      if (against == null || shape.beats(against)) return shape;
    }
    return null;
  }

  static Iterable<Combination> _combinations(List<int> cards) sync* {
    final groups = groupCardsByRank(cards);
    final ranks = groups.keys.toList();
    final sizes = [for (final rank in ranks) groups[rank]!.length];
    final size = cards.length;
    Combination shape(ComboKind kind, [int? rank]) =>
        Combination(kind, rank ?? ranks.last, size);

    if (ranks.length == 1) {
      yield shape(switch (size) {
        1 => ComboKind.single,
        2 => ComboKind.pair,
        3 => ComboKind.triple,
        _ => ComboKind.bomb,
      });
      return;
    }
    if (size == 2 && ranks.first == 16 && ranks.last == 17) {
      yield shape(ComboKind.rocket);
      return;
    }
    if (ranks.length == 2 && sizes.contains(3)) {
      final body = ranks[sizes.indexOf(3)];
      if (size == 4) yield shape(ComboKind.tripleSingle, body);
      if (size == 5) yield shape(ComboKind.triplePair, body);
    }
    if (sizes.contains(4)) {
      final body = ranks[sizes.indexOf(4)];
      if (size == 6 &&
          ranks.length == 3 &&
          !(ranks.contains(16) && ranks.contains(17))) {
        yield shape(ComboKind.fourSingles, body);
      }
      if (size == 8 && sizes.where((count) => count == 2).length == 2) {
        yield shape(ComboKind.fourPairs, body);
      }
    }
    final consecutive =
        ranks.last <= 14 && ranks.last - ranks.first + 1 == ranks.length;
    if (consecutive) {
      if (size >= 5 && sizes.every((count) => count == 1)) {
        yield shape(ComboKind.straight);
      }
      if (ranks.length >= 3 && sizes.every((count) => count == 2)) {
        yield shape(ComboKind.pairRun);
      }
      if (sizes.every((count) => count == 3)) yield shape(ComboKind.plane);
    }
    for (final (kind, width) in [
      (ComboKind.planeSingles, 4),
      (ComboKind.planePairs, 5),
    ]) {
      if (size % width != 0 || size ~/ width < 2) continue;
      final length = size ~/ width;
      for (var high = 14; high >= 3 + length - 1; high--) {
        final low = high - length + 1;
        if (!List.generate(
          length,
          (i) => low + i,
        ).every((rank) => groups[rank]?.length == 3)) {
          continue;
        }
        if (kind == ComboKind.planePairs &&
            ranks
                .where((rank) => rank < low || rank > high)
                .any((rank) => groups[rank]!.length != 2)) {
          continue;
        }
        if (kind == ComboKind.planeSingles &&
            ranks.contains(16) &&
            ranks.contains(17)) {
          continue;
        }
        yield shape(kind, high);
      }
    }
  }
}

Map<int, List<int>> groupCardsByRank(Iterable<int> cards) {
  final sorted = cards.toList()..sort();
  final groups = <int, List<int>>{};
  for (final card in sorted) {
    (groups[cardRank(card)] ??= []).add(card);
  }
  return groups;
}

List<int> suggestPlay(List<int> hand, Combination? against) {
  if (hand.isEmpty) return [];
  final groups = groupCardsByRank(hand);
  if (against == null) {
    if (Combination.identify(hand) != null) return [...hand];
    // Keep bombs intact when there is an ordinary lead available.
    final lead = groups.values.firstWhere(
      (cards) => cards.length < 4,
      orElse: () => groups.values.first,
    );
    return [...lead];
  }

  final (
    bodyCopies,
    bodyLength,
    extraSingles,
    extraPairs,
  ) = switch (against.kind) {
    ComboKind.single => (1, 1, 0, 0),
    ComboKind.pair => (2, 1, 0, 0),
    ComboKind.triple => (3, 1, 0, 0),
    ComboKind.tripleSingle => (3, 1, 1, 0),
    ComboKind.triplePair => (3, 1, 0, 1),
    ComboKind.tripleTwo => (3, 1, 2, 0),
    ComboKind.straight => (1, against.size, 0, 0),
    ComboKind.pairRun => (2, against.size ~/ 2, 0, 0),
    ComboKind.plane => (3, against.size ~/ 3, 0, 0),
    ComboKind.planeSingles => (3, against.size ~/ 4, against.size ~/ 4, 0),
    ComboKind.planePairs => (3, against.size ~/ 5, 0, against.size ~/ 5),
    ComboKind.planeTwo => (3, against.bodyLength, against.bodyLength * 2, 0),
    ComboKind.fourSingles => (4, 1, 2, 0),
    ComboKind.fourPairs => (4, 1, 0, 2),
    ComboKind.bomb => (4, 1, 0, 0),
    ComboKind.rocket => (0, 0, 0, 0),
  };
  final lastRank = bodyLength > 1 ? 14 : 17;
  for (var high = against.rank + 1; high <= lastRank; high++) {
    final low = high - bodyLength + 1;
    final body = [
      for (var rank = low; rank <= high; rank++) groups[rank] ?? <int>[],
    ];
    if (body.any((cards) => cards.length < bodyCopies)) continue;
    final outside = [
      for (final entry in groups.entries)
        if (entry.key < low || entry.key > high) entry.value,
    ];
    final singles = <int>[];
    for (final group in outside) {
      if (singles.length == extraSingles) break;
      if (against.kind == ComboKind.fourSingles) {
        if (group.first == bigJoker && singles.contains(smallJoker)) continue;
        singles.add(group.first);
      } else {
        for (final card in group) {
          if (singles.length == extraSingles) break;
          if (card != bigJoker || !singles.contains(smallJoker)) {
            singles.add(card);
          }
        }
      }
    }
    final pairs = outside
        .where((cards) => cards.length >= 2)
        .take(extraPairs)
        .toList();
    if (singles.length != extraSingles || pairs.length != extraPairs) continue;
    final candidate = [
      for (final cards in body) ...cards.take(bodyCopies),
      ...singles,
      for (final cards in pairs) ...cards.take(2),
    ];
    if (Combination.identify(candidate, against: against) != null) {
      return candidate;
    }
  }
  for (final cards in groups.values.where((cards) => cards.length == 4)) {
    if (Combination.identify(cards, against: against) != null) {
      return [...cards];
    }
  }
  final jokers = [
    if (hand.contains(smallJoker)) smallJoker,
    if (hand.contains(bigJoker)) bigJoker,
  ];
  return jokers.length == 2 &&
          Combination.identify(jokers, against: against) != null
      ? jokers
      : [];
}
