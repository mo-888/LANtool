import 'dart:math';

import 'cards.dart';
import 'game_round.dart';
import 'mode.dart';

bool _board(GameMode mode) =>
    mode == GameMode.banzi || mode == GameMode.banziFour;
bool _double(GameMode mode) =>
    mode == GameMode.doubleRun || mode == GameMode.guandan;
int _rank(int id) => cardRank(id % 54);
int _natural(int rank) => rank == 15 ? 2 : rank;
int _gdValue(int rank, int level) =>
    _natural(rank) == level ? 15 : _natural(rank);
bool _wild(int card, int level) =>
    card % 54 < 52 && card % 54 % 4 == 1 && _natural(_rank(card)) == level;

class ClimbingCombination extends Combination {
  const ClimbingCombination(
    super.kind,
    super.rank,
    super.size,
    this.tier,
    this.label,
  );
  final int tier;
  final String label;

  @override
  bool beats(Combination other) {
    if (other is! ClimbingCombination) return false;
    if (tier != other.tier) return tier > other.tier;
    if (kind != other.kind) return false;
    if (size != other.size) return tier > 0 && size > other.size;
    if (label != other.label && kind == ComboKind.straight) {
      return label == '同花顺';
    }
    return rank > other.rank;
  }
}

int? _runHigh(Iterable<int> ranks, GameMode mode) {
  final values = ranks.toSet();
  if (values.any((r) => r > 15)) return null;
  final orders = mode == GameMode.climb
      ? [
          <int>[14, 15, for (int i = 3; i <= 13; i++) i],
          <int>[for (int i = 3; i <= 15; i++) i],
        ]
      : mode == GameMode.guandan
      ? [
          <int>[14, 15, for (int i = 3; i <= 13; i++) i],
          <int>[15, for (int i = 3; i <= 14; i++) i],
        ]
      : [
          <int>[for (int i = 3; i <= 14; i++) i],
        ];
  int? best;
  for (final order in orders) {
    for (int i = 0; i <= order.length - values.length; i++) {
      final run = order.getRange(i, i + values.length);
      if (run.every(values.contains)) {
        final high = mode == GameMode.guandan ? _natural(run.last) : run.last;
        best = best == null ? high : max(high, best);
      }
    }
  }
  return best;
}

ClimbingCombination? _identify(GameMode mode, List<int> faces, int level) {
  final groups = <int, int>{};
  for (final face in faces) {
    final r = _rank(face);
    groups[r] = (groups[r] ?? 0) + 1;
  }
  final size = faces.length;
  final gd = mode == GameMode.guandan;
  final bd = _board(mode);
  final climb = mode == GameMode.climb;
  int value(int rank) => gd ? _gdValue(rank, level) : rank;
  ClimbingCombination shape(
    ComboKind k,
    int r, [
    int tier = 0,
    String? label,
  ]) => ClimbingCombination(k, r, size, tier, label ?? k.label);
  if (groups.length == 1) {
    final r = value(groups.keys.single);
    return switch (size) {
      1 => shape(ComboKind.single, r),
      2 => shape(ComboKind.pair, r),
      3 => bd ? shape(ComboKind.bomb, r, 1) : shape(ComboKind.triple, r),
      >= 4 => shape(
        ComboKind.bomb,
        r,
        bd
            ? 3
            : gd && size >= 6
            ? 3
            : 1,
        bd ? '豆' : '炸弹',
      ),
      _ => null,
    };
  }
  if (_double(mode) && size == 4 && groups[16] == 2 && groups[17] == 2) {
    return shape(ComboKind.rocket, 17, 5, gd ? '四王炸' : '天王炸弹');
  }
  final triples = groups.keys.where((r) => groups[r] == 3).toList();
  final pairs = groups.keys.where((r) => groups[r] == 2);
  if ((climb || gd) && triples.length == 1 && pairs.length == 1 && size == 5) {
    return shape(ComboKind.triplePair, value(triples.single));
  }
  if (climb &&
      triples.length >= 2 &&
      pairs.length == triples.length &&
      size == triples.length * 5) {
    final high = _runHigh(triples, mode);
    if (high != null) return shape(ComboKind.planePairs, high);
  }
  final high = _runHigh(groups.keys, mode);
  if (high == null || groups.values.toSet().length != 1) return null;
  final length = groups.length;
  final copies = groups.values.first;
  if (copies == 1 && (gd ? length == 5 : length >= (bd ? 3 : 5))) {
    final flush = (climb || gd) && faces.every((f) => f % 4 == faces.first % 4);
    return shape(
      ComboKind.straight,
      high,
      flush && gd ? 2 : 0,
      flush ? '同花顺' : '顺子',
    );
  }
  if (copies == 2 && (gd ? length == 3 : length >= (climb ? 2 : 3))) {
    return shape(
      ComboKind.pairRun,
      high,
      bd ? 2 : 0,
      bd
          ? '板子炮'
          : gd
          ? '三连对'
          : '连对',
    );
  }
  if (copies == 3 && (gd ? length == 2 : length >= (climb ? 2 : 3))) {
    return shape(
      ComboKind.plane,
      high,
      bd ? 4 : 0,
      bd
          ? '滚筒'
          : gd
          ? '钢板'
          : '三顺',
    );
  }
  return null;
}

