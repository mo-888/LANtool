import 'dart:math';

import 'cards.dart';
import 'game_round.dart';
import 'mode.dart';

const _threePlayerExcluded = {44, 49, 50, 51};
List<int> fastDeck(int seats) => [
  for (var id = 0; id < smallJoker; id++)
    if (seats == 4 || !_threePlayerExcluded.contains(id)) id,
];

Combination? fastCombination(
  List<int> cards, {
  required bool finishing,
  Combination? against,
}) {
  if (cards.isEmpty ||
      cards.any((card) => card < 0 || card >= smallJoker) ||
      cards.toSet().length != cards.length) {
    return null;
  }
  final groups = groupCardsByRank(cards);
  final ranks = groups.keys.toList();
  final size = cards.length;
  final high = ranks.last;
  final candidates = <Combination>[];
  void add(ComboKind kind, [int? rank, int length = 1]) {
    candidates.add(Combination(kind, rank ?? high, size, bodyLength: length));
  }

  if (ranks.length == 1) {
    switch (size) {
      case 1:
        add(ComboKind.single);
      case 2:
        add(ComboKind.pair);
      case 4:
        add(ComboKind.bomb);
    }
  }
  final consecutive = high <= 14 && high - ranks.first + 1 == ranks.length;
  if (consecutive) {
    if (size >= 5 && groups.values.every((group) => group.length == 1)) {
      add(ComboKind.straight);
    }
    if (ranks.length >= 2 &&
        groups.values.every((group) => group.length == 2)) {
      add(ComboKind.pairRun);
    }
  }
  final minimumBody = (size + 4) ~/ 5;
  final maximumBody = finishing ? size ~/ 3 : size ~/ 5;
  for (var length = minimumBody; length <= maximumBody; length++) {
    if (!finishing && size != length * 5) continue;
    for (final rank in ranks.reversed) {
      if (length > 1 && rank > 14) continue;
      final low = rank - length + 1;
      if (Iterable<int>.generate(
        length,
        (i) => low + i,
      ).every((r) => (groups[r]?.length ?? 0) == 3)) {
        add(
          length == 1 ? ComboKind.tripleTwo : ComboKind.planeTwo,
          rank,
          length,
        );
      }
    }
  }
  return candidates.where((candidate) {
    if (against == null) return true;
    if (candidate.kind == ComboKind.bomb && against.kind != ComboKind.bomb) {
      return true;
    }
    if (candidate.kind != against.kind || candidate.rank <= against.rank) {
      return false;
    }
    if (candidate.kind == ComboKind.tripleTwo ||
        candidate.kind == ComboKind.planeTwo) {
      return candidate.bodyLength == against.bodyLength;
    }
    return candidate.size == against.size;
  }).firstOrNull;
}

List<int> suggestFastPlay(
  List<int> hand,
  Combination? against, {
  bool opening = false,
  bool nextHasOne = false,
}) {
  if (hand.isEmpty) return [];
  bool legal(List<int> cards) =>
      (!opening || cards.contains(0)) &&
      (!nextHasOne ||
          cards.length != 1 ||
          cardRank(cards.single) == cardRank(hand.last)) &&
      fastCombination(
            cards,
            finishing: cards.length == hand.length,
            against: against,
          ) !=
          null;
  if (legal(hand)) return [...hand];
  if (opening) return hand.contains(0) ? [0] : [];
  final groups = groupCardsByRank(hand);
  if (against == null) {
    if (nextHasOne) return [hand.last];
    return [
      groups.values
          .firstWhere(
            (group) => group.length < 4,
            orElse: () => groups.values.first,
          )
          .first,
    ];
  }
  if (nextHasOne && against.kind == ComboKind.single && legal([hand.last])) {
    return [hand.last];
  }
  final (copies, length, attachments) = switch (against.kind) {
    ComboKind.single => (1, 1, 0),
    ComboKind.pair => (2, 1, 0),
    ComboKind.straight => (1, against.size, 0),
    ComboKind.pairRun => (2, against.size ~/ 2, 0),
    ComboKind.tripleTwo ||
    ComboKind.planeTwo => (3, against.bodyLength, 2 * against.bodyLength),
    ComboKind.bomb => (4, 1, 0),
    _ => (0, 0, 0),
  };
  final maxRank = length > 1 ? 14 : 15;
  for (var high = against.rank + 1; high <= maxRank; high++) {
    final low = high - length + 1;
    final body = [
      for (var rank = low; rank <= high; rank++) groups[rank] ?? [],
    ];
    if (body.any((group) => group.length < copies)) continue;
    final candidate = <int>[
      for (final group in body) ...group.take(copies),
      ...groups.entries
          .where((entry) => entry.key < low || entry.key > high)
          .expand((entry) => entry.value)
          .take(attachments),
    ];
    if (legal(candidate)) return candidate;
  }
  for (final group in groups.values) {
    if (group.length == 4 && legal(group)) return [...group];
  }
  return [];
}

class FastRound implements CardRound {
  FastRound({
    required this.seats,
    List<int>? deck,
    this.ranking = true,
    this.reportSingle = false,
    int? first,
  }) {
    if (seats != 3 && seats != 4) throw ArgumentError.value(seats, 'seats');
    final expected = fastDeck(seats);
    final shuffled = deck ?? (expected.toList()..shuffle(Random.secure()));
    if (shuffled.length != expected.length ||
        shuffled.toSet().length != expected.length ||
        !expected.every(shuffled.contains)) {
      throw ArgumentError('Invalid Fast deck.');
    }
    final perSeat = shuffled.length ~/ seats;
    _hands = [
      for (var seat = 0; seat < seats; seat++)
        shuffled.sublist(seat * perSeat, (seat + 1) * perSeat)..sort(),
    ];
    _turn = first ?? _hands.indexWhere((hand) => hand.contains(0));
    _opening = first == null;
    _scores = List.filled(seats, 0);
  }

