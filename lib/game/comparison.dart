import 'dart:math' as math;

import 'game_round.dart';
import 'mode.dart';

int _face(int card) => (card ~/ 4 + 2) % 13 + 1; // Same card IDs as cards.dart.
int _high(int card) => _face(card) == 1 ? 14 : _face(card);

class HandRank implements Comparable<HandRank> {
  const HandRank(this.label, this.key, [this.multiplier = 1]);
  final String label;
  final List<int> key;
  final int multiplier;

  @override
  int compareTo(HandRank other) {
    for (var i = 0; i < math.min(key.length, other.key.length); i++) {
      final cmp = key[i].compareTo(other.key[i]);
      if (cmp != 0) return cmp;
    }
    return key.length.compareTo(other.key.length);
  }
}

Map<int, int> _counts(Iterable<int> ranks) {
  final counts = <int, int>{};
  for (final rank in ranks) {
    counts.update(rank, (n) => n + 1, ifAbsent: () => 1);
  }
  return counts;
}

int _top(List<int> cards) =>
    cards.map((c) => _face(c) * 4 + 3 - c % 4).reduce(math.max);

HandRank bullRank(List<int> cards) {
  final faces = cards.map(_face).toList();
  final points = faces.map((r) => math.min(10, r)).toList();
  final total = points.reduce((a, b) => a + b);
  final top = _top(cards);
  if (points.every((p) => p < 5) && total <= 10) {
    return HandRank('五小牛', [13, top], 6);
  }
  final quad = _counts(faces).entries.where((e) => e.value == 4).firstOrNull;
  if (quad != null) return HandRank('炸弹牛', [12, quad.key, top], 5);
  if (faces.every((r) => r > 10)) return HandRank('五花牛', [11, top], 4);
  for (var i = 0; i < 4; i++) {
    for (var j = i + 1; j < 5; j++) {
      if ((total - points[i] - points[j]) % 10 == 0) {
        final n = total % 10;
        return HandRank(
          n == 0 ? '牛牛' : '牛$n',
          [n == 0 ? 10 : n, top],
          n == 0
              ? 3
              : n >= 7
              ? 2
              : 1,
        );
      }
    }
  }
  return HandRank('无牛', [0, top]);
}

HandRank dukesRank(List<int> cards) {
  final faces = cards.map(_face).toList();
  final court = faces.where((f) => f > 10).length;
  if (faces.toSet().length == 1) {
    return court == 3
        ? HandRank('大三公', [12, faces.first], 9)
        : HandRank('小三公', [11, faces.first], 7);
  }
  final top = _top(cards);
  if (court == 3) return HandRank('混三公', [10, top], 5);
  final sum = faces.fold<int>(0, (s, f) => s + (f >= 10 ? 0 : f)) % 10;
  return HandRank('$sum 点', [sum, court, top], sum >= 8 ? 3 : 1);
}

HandRank _pokerRank(List<int> cards, {required bool flower}) {
  final counts = _counts(cards.map(_high));
  final ranks = counts.keys.toList()..sort((a, b) => b.compareTo(a));
  final groups = ranks.toList()
    ..sort((a, b) {
      final cmp = counts[b]!.compareTo(counts[a]!);
      return cmp != 0 ? cmp : b.compareTo(a);
    });
  final flush = cards.every((c) => c % 4 == cards.first % 4);
  final size = cards.length;
  var straight = 0;
  if (ranks.length == size) {
    if (ranks.first - ranks.last == size - 1) straight = ranks.first;
    if (ranks.first == 14 && ranks[1] == size && ranks.last == 2) {
      straight = size;
    }
  }
  final first = counts[groups.first]!;
  final second = groups.length > 1 ? counts[groups[1]]! : 0;
  if (flower && first == 3) return HandRank('豹子', [5, groups.first]);
  if (straight > 0 && flush) {
    return HandRank(flower ? '顺金' : '同花顺', [flower ? 4 : 8, straight]);
  }
  if (first == 4) return HandRank('四条', [7, ...groups]);
  if (first == 3 && second == 2) return HandRank('葫芦', [6, ...groups]);
  if (flush) return HandRank(flower ? '金花' : '同花', [flower ? 3 : 5, ...ranks]);
  if (straight > 0) return HandRank('顺子', [flower ? 2 : 4, straight]);
  if (first == 3) return HandRank('三条', [3, ...groups]);
  if (first == 2 && second == 2) return HandRank('两对', [2, ...groups]);
  if (first == 2) return HandRank(flower ? '对子' : '一对', [1, ...groups]);
  return HandRank(flower ? '散牌' : '高牌', [0, ...ranks]);
}