ClimbingCombination? climbingCombination(
  GameMode mode,
  List<int> cards, {
  int level = 2,
  Map<int, int> wildcards = const {},
  ClimbingCombination? against,
}) {
  if (cards.isEmpty ||
      cards.toSet().length != cards.length ||
      cards.any((id) => id < 0 || id >= (_double(mode) ? 108 : 52))) {
    return null;
  }
  final wild = mode == GameMode.guandan
      ? cards.where((id) => _wild(id, level)).toList()
      : <int>[];
  if (wildcards.entries.any(
    (e) => !wild.contains(e.key) || e.value < 0 || e.value >= 52,
  )) {
    return null;
  }
  final allWild = wild.length == cards.length;
  if (allWild && wildcards.entries.any((e) => e.value != e.key % 54)) {
    return null;
  }
  final faces = [for (final id in cards) wildcards[id] ?? id % 54];
  final missing = allWild
      ? <int>[]
      : wild
            .where((id) => !wildcards.containsKey(id))
            .map(cards.indexOf)
            .toList();
  ClimbingCombination? result;
  // Ignore interchangeable suits unless they change the resulting combination.
  bool resolve(int index) {
    if (index == missing.length) {
      final combo = _identify(mode, faces, level);
      if (combo == null || (against != null && !combo.beats(against))) {
        return true;
      }
      if (result != null &&
          (result!.label != combo.label || result!.rank != combo.rank)) {
        return false;
      }
      result = combo;
      return true;
    }
    final pos = missing[index];
    for (int f = 0; f < 52; f++) {
      faces[pos] = f;
      if (!resolve(index + 1)) return false;
    }
    return true;
  }

  return resolve(0) ? result : null;
}

class ClimbingRound implements CardRound, InteractiveRound {
  ClimbingRound(
    this.mode, {
    int? first,
    ClimbingRound? previous,
    List<int>? deck,
  }) {
    if (mode != GameMode.climb && !_double(mode) && !_board(mode)) {
      throw ArgumentError.value(mode);
    }
    if (previous?.mode != mode || previous?.phase != RoundPhase.finished) {
      previous = null;
    }
    if (first != null && (first < 0 || first >= seats)) {
      throw ArgumentError.value(first);
    }
    final size = _double(mode) ? 108 : 52;
    final pile =
        deck ?? (List.generate(size, (i) => i)..shuffle(Random.secure()));
    if (pile.length != size ||
        pile.toSet().length != size ||
        pile.any((i) => i < 0 || i >= size)) {
      throw ArgumentError.value(deck, 'deck');
    }
    final dealt = mode == GameMode.banzi
        ? pile.where((card) => card != 0).toList()
        : pile;
    final perSeat = dealt.length ~/ seats;
    _hands = [
      for (int s = 0; s < seats; s++)
        dealt.sublist(s * perSeat, (s + 1) * perSeat)..sort(),
    ];
    _scores = List.filled(seats, 0);
    _captured = List.filled(seats, 0);
    _teams = List.generate(seats, (s) => s % 2);
    _active = List.filled(seats, true);
    _turn = first ?? Random.secure().nextInt(seats);
    if (mode == GameMode.climb) _turn = _hands.indexWhere((h) => h.contains(0));
    if (mode == GameMode.doubleRun &&
        previous != null &&
        previous._order[1] % 2 != previous._order.first % 2) {
      _turn = previous._order.first;
    }
    if (mode == GameMode.guandan &&
        previous != null &&
        previous._matchWinner == null) {
      _levels = [...previous._levels];
      _attempts = [...previous._attempts];
      _levelTeam = previous._order.first % 2;
      _level = _levels[_levelTeam!];
      _startTribute(previous._order);
    }
    if (mode == GameMode.banzi) {
      if (previous != null) _turn = previous._order.last;
      _dealer = _turn;
      _contract = '三人上中下游';
      _heavenlyHand();
    }
    if (mode == GameMode.banziFour) {
      _dealer = _hands.indexWhere((h) => h.contains(16));
      _turn = _dealer!;
      _stage = 'bid';
      _heavenlyHand();
    }
  }