  final int seats;
  final bool ranking;
  final bool reportSingle;
  late final List<List<int>> _hands;
  late final List<int> _scores;
  late int _turn;
  RoundPhase _phase = RoundPhase.playing;
  late bool _opening;
  int? _winningTeam;
  bool _doubleShutout = false;
  int? _lastPlayer;
  Combination? _lastCombination;
  List<int> _lastCards = const [];
  final _finishOrder = <int>[];
  final _trickPasses = <int>[];

  @override
  RoundPhase get phase => _phase;
  @override
  int get turn => _turn;
  @override
  int? get winner => _finishOrder.firstOrNull;
  @override
  int? get lastPlayer => _lastPlayer;
  @override
  Combination? get lastCombination => _lastCombination;
  @override
  List<int> get lastCards => List.unmodifiable(_lastCards);
  @override
  List<int> get trickPasses => List.unmodifiable(_trickPasses);
  @override
  List<int> get scores => List.unmodifiable(_scores);
  @override
  List<int> hand(int seat) => List.unmodifiable(_hands[seat]);
  @override
  int handCount(int seat) => _hands[seat].length;
  List<int> get finishOrder => List.unmodifiable(_finishOrder);
  bool get opening => _opening;
  int? get winningTeam => _winningTeam;
  bool get doubleShutout => _doubleShutout;

  @override
  void play(int seat, List<int> cards) {
    if (_phase != RoundPhase.playing || seat != _turn) {
      throw const GameRuleException('还没轮到你出牌。');
    }
    if (cards.isEmpty) {
      _pass(seat);
      return;
    }
    if (cards.any((card) => !_hands[seat].contains(card))) {
      throw const GameRuleException('所选牌不在你的手牌中。');
    }
    if (_opening && !cards.contains(0)) {
      throw const GameRuleException('第一手必须带黑桃 3。');
    }
    if (reportSingle &&
        cards.length == 1 &&
        _hands[_nextActive(seat)].length == 1 &&
        cardRank(cards.single) != cardRank(_hands[seat].last)) {
      throw const GameRuleException('下家报单，出单张时须出手里最大的单牌。');
    }
    final shape = fastCombination(
      cards,
      finishing: cards.length == _hands[seat].length,
      against: _lastCombination,
    );
    if (shape == null) {
      throw GameRuleException(
        _lastCombination == null ? '请选择合法牌型。' : '所选牌无法压过上一手。',
      );
    }
    _opening = false;
    _hands[seat].removeWhere(cards.contains);
    _lastPlayer = seat;
    _lastCards = [...cards]..sort();
    _lastCombination = shape;
    _trickPasses.clear();
    if (_hands[seat].isEmpty) {
      _finishOrder.add(seat);
      _settleIfFinished(seat);
    }
    if (_phase == RoundPhase.playing) _turn = _nextActive(seat);
  }

  void _pass(int seat) {
    final last = _lastPlayer;
    if (last == null) throw const GameRuleException('你需要领出一手牌。');
    if (suggestFastPlay(
      _hands[seat],
      _lastCombination,
      nextHasOne: reportSingle && _hands[_nextActive(seat)].length == 1,
    ).isNotEmpty) {
      throw const GameRuleException('有牌能压过上一手，必须出牌。');
    }
    _trickPasses.add(seat);
    if (Iterable<int>.generate(seats).every(
      (i) => i == last || _hands[i].isEmpty || _trickPasses.contains(i),
    )) {
      final partner = (last + 2) % seats;
      _turn = _hands[last].isNotEmpty
          ? last
          : seats == 4 && _hands[partner].isNotEmpty
          ? partner
          : _nextActive(last);
      _lastPlayer = null;
      _lastCards = const [];
      _lastCombination = null;
      _trickPasses.clear();
    } else {
      _turn = _nextActive(seat);
    }
  }

  int _nextActive(int after) {
    for (var offset = 1; offset <= seats; offset++) {
      final seat = (after + offset) % seats;
      if (_hands[seat].isNotEmpty) return seat;
    }
    throw StateError('No remaining Fast player.');
  }

  void _settleIfFinished(int seat) {
    if (seats == 3 && !ranking) {
      final dealt = fastDeck(seats).length ~/ seats;
      for (var i = 0; i < seats; i++) {
        if (i == seat) continue;
        final count = _hands[i].length;
        final penalty = count == dealt ? count * 2 : count;
        _scores[i] = -penalty;
        _scores[seat] += penalty;
      }
    } else if (seats == 3) {
      if (_finishOrder.length != 2) return;
      _finishOrder.add(_nextActive(seat));
      _scores[_finishOrder.first] = 2;
      _scores[_finishOrder.last] = -2;
    } else {
      if (_hands[(seat + 2) % 4].isNotEmpty) return;
      _winningTeam = fastTeam(seat);
      final losingHands = [
        for (var i = 0; i < seats; i++)
          if (fastTeam(i) != _winningTeam) _hands[i],
      ];
      _doubleShutout = losingHands.every((hand) => hand.isNotEmpty);
      final remaining = losingHands.fold(0, (sum, hand) => sum + hand.length);
      final points = remaining * (_doubleShutout ? 2 : 1);
      for (var i = 0; i < seats; i++) {
        _scores[i] = fastTeam(i) == _winningTeam ? points : -points;
      }
    }
    _phase = RoundPhase.finished;
  }
}