HandRank flowerRank(List<int> cards) => _pokerRank(cards, flower: true);

HandRank holdemRank(List<int> cards) {
  HandRank? best;
  for (var mask = 0; mask < (1 << cards.length); mask++) {
    final five = [
      for (var i = 0; i < cards.length; i++)
        if ((mask & (1 << i)) != 0) cards[i],
    ];
    if (five.length != 5) continue;
    final rank = _pokerRank(five, flower: false);
    if (best == null || rank.compareTo(best) > 0) best = rank;
  }
  return best!;
}

int blackjackTotal(List<int> cards) {
  final faces = cards.map(_face);
  final hard = faces.fold<int>(0, (s, f) => s + math.min(10, f));
  return hard <= 11 && faces.contains(1) ? hard + 10 : hard;
}

abstract class ComparisonRound implements InteractiveRound {
  factory ComparisonRound(
    GameMode mode, {
    required int seats,
    int dealer = 0,
    List<int>? stacks,
    List<int>? deck,
  }) {
    if (!mode.supports(seats) || dealer < 0 || dealer >= seats) {
      throw ArgumentError('座位不在本玩法人数范围内');
    }
    if (stacks != null &&
        (stacks.length != seats || stacks.any((n) => n < 1))) {
      throw ArgumentError('每个座位需有正整数初始记分筹码');
    }
    final shoe = deck == null
        ? (List.generate(
            52 * (mode == GameMode.blackjack ? 6 : 1),
            (i) => i % 52,
          )..shuffle())
        : List<int>.of(deck);
    return switch (mode) {
      GameMode.threeDukes ||
      GameMode.niuniu => _Bank(mode, seats, dealer, shoe),
      GameMode.blackjack => _Blackjack(mode, seats, dealer, shoe),
      GameMode.texas => _Texas(mode, seats, dealer, shoe, stacks),
      GameMode.goldenFlower => _Flower(mode, seats, dealer, shoe, stacks),
      _ => throw ArgumentError('此玩法不使用比牌回合'),
    };
  }

  ComparisonRound._(this.mode, this.seats, this.dealer, this._shoe)
    : turn = (dealer + 1) % seats,
      scores = List.filled(seats, 0),
      _cards = List.generate(seats, (_) => <int>[]);
  final GameMode mode;
  final int seats, dealer;
  final List<int> _shoe;
  int _drawIndex = 0;
  int draw() => _shoe[_drawIndex++];
  final List<List<int>> _cards;
  @override
  int turn;
  @override
  RoundPhase phase = RoundPhase.playing;
  @override
  final List<int> scores;
  @override
  int? winner;
  @override
  String? effect;
  String get stage;
  List<String> get actions;
  Map<String, dynamic> detail(int viewer) => {};
  Map<String, dynamic> seatDetail(int seat, int viewer) => {};
  void move(String action, Map<String, dynamic> args);
  bool get done => phase == RoundPhase.finished;
  Iterable<int> after(int seat) sync* {
    for (var i = 1; i <= seats; i++) {
      yield (seat + i) % seats;
    }
  }

  void deal(int n) {
    for (var i = 0; i < n; i++) {
      for (final s in after(dealer)) {
        _cards[s].add(draw());
      }
    }
  }

  void finish([int? first]) {
    phase = RoundPhase.finished;
    final maxScore = scores.reduce(math.max);
    final winners = after(dealer).where((s) => scores[s] == maxScore).toList();
    winner = first ?? (winners.length == 1 ? winners.single : null);
    effect = 'settlement';
  }

  bool visible(int seat, int viewer) => done || seat == viewer;
  List<int> exposed(int seat, int viewer) =>
      visible(seat, viewer) ? List.of(_cards[seat]) : [];
  @override
  List<int> hand(int seat) => exposed(seat, seat);
  @override
  int handCount(int seat) => _cards[seat].length;