  final GameMode mode;
  int get seats => mode.seats;
  late final List<List<int>> _hands;
  late final List<int> _scores, _captured, _teams;
  late final List<bool> _active;
  late int _turn;
  String _stage = 'playing';
  final _order = <int>[], _passes = <int>[];
  int? _lastPlayer,
      _winner,
      _dealer,
      _bidder,
      _counter,
      _called,
      _levelTeam,
      _matchWinner;
  ClimbingCombination? _combo;
  List<int> _lastCards = [];
  Map<int, int> _lastWild = {};
  int _table = 0, _asked = 0;
  final _multipliers = [1, 1];
  String? _contract;
  int _level = 2;
  int get level => _level;
  bool _partnerRevealed = false;
  List<int> _levels = [2, 2], _attempts = [0, 0];
  final _donors = <int>[], _receivers = <int>[];
  final _gifts = <int, int>{}, _exchange = <int, int>{};
  int? _nextLead;
  @override
  String? effect;
  @override
  RoundPhase get phase => switch (_stage) {
    'finished' => RoundPhase.finished,
    'playing' => RoundPhase.playing,
    _ => RoundPhase.bidding,
  };
  @override
  int get turn => _turn;
  @override
  int? get winner => _winner;
  @override
  int? get lastPlayer => _lastPlayer;
  @override
  ClimbingCombination? get lastCombination => _combo;
  @override
  List<int> get lastCards => List.unmodifiable(_lastCards);
  @override
  List<int> get trickPasses => List.unmodifiable(_passes);
  @override
  List<int> get scores => List.unmodifiable(_scores);
  @override
  List<int> hand(int seat) => List.unmodifiable(_hands[seat]);
  @override
  int handCount(int seat) => _hands[seat].length;

  List<int> get _seats => List.generate(seats, (i) => i);
  int _next(int seat) => (seat + 1) % seats;
  int _nextActive(int from) {
    var s = from;
    for (int i = 0; i < seats; i++) {
      s = _next(s);
      if (_active[s] && _hands[s].isNotEmpty) return s;
    }
    throw StateError('所有参战者均已出完');
  }

  void _require(int seat, String stage) {
    if (seat != turn || _stage != stage) {
      throw const GameRuleException('当前不能执行该操作。');
    }
  }

  void bid(int seat, bool yes) {
    _require(seat, 'bid');
    _asked++;
    if (yes) {
      _bidder = seat;
      _stage = 'counter';
      _turn = _next(seat);
    } else if (_asked == seats) {
      _stage = 'partner';
      _turn = _dealer!;
    } else {
      _turn = _next(seat);
    }
  }

  void counter(int seat, bool yes) {
    _require(seat, 'counter');
    if (yes) {
      _counter = seat;
      for (final s in _seats) {
        _active[s] = s == seat || s == _bidder;
      }
    }
    _contract = yes ? '反包' : '包牌';
    _turn = _bidder!;
    _stage = 'playing';
  }

  void choosePartner(int seat, int card) {
    _require(seat, 'partner');
    final partner = _hands.indexWhere((h) => h.contains(card));
    if (partner < 0 || partner == seat) {
      throw const GameRuleException('请叫一张自己没有的牌。');
    }
    _called = card;
    for (final s in _seats) {
      _teams[s] = (s == seat || s == partner) ? 0 : 1;
    }
    _contract = '两两对打';
    _stage = 'playing';
  }

