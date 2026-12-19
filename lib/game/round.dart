import 'dart:math';

import 'cards.dart';
import 'game_round.dart';

export 'game_round.dart' show GameRuleException, RoundPhase;

class LandlordRound implements CardRound {
  LandlordRound({int? firstBidder, List<int> Function()? deckForDeal})
    : _deckForDeal = deckForDeal ?? _shuffledDeck,
      _firstBidderOverride = firstBidder {
    _deal(firstBidder);
  }

  final List<int> Function() _deckForDeal;
  final int? _firstBidderOverride;
  late List<List<int>> _hands;
  late List<int> _bottom;
  late List<int?> _bids;
  final _plays = [0, 0, 0];
  List<int> _scores = const [0, 0, 0];
  late RoundPhase _phase;
  late int _turn;
  late int _firstBidder;
  int _dealNumber = 0;
  int? _landlord;
  int _highBid = 0;
  int? _highBidder;
  int _bidTurns = 0;
  int _bidPasses = 0;
  int _passCount = 0;
  int _multiplier = 1;
  int? _winner;
  bool _spring = false;
  int? _lastPlayer;
  Combination? _lastCombination;
  List<int> _lastCards = const [];
  final _trickPasses = <int>[];

  @override
  RoundPhase get phase => _phase;
  @override
  int get turn => _turn;
  int get dealNumber => _dealNumber;
  int? get landlord => _landlord;
  int get highBid => _highBid;
  int get multiplier => _multiplier;
  @override
  int? get winner => _winner;
  bool get spring => _spring;
  @override
  int? get lastPlayer => _lastPlayer;
  @override
  Combination? get lastCombination => _lastCombination;
  @override
  List<int> get lastCards => List.unmodifiable(_lastCards);
  List<int> get bottom => List.unmodifiable(_bottom);
  List<int?> get bids => List.unmodifiable(_bids);
  @override
  List<int> get scores => List.unmodifiable(_scores);
  @override
  List<int> get trickPasses => List.unmodifiable(_trickPasses);
  @override
  List<int> hand(int seat) => List.unmodifiable(_hands[seat]);
  @override
  int handCount(int seat) => _hands[seat].length;

  static List<int> _shuffledDeck() =>
      List.generate(54, (id) => id)..shuffle(Random.secure());

  void _deal(int? firstBidder) {
    final deck = _deckForDeal();
    if (deck.length != 54 ||
        deck.toSet().length != 54 ||
        deck.any((card) => card < 0 || card > bigJoker)) {
      throw ArgumentError('A deal needs all 54 distinct cards.');
    }
    _phase = RoundPhase.bidding;
    _dealNumber++;
    _firstBidder = firstBidder ?? Random.secure().nextInt(51) ~/ 17;
    _turn = _firstBidder;
    _bids = List.filled(3, null);
    _bidTurns = 0;
    _bidPasses = 0;
    _highBid = 0;
    _highBidder = null;
    _hands = [
      for (var seat = 0; seat < 3; seat++)
        deck.sublist(seat * 17, (seat + 1) * 17)..sort(),
    ];
    _bottom = deck.sublist(51);
  }

  void bid(int seat, int value) {
    if (_phase != RoundPhase.bidding || seat != _turn) {
      throw const GameRuleException('还没轮到你叫分。');
    }
    if (value < 0 || value > 3 || (value != 0 && value <= _highBid)) {
      throw const GameRuleException('叫分需要高于当前最高分。');
    }
    _bids[seat] = value;
    _bidTurns++;
    if (value != 0) {
      _highBid = value;
      _highBidder = seat;
      _bidPasses = 0;
    } else {
      _bidPasses++;
    }
    if (value == 3 || (_bidPasses == 2 && _highBid != 0)) {
      final landlord = _highBidder!;
      _landlord = landlord;
      _hands[landlord].addAll(_bottom);
      _hands[landlord].sort();
      _phase = RoundPhase.playing;
      _turn = landlord;
    } else if (_bidTurns == 3 && _highBid == 0) {
      _deal(_firstBidderOverride == null ? null : (_firstBidder + 1) % 3);
    } else {
      _turn = (_turn + 1) % 3;
    }
  }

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
    final combo = Combination.identify(cards, against: _lastCombination);
    if (combo == null) {
      throw GameRuleException(
        _lastCombination == null ? '请选择合法牌型。' : '所选牌无法压过上家的牌。',
      );
    }
    _hands[seat].removeWhere(cards.contains);
    _plays[seat]++;
    _lastCards = [...cards]..sort();
    _lastPlayer = seat;
    _lastCombination = combo;
    _passCount = 0;
    _trickPasses.clear();
    if (combo.kind == ComboKind.bomb || combo.kind == ComboKind.rocket) {
      _multiplier *= 2;
    }
    if (_hands[seat].isEmpty) {
      _finish(seat);
    } else {
      _turn = (_turn + 1) % 3;
    }
  }

  void _pass(int seat) {
    if (_lastPlayer == null) throw const GameRuleException('你需要领出一手牌。');
    _passCount++;
    if (_passCount == 2) {
      _turn = _lastPlayer!;
      _lastPlayer = null;
      _lastCombination = null;
      _lastCards = const [];
      _passCount = 0;
      _trickPasses.clear();
    } else {
      _trickPasses.add(seat);
      _turn = (_turn + 1) % 3;
    }
  }

  void _finish(int seat) {
    final landlord = _landlord!;
    final landlordWon = seat == landlord;
    _winner = seat;
    _phase = RoundPhase.finished;
    _spring = landlordWon
        ? [
            for (var i = 0; i < 3; i++)
              if (i != landlord) _plays[i],
          ].every((count) => count == 0)
        : _plays[landlord] == 1;
    if (_spring) _multiplier *= 2;
    final points = _highBid * _multiplier * (landlordWon ? 1 : -1);
    _scores = [
      for (var i = 0; i < 3; i++) i == landlord ? 2 * points : -points,
    ];
  }
}