  @override
  void act(int seat, String action, Map<String, dynamic> arguments) {
    if (done || turn != seat || !actions.contains(action)) {
      throw const GameRuleException('当前无法执行这个操作。');
    }
    move(action, arguments);
  }

  int amount(Map<String, dynamic> args, int min, int max, {int step = 1}) {
    final n = args['amount'];
    if (n is! int || n < min || n > max || (n - min) % step != 0) {
      throw GameRuleException('请输入 $min 到 $max 之间的有效积分。');
    }
    return n;
  }

  @override
  Map<String, dynamic> viewFor(int seat) => {
    'stage': stage,
    'dealer': dealer,
    'actions': !done && seat == turn ? actions : <String>[],
    'players': [
      for (var s = 0; s < seats; s++)
        {
          'cards': exposed(s, seat),
          'count': handCount(s),
          ...seatDetail(s, seat),
        },
    ],
    ...detail(seat),
  };
}

class _Bank extends ComparisonRound {
  _Bank(super.mode, super.seats, super.dealer, super.shoe) : super._() {
    deal(mode == GameMode.niuniu ? 5 : 3);
  }
  final _ready = <int>{};
  HandRank rank(int s) =>
      mode == GameMode.niuniu ? bullRank(_cards[s]) : dukesRank(_cards[s]);
  @override
  List<String> get actions => ['reveal'];
  @override
  String get stage => done ? '亮牌结算' : '确认手牌后同时亮牌';
  @override
  Map<String, dynamic> seatDetail(int s, int viewer) => {
    'status': _ready.contains(s) ? '已确认' : '待确认',
    if (visible(s, viewer)) 'rank': rank(s).label,
  };
  @override
  void move(String action, Map<String, dynamic> args) {
    _ready.add(turn);
    if (_ready.length < seats) {
      turn = after(turn).first;
      return;
    }
    final bank = rank(dealer);
    for (final s in after(dealer).where((s) => s != dealer)) {
      final player = rank(s);
      final cmp = player.compareTo(bank);
      final net = cmp > 0
          ? player.multiplier
          : cmp < 0
          ? -bank.multiplier
          : 0;
      scores[s] = net;
      scores[dealer] -= net;
    }
    finish();
  }
}

class _BjHand {
  _BjHand(this.cards, this.bet, {this.split = false, this.closed = false});
  final List<int> cards;
  final int bet;
  bool split, closed;
  int? net;
  bool get natural =>
      !split && cards.length == 2 && blackjackTotal(cards) == 21;
}

class _Blackjack extends ComparisonRound {
  _Blackjack(super.mode, super.seats, super.dealer, super.shoe)
    : _bets = List.filled(seats, 0),
      _hands = List.generate(seats, (_) => []),
      super._();
  final List<int> _bets;
  final List<List<_BjHand>> _hands;
  bool _betting = true;
  int _active = 0;
  @override
  String get stage => done
      ? '庄闲结算'
      : _betting
      ? '选择起手积分'
      : '闲家行动';
  @override
  List<String> get actions {
    if (_betting) return ['wager'];
    final h = _hands[turn][_active];
    return [
      'hit',
      'stand',
      if (h.cards.length == 2) 'double',
      if (h.cards.length == 2 &&
          _face(h.cards.first) == _face(h.cards.last) &&
          _hands[turn].length < 4)
        'split',
    ];
  }

  @override
  int handCount(int seat) {
    if (_hands[seat].isEmpty) return super.handCount(seat);
    return _hands[seat][seat == turn && !done ? _active : 0].cards.length;
  }

  @override
  List<int> exposed(int seat, int viewer) {
    if (seat == dealer && !done) return _cards[dealer].take(1).toList();
    if (seat != dealer && visible(seat, viewer) && _hands[seat].isNotEmpty) {
      return List.of(_hands[seat][turn == seat && !done ? _active : 0].cards);
    }
    return super.exposed(seat, viewer);
  }