  void _heavenlyHand() {
    int? win;
    int bestLength = 0, bestHigh = 0;
    bool unique = false;
    for (int i = 0; i < seats; i++) {
      final s = (_dealer! + i) % seats;
      final groups = groupCardsByRank(_hands[s]);
      if (_hands[s].length == 13 && groups.length == 13 && win == null) {
        win = s;
        unique = true;
      }
      int run = 0;
      for (int r = 3; r <= 14; r++) {
        run = groups[r]?.length == 4 ? run + 1 : 0;
        if (run >= 3 &&
            (run > bestLength || run == bestLength && r > bestHigh)) {
          win = s;
          unique = false;
          bestLength = run;
          bestHigh = r;
        }
      }
    }
    if (win == null) return;
    final points = unique ? 6 : 12;
    for (final s in _seats) {
      _scores[s] = s == win ? points * (seats - 1) : -points;
    }
    _order.add(win);
    _order.addAll(_seats.where((s) => s != win));
    effect = unique ? '十三烂' : '滚龙';
    _finish(win);
  }

  void _startTribute(List<int> order) {
    final doubleUp = order[1] % 2 == order.first % 2;
    _donors.addAll(doubleUp ? order.skip(2) : [order.last]);
    _receivers.addAll(doubleUp ? order.take(2) : [order.first]);
    final royal = _donors
        .expand((s) => _hands[s])
        .where((id) => id % 54 == bigJoker)
        .length;
    if (royal == 2) {
      effect = '抗贡';
      _turn = order.first;
      return;
    }
    _turn = _donors.first;
    _stage = 'tribute';
  }

  List<int> _choices(int seat) {
    if (seat != turn) return [];
    if (_stage == 'partner') {
      return [
        for (int i = 0; i < 52; i++)
          if (!_hands[seat].contains(i)) i,
      ];
    }
    if (_stage == 'chooseTribute') return _gifts.values.toList();
    if (_stage == 'return') {
      return _hands[seat].where((id) => !_gifts.containsValue(id)).toList();
    }
    if (_stage != 'tribute') return [];
    final eligible = _hands[seat].where((id) => !_wild(id, level)).toList();
    final best = eligible.map((id) => _gdValue(_rank(id), level)).reduce(max);
    return eligible.where((id) => _gdValue(_rank(id), level) == best).toList();
  }

  void tribute(int seat, int card) {
    _require(seat, 'tribute');
    if (!_choices(seat).contains(card)) {
      throw const GameRuleException('请选择手中最大的非逢人配单牌。');
    }
    _gifts[seat] = card;
    if (_gifts.length < _donors.length) {
      _turn = _donors.last;
      return;
    }
    _turn = _receivers.first;
    final ordered = _donors.toList()
      ..sort(
        (a, b) => _gdValue(
          _rank(_gifts[b]!),
          level,
        ).compareTo(_gdValue(_rank(_gifts[a]!), level)),
      );
    if (ordered.length == 2 &&
        _gdValue(_rank(_gifts[ordered.first]!), level) ==
            _gdValue(_rank(_gifts[ordered.last]!), level)) {
      _stage = 'chooseTribute';
    } else {
      _receive(ordered.first);
    }
  }

  void _receive(int headDonor) {
    final donors = [headDonor, ..._donors.where((s) => s != headDonor)];
    for (int i = 0; i < donors.length; i++) {
      final d = donors[i], r = _receivers[i], card = _gifts[d]!;
      _exchange[r] = d;
      _hands[d].remove(card);
      _hands[r].add(card);
      _hands[r].sort();
    }
    _nextLead = headDonor;
    _stage = 'return';
  }

  void chooseTribute(int seat, int card) {
    _require(seat, 'chooseTribute');
    if (!_choices(seat).contains(card)) {
      throw const GameRuleException('请选择已亮出的贡牌。');
    }
    _receive(_donors.firstWhere((s) => _gifts[s] == card));
  }

  void returnTribute(int seat, int card) {
    _require(seat, 'return');
    if (!_choices(seat).contains(card)) {
      throw const GameRuleException('请从原手牌中选一张还贡。');
    }
    final d = _exchange.remove(seat)!;
    _hands[seat].remove(card);
    _hands[d].add(card);
    _hands[d].sort();
    _returned[seat] = card;
    if (_exchange.isNotEmpty) {
      _turn = _exchange.keys.first;
    } else {
      _stage = 'playing';
      _turn = _nextLead!;
    }
  }

  final _returned = <int, int>{};