  @override
  Map<String, dynamic> detail(int viewer) => {
    'min': 2,
    'max': 100,
    'step': 2,
    'activeHand': _active,
  };
  @override
  Map<String, dynamic> seatDetail(int s, int viewer) => {
    'contribution': _bets[s],
    if (visible(s, viewer) && s != dealer)
      'hands': [
        for (final h in _hands[s])
          {
            'cards': List.of(h.cards),
            'bet': h.bet,
            'total': blackjackTotal(h.cards),
            'natural': h.natural,
            'net': ?h.net,
          },
      ],
    if (s == dealer && done) 'rank': '${blackjackTotal(_cards[s])} 点',
  };

  @override
  void move(String action, Map<String, dynamic> args) {
    if (_betting) {
      _bets[turn] = amount(args, 2, 100, step: 2);
      final next = after(turn).first;
      if (next != dealer) {
        turn = next;
        return;
      }
      _betting = false;
      deal(2);
      for (final s in after(dealer).where((s) => s != dealer)) {
        final hand = _BjHand(_cards[s], _bets[s]);
        hand.closed = hand.natural;
        _hands[s].add(hand);
      }
      if (blackjackTotal(_cards[dealer]) == 21) {
        _settle();
      } else {
        _advance();
      }
      return;
    }
    final hands = _hands[turn];
    final hand = hands[_active];
    switch (action) {
      case 'stand':
        hand.closed = true;
      case 'hit':
        hand.cards.add(draw());
        hand.closed = blackjackTotal(hand.cards) >= 21;
      case 'double':
        _bets[turn] += hand.bet;
        hand.cards.add(draw());
        hands[_active] = _BjHand(
          hand.cards,
          hand.bet * 2,
          split: hand.split,
          closed: true,
        );
      case 'split':
        final second = hand.cards.removeLast();
        final aces = _face(second) == 1;
        hand.split = true;
        hand.cards.add(draw());
        final other = _BjHand([second, draw()], hand.bet, split: true);
        hand.closed = aces || blackjackTotal(hand.cards) == 21;
        other.closed = aces || blackjackTotal(other.cards) == 21;
        hands.insert(_active + 1, other);
        _bets[turn] += hand.bet;
    }
    _advance();
  }

  void _advance() {
    for (final s in after(dealer).where((s) => s != dealer)) {
      final index = _hands[s].indexWhere((h) => !h.closed);
      if (index >= 0) {
        turn = s;
        _active = index;
        return;
      }
    }
    _settle();
  }

  void _settle() {
    final bank = _cards[dealer];
    final natural = bank.length == 2 && blackjackTotal(bank) == 21;
    final needsDraw = _hands
        .expand((hands) => hands)
        .any((h) => !h.natural && blackjackTotal(h.cards) <= 21);
    while (!natural && needsDraw && blackjackTotal(bank) < 17) {
      bank.add(draw());
    }
    final dealerPoints = blackjackTotal(bank);
    for (final s in after(dealer).where((s) => s != dealer)) {
      for (final hand in _hands[s]) {
        final points = blackjackTotal(hand.cards);
        final net = hand.natural
            ? (natural ? 0 : hand.bet * 3 ~/ 2)
            : natural || points > 21
            ? -hand.bet
            : dealerPoints > 21
            ? hand.bet
            : points.compareTo(dealerPoints) * hand.bet;
        hand.net = net;
        scores[s] += net;
        scores[dealer] -= net;
      }
    }
    finish();
  }
}

abstract class _PotRound extends ComparisonRound {
  _PotRound(
    super.mode,
    super.seats,
    super.dealer,
    super.shoe,
    List<int>? stacks,
  ) : stack = List.of(stacks ?? List.filled(seats, 100)),
      total = List.filled(seats, 0),
      super._();
  final List<int> stack, total;
  final folded = <int>{};
  final shown = <int>{};
  final pots = <Map<String, dynamic>>[];
  Iterable<int> get live => after(dealer).where((s) => !folded.contains(s));
  int get pot => total.fold(0, (sum, n) => sum + n);
  void pay(int s, int n) {
    stack[s] -= n;
    total[s] += n;
    scores[s] -= n;
  }