  @override
  void play(int seat, List<int> cards) => playDeclared(seat, cards);

  void playDeclared(
    int seat,
    List<int> cards, {
    Map<int, int> wildcards = const {},
  }) {
    _require(seat, 'playing');
    if (cards.isEmpty) {
      if (wildcards.isNotEmpty) throw const GameRuleException('过牌时不能声明逢人配。');
      _pass(seat);
      return;
    }
    if (cards.any((id) => !_hands[seat].contains(id))) {
      throw const GameRuleException('请选择自己的手牌。');
    }
    final combo = climbingCombination(
      mode,
      cards,
      level: level,
      wildcards: wildcards,
      against: _combo,
    );
    if (combo == null) {
      throw GameRuleException(
        mode == GameMode.guandan ? '牌型无效、无法压牌或需要声明逢人配。' : '牌型无效或无法压过上家。',
      );
    }
    _hands[seat].removeWhere(cards.contains);
    if (_called != null && cards.contains(_called)) _partnerRevealed = true;
    _lastPlayer = seat;
    _lastCards = [...cards];
    _lastWild = {...wildcards};
    _combo = combo;
    _passes.clear();
    _table += cards.length;
    if (mode == GameMode.doubleRun && combo.tier > 0) {
      final mul = combo.kind == ComboKind.rocket ? 4 : combo.size - 3;
      _multipliers[seat % 2] = max(_multipliers[seat % 2], mul);
    }
    if (_hands[seat].isEmpty) {
      _order.add(seat);
      _settleIfFinished(seat);
    }
    if (_stage == 'playing') _turn = _nextActive(seat);
  }

  void _pass(int seat) {
    final last = _lastPlayer;
    if (last == null) throw const GameRuleException('首出不能过牌。');
    _passes.add(seat);
    final everyonePassed = _seats.every(
      (s) =>
          !_active[s] || _hands[s].isEmpty || s == last || _passes.contains(s),
    );
    if (everyonePassed) {
      _capture();
      final partner = (last + 2) % seats;
      _turn = _hands[last].isNotEmpty
          ? last
          : _double(mode) && _hands[partner].isNotEmpty
          ? partner
          : _nextActive(last);
      _lastPlayer = null;
      _lastCards = [];
      _lastWild = {};
      _combo = null;
      _passes.clear();
      _table = 0;
    } else {
      _turn = _nextActive(seat);
    }
  }

  void _capture() {
    if (!_board(mode)) return;
    final last = _lastPlayer!, combo = _combo!;
    _captured[last] += _table;
    final extra = combo.tier == 3
        ? (combo.rank == 15 ? 2 : 1)
        : combo.tier == 4
        ? 3
        : 0;
    for (final s in _seats.where((s) => s != last && _active[s])) {
      _scores[s] -= extra;
      _scores[last] += extra;
    }
  }

  void _teamScore(int side, int points) {
    for (final s in _seats) {
      _scores[s] += _teams[s] == side ? points : -points;
    }
  }

  void _finish(int seat) {
    _stage = 'finished';
    _winner = seat;
  }