  void award(int n, List<int> winners) {
    final ordered = after(dealer).where(winners.contains).toList();
    final share = n ~/ ordered.length;
    for (var i = 0; i < ordered.length; i++) {
      final s = ordered[i];
      final chips = share + (i < n % ordered.length ? 1 : 0);
      scores[s] += chips;
      stack[s] += chips;
    }
    pots.add({'amount': n, 'seats': ordered});
  }

  List<int> strongest(Iterable<int> eligible, Map<int, HandRank> ranks) {
    final best = eligible
        .map((s) => ranks[s]!)
        .reduce((a, b) => a.compareTo(b) >= 0 ? a : b);
    return eligible.where((s) => ranks[s]!.compareTo(best) == 0).toList();
  }

  @override
  bool visible(int s, int viewer) => s == viewer || shown.contains(s);
  @override
  Map<String, dynamic> detail(int viewer) => {'pot': pot, 'pots': pots};
  @override
  Map<String, dynamic> seatDetail(int s, int viewer) => {
    'stack': stack[s],
    'contribution': total[s],
    if (folded.contains(s)) 'status': '已弃牌',
  };
}

class _Flower extends _PotRound {
  _Flower(super.mode, super.seats, super.dealer, super.shoe, super.stacks) {
    deal(3);
    for (final s in live) {
      pay(s, 1);
    }
    _pending.addAll(live);
    _checkLimit();
  }
  final _looked = <int>{}, _pending = <int>{};
  static const maxBase = 10, maxRounds = 10;
  int _base = 1, _round = 1;
  int rate(int s) => _looked.contains(s) ? 2 : 1;
  @override
  bool visible(int s, int viewer) =>
      shown.contains(s) || (s == viewer && _looked.contains(s));
  @override
  String get stage => done ? '本局结算' : '第 $_round 轮 · 基础注 $_base';
  int get maxRaise => math.min(maxBase, stack[turn] ~/ rate(turn));
  @override
  List<String> get actions => [
    if (!_looked.contains(turn)) 'look',
    'call',
    if (maxRaise > _base) 'raise',
    if (live.length == 2 && stack[turn] >= 2 * _base * rate(turn)) 'open',
    'fold',
  ];
  @override
  Map<String, dynamic> detail(int viewer) => {
    ...super.detail(viewer),
    'min': _base + 1,
    'max': maxRaise,
    'call': _base * rate(turn),
    'openCost': 2 * _base * rate(turn),
    'limit': '基础注上限 $maxBase · 最多 $maxRounds 轮',
  };
  @override
  Map<String, dynamic> seatDetail(int s, int viewer) => {
    'status': _looked.contains(s) ? '已看牌' : '闷牌',
    ...super.seatDetail(s, viewer),
    if (visible(s, viewer)) 'rank': flowerRank(_cards[s]).label,
  };
  void _showdown({int? opener}) {
    shown.addAll(live);
    final ranks = {for (final s in live) s: flowerRank(_cards[s])};
    var best = strongest(live, ranks);
    if (opener != null && best.length > 1) {
      best = best.where((s) => s != opener).toList();
    }
    award(pot, best);
    finish(
      best.length == 1 ? best.single : after(dealer).firstWhere(best.contains),
    );
  }

  bool _checkLimit() {
    if (_base >= maxBase ||
        _round > maxRounds ||
        live.any((s) => stack[s] < _base * rate(s))) {
      _showdown();
      return true;
    }
    return false;
  }

  @override
  void move(String action, Map<String, dynamic> args) {
    if (action == 'look') {
      _looked.add(turn);
      _checkLimit();
      return;
    }
    if (action == 'open') {
      pay(turn, 2 * _base * rate(turn));
      _showdown(opener: turn);
      return;
    }
    if (action == 'fold') {
      folded.add(turn);
    } else {
      if (action == 'raise') _base = amount(args, _base + 1, maxRaise);
      pay(turn, _base * rate(turn));
    }
    if (live.length == 1) {
      award(pot, [live.single]);
      finish(live.single);
      return;
    }
    _pending.remove(turn);
    if (_pending.isEmpty) {
      _round++;
      _pending.addAll(live);
    }
    if (!_checkLimit()) turn = after(turn).firstWhere(_pending.contains);
  }
}