  void _settleIfFinished(int seat) {
    final head = _order.first;
    if (mode == GameMode.climb) {
      for (final s in _seats.where((s) => s != head)) {
        final left = handCount(s);
        final multiplier = left == 13
            ? 4
            : left >= 10
            ? 3
            : left >= 7
            ? 2
            : 1;
        _scores[s] = -left * multiplier;
        _scores[head] -= _scores[s];
      }
      _finish(head);
      return;
    }
    if (_double(mode)) {
      if (!_order.contains((seat + 2) % 4)) return;
      // When the top two are partners, the two unfinished seats still share third
      // place. Both must pay tribute; neither donor's relative position matters.
      _order.addAll(_seats.where((s) => !_order.contains(s)));
      final place = _order.indexOf((head + 2) % 4) + 1;
      if (mode == GameMode.doubleRun) {
        final base = place == 2
            ? 4
            : place == 3
            ? 2
            : 0;
        _teamScore(head % 2, base * _multipliers[head % 2]);
        effect = place == 2
            ? '双扣'
            : place == 3
            ? '单扣'
            : '平扣';
      } else {
        final side = head % 2, up = 5 - place;
        final playedAce = level == 14 && _levelTeam != null;
        if (playedAce && _levelTeam == side && place <= 3) {
          _matchWinner = side;
          effect = '过 A';
        } else {
          _levels[side] = min(14, _levels[side] + up);
          effect = '升 $up 级';
          if (playedAce) {
            final aceSide = _levelTeam!;
            if (++_attempts[aceSide] == 3) {
              _levels[aceSide] = 2;
              _attempts[aceSide] = 0;
              effect = '三次打 A 未过，回到 2';
            }
          }
        }
        _teamScore(side, up);
      }
      _finish(head);
      return;
    }
    if (mode == GameMode.banzi) {
      if (_order.length != 2) return;
      _order.add(_nextActive(seat));
      _capture();
      _scores[head]++;
      _scores[_order.last]--;
      _finish(head);
      return;
    }
    if (_bidder != null) {
      _capture();
      final b = _bidder!;
      if (_counter != null) {
        final points = seat == b ? 18 : -9;
        _scores[b] += points;
        _scores[_counter!] -= points;
      } else {
        for (final s in _seats.where((s) => s != b)) {
          final points = seat == b ? 3 : -3;
          _scores[b] += points;
          _scores[s] -= points;
        }
      }
      _finish(head);
      return;
    }
    final doubleWin = _order.length == 2 && _teams[head] == _teams[seat];
    if (!doubleWin && _order.length != 3) return;
    _capture();
    if (doubleWin) {
      effect = '双飞';
      _teamScore(_teams[head], 2);
      _finish(head);
    } else {
      final fourth = _nextActive(seat);
      _order.add(fourth);
      _captured[head] += _captured[fourth];
      _captured[fourth] = 0;
      final total = [0, 0];
      for (final s in _seats) {
        total[_teams[s]] += _captured[s];
      }
      final side = total[0] == total[1]
          ? _teams[head]
          : total[0] > total[1]
          ? 0
          : 1;
      _teamScore(side, 1);
      _finish(_order.firstWhere((s) => _teams[s] == side));
    }
  }

  @override
  void act(int seat, String action, Map<String, dynamic> arguments) {
    final choice = arguments['card'], yes = arguments['yes'];
    switch (action) {
      case 'play':
        final raw = arguments['cards'];
        final declared = arguments['wildcards'] ?? {};
        if (raw is! List || raw.any((id) => id is! int) || declared is! Map) {
          throw const GameRuleException('出牌参数有误。');
        }
        final wild = <int, int>{};
        for (final e in declared.entries) {
          final id = int.tryParse(e.key.toString());
          if (id == null || e.value is! int) {
            throw const GameRuleException('逢人配声明有误。');
          }
          wild[id] = e.value as int;
        }
        playDeclared(seat, raw.cast<int>(), wildcards: wild);
      case 'bid' when yes is bool:
        bid(seat, yes);
      case 'counter' when yes is bool:
        counter(seat, yes);
      case 'partner' when choice is int:
        choosePartner(seat, choice);
      case 'tribute' when choice is int:
        tribute(seat, choice);
      case 'chooseTribute' when choice is int:
        chooseTribute(seat, choice);
      case 'return' when choice is int:
        returnTribute(seat, choice);
      default:
        throw const GameRuleException('未知操作或参数有误。');
    }
  }

  @override
  Map<String, dynamic> viewFor(int seat) => {
    'stage': _stage,
    'choices': _choices(seat),
    'level': level,
    'levels': [..._levels],
    'aceAttempts': [..._attempts],
    'wildcards': mode == GameMode.guandan
        ? _hands[seat].where((id) => _wild(id, level)).toList()
        : <int>[],
    'lastWildcards': {
      for (final e in _lastWild.entries) e.key.toString(): e.value,
    },
    'combinationLabel': _combo?.label,
    'finishOrder': [..._order],
    'captured': [..._captured],
    'contract': _contract,
    'dealer': _dealer,
    'calledCard': _called,
    if (_called != null &&
        (_partnerRevealed ||
            phase == RoundPhase.finished ||
            _hands[seat].contains(_called)))
      'teams': [..._teams],
    'bidder': _bidder,
    'counterBidder': _counter,
    'active': [..._active],
    'matchWinner': _matchWinner,
    'gifts': {for (final e in _gifts.entries) e.key.toString(): e.value},
    'returned': {for (final e in _returned.entries) e.key.toString(): e.value},
  };
}