class _Texas extends _PotRound {
  _Texas(super.mode, super.seats, super.dealer, super.shoe, super.stacks)
    : _streetBet = List.filled(seats, 0),
      _lastFaced = List.filled(seats, null),
      super() {
    deal(2);
    final sb = seats == 2 ? dealer : after(dealer).first;
    final bb = after(sb).first;
    _put(sb, math.min(1, stack[sb]));
    _put(bb, math.min(2, stack[bb]));
    _advance(bb);
  }
  final List<int> _streetBet;
  final List<int?> _lastFaced;
  final _board = <int>[];
  int _highBet = 2, _increment = 2, _street = 0;
  static const stages = ['翻牌前', '翻牌', '转牌', '河牌'];
  @override
  String get stage => done ? '底池结算' : stages[_street];
  int get _toCall => _highBet - _streetBet[turn];
  int get _maxTarget => stack[turn] + _streetBet[turn];
  int get _minTarget => _highBet + _increment;
  bool get _mayRaise {
    final last = _lastFaced[turn];
    return live.any((s) => s != turn && stack[s] > 0) &&
        (last == null || _highBet - last >= _increment);
  }

  @override
  List<String> get actions => [
    if (_toCall == 0) 'check' else 'call',
    if (_mayRaise && _maxTarget >= _minTarget) 'raise',
    if (_maxTarget <= _highBet || _mayRaise) 'allIn',
    'fold',
  ];
  @override
  Map<String, dynamic> detail(int viewer) => {
    ...super.detail(viewer),
    'board': List.of(_board),
    'target': _highBet,
    'min': _minTarget,
    'max': _maxTarget,
    'call': math.min(_toCall, stack[turn]),
  };
  @override
  Map<String, dynamic> seatDetail(int s, int viewer) => {
    if (stack[s] == 0) 'status': '全下',
    ...super.seatDetail(s, viewer),
    'streetBet': _streetBet[s],
    if (visible(s, viewer) && _board.length >= 3)
      'rank': holdemRank([..._cards[s], ..._board]).label,
  };
  void _put(int s, int n) {
    pay(s, n);
    _streetBet[s] += n;
  }

  @override
  void move(String action, Map<String, dynamic> args) {
    if (action == 'fold') {
      folded.add(turn);
    } else {
      final target = switch (action) {
        'allIn' => _maxTarget,
        'raise' => amount(args, _minTarget, _maxTarget),
        'call' => math.min(_highBet, _maxTarget),
        _ => _streetBet[turn],
      };
      _put(turn, target - _streetBet[turn]);
      if (target > _highBet) {
        final raise = target - _highBet;
        if (raise >= _increment) _increment = raise;
        _highBet = target;
      }
      _lastFaced[turn] = _highBet;
    }
    _advance(turn);
  }

  void _advance(int from) {
    if (live.length == 1) {
      award(pot, [live.single]);
      finish(live.single);
      return;
    }
    final able = live.where((s) => stack[s] > 0).toSet();
    final next = after(from)
        .where(
          (s) =>
              able.contains(s) &&
              (_streetBet[s] < _highBet ||
                  (able.length > 1 && _lastFaced[s] == null)),
        )
        .firstOrNull;
    if (next != null) {
      turn = next;
      return;
    }
    if (_street < 3) {
      _street++;
      draw(); // Burn before every community street.
      _board.addAll(List.generate(_street == 1 ? 3 : 1, (_) => draw()));
      _streetBet.fillRange(0, seats, 0);
      _lastFaced.fillRange(0, seats, null);
      _highBet = 0;
      _increment = 2;
      _advance(dealer);
      return;
    }
    shown.addAll(live);
    final ranks = {
      for (final s in live) s: holdemRank([..._cards[s], ..._board]),
    };
    final levels = total.toSet().where((v) => v > 0).toList()..sort();
    var previous = 0;
    for (final level in levels) {
      final contributors = after(
        dealer,
      ).where((s) => total[s] >= level).toList();
      final eligible = contributors.where((s) => !folded.contains(s));
      award(
        (level - previous) * contributors.length,
        contributors.length == 1 ? contributors : strongest(eligible, ranks),
      );
      previous = level;
    }
    finish();
  }
}
