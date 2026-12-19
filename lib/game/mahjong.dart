import 'dart:collection';
import 'dart:math';

import 'game_round.dart';
import 'mahjong_view.dart';

/// Returns the base value of a legal Sichuan hand, or zero if it cannot win.
int mahjongHuPoints(
  List<int> tiles,
  List<int> meldKinds,
  TileSuit missing, {
  Iterable<int> gangKinds = const [],
  int bonusFan = 0,
}) {
  if (tiles.length != 14 - meldKinds.length * 3) return 0;
  final kinds = tiles.map(tileKind).toList();
  final all = [...kinds, ...meldKinds];
  if (all.any((kind) => kind < 0 || kind >= 27 || kind ~/ 9 == missing.index)) {
    return 0;
  }
  final counts = List.filled(27, 0);
  for (final kind in kinds) {
    counts[kind]++;
  }
  final shape = _shape(counts, meldKinds.length);
  if (!shape.legal) return 0;
  for (final kind in meldKinds) {
    counts[kind] += 3;
  }
  for (final kind in gangKinds) {
    counts[kind]++;
  }
  if (counts.any((n) => n > 4)) return 0;
  final pure = all.every((kind) => kind ~/ 9 == all.first ~/ 9);
  final fan =
      (shape.sevenPairs
          ? 2
          : shape.pungPair != null
          ? 1
          : 0) +
      (pure ? 2 : 0) +
      counts.where((n) => n == 4).length +
      bonusFan;
  return 1 << min(4, fan);
}

({bool legal, bool sevenPairs, int? pungPair}) _shape(
  List<int> counts,
  int meldCount,
) {
  final sevenPairs = meldCount == 0 && counts.every((n) => n.isEven);
  var ordinary = false;
  int? pungPair;
  for (var i = 0; i < counts.length; i++) {
    if (counts[i] < 2) continue;
    counts[i] -= 2;
    ordinary = ordinary || _allSets(counts);
    if (counts.every((n) => n % 3 == 0)) pungPair = i;
    counts[i] += 2;
  }
  return (
    legal: ordinary || sevenPairs,
    sevenPairs: sevenPairs,
    pungPair: pungPair,
  );
}

/// Guangdong win value per payer. A robbed tile can complete a pair for four concealed pungs.
int guangdongHuPoints(
  List<int> tiles,
  List<MahjongMeld> melds, {
  bool heavenly = false,
  int? robbedTile,
}) {
  if (tiles.length != 14 - melds.length * 3) return 0;
  final counts = List.filled(34, 0);
  for (final tile in tiles) {
    if (tile < 0 || tile >= 136) return 0;
    counts[tileKind(tile)]++;
  }
  final all = [...counts];
  for (final meld in melds) {
    final kind = meld.kind;
    if (kind == null || kind < 0 || kind >= all.length) return 0;
    all[kind] += meld.type == MeldType.peng ? 3 : 4;
  }
  if (all.any((n) => n > 4)) return 0;
  const orphans = [0, 8, 9, 17, 18, 26, 27, 28, 29, 30, 31, 32, 33];
  if (melds.isEmpty &&
      orphans.every((kind) => counts[kind] > 0) &&
      orphans.any((kind) => counts[kind] == 2)) {
    return 4;
  }
  final shape = _shape(counts, melds.length);
  if (!shape.legal) return 0;
  final suits = {
    for (var k = 0; k < 34; k++)
      if (all[k] > 0) k ~/ 9,
  };
  final concealedPungs =
      shape.pungPair != null &&
      melds.every((m) => m.type == MeldType.hiddenGang) &&
      (robbedTile == null || tileKind(robbedTile) == shape.pungPair);
  final fourGangs =
      melds.length == 4 && melds.every((m) => m.type != MeldType.peng);
  final winds = all.sublist(27, 31);
  final windPungs = winds.where((n) => n >= 3).length;
  final big =
      heavenly ||
      suits.length == 1 ||
      shape.sevenPairs ||
      concealedPungs ||
      fourGangs ||
      all.sublist(31).every((n) => n >= 3) ||
      windPungs == 4 ||
      (windPungs == 3 && winds.contains(2));
  return big ? 4 : 2;
}

bool _allSets(List<int> counts) {
  final i = counts.indexWhere((count) => count > 0);
  if (i < 0) return true;
  if (counts[i] >= 3) {
    counts[i] -= 3;
    final complete = _allSets(counts);
    counts[i] += 3;
    if (complete) return true;
  }
  if (i >= 27 || i % 9 > 6 || counts[i + 1] == 0 || counts[i + 2] == 0) {
    return false;
  }
  for (var j = i; j <= i + 2; j++) {
    counts[j]--;
  }
  final complete = _allSets(counts);
  for (var j = i; j <= i + 2; j++) {
    counts[j]++;
  }
  return complete;
}

class MahjongRound implements GameRound {
  MahjongRound({
    required this.seats,
    int? dealer,
    List<int>? deck,
    this.guangdong = false,
    this.firstSelfDraw = false,
    bool exchange = false,
  }) {
    if ((seats != 3 && seats != 4) ||
        (guangdong && seats != 4) ||
        (dealer != null && (dealer < 0 || dealer >= seats))) {
      throw ArgumentError('Invalid Mahjong seating.');
    }
    final random = Random.secure();
    _turn = dealer ?? random.nextInt(seats);
    _nextDealer = _turn;
    _stage = guangdong
        ? MahjongStage.discard
        : exchange
        ? MahjongStage.exchange
        : MahjongStage.selectSuit;
    final size = guangdong ? 136 : 108;
    final shuffled =
        deck ?? (List.generate(size, (tile) => tile)..shuffle(random));
    if (shuffled.length != size ||
        shuffled.toSet().length != size ||
        shuffled.any((tile) => tile < 0 || tile >= size)) {
      throw ArgumentError('A Mahjong deal needs $size different tiles.');
    }
    _hands = [
      for (var seat = 0; seat < seats; seat++)
        shuffled.sublist(seat * 13, (seat + 1) * 13)..sort(),
    ];
    _wall = Queue.of(shuffled.skip(seats * 13));
    _drawnTile = _wall.removeFirst();
    _hands[_turn].add(_drawnTile!);
    _hands[_turn].sort();
    _suits = List.filled(seats, null);
    _rivers = List.generate(seats, (_) => []);
    _melds = List.generate(seats, (_) => []);
    _scores = List.filled(seats, 0);
  }

  final int seats;
  final bool guangdong;
  final bool firstSelfDraw;
  final _exchanges = <int, List<int>>{};
  late int _nextDealer;
  int get nextDealer => _nextDealer;
  String? _effect;
  String? get effect => _effect;
  bool _opening = true;
  bool _afterGang = false;
  int? _openGangPayer;
  late final List<List<int>> _hands;
  late final Queue<int> _wall;
  late final List<TileSuit?> _suits;
  late final List<List<int>> _rivers;
  late final List<List<MahjongMeld>> _melds;
  late final List<int> _scores;
  final _wins = <MahjongWin>[];
  final _retired = <int>{};
  final _gangPayments = <(int, int, int)>[];
  RoundPhase _phase = RoundPhase.playing;
  late MahjongStage _stage;
  late int _turn;
  int _actionVersion = 0;
  int? _drawnTile;
  int? _lastDiscard;
  int? _lastDiscardSeat;
  _Claim? _claim;

  @override
  RoundPhase get phase => _phase;
  @override
  int get turn => _turn;
  @override
  List<int> hand(int seat) => List.unmodifiable(_hands[seat]);
  @override
  int handCount(int seat) => _hands[seat].length;
  @override
  List<int> get scores => List.unmodifiable(_scores);
  int get actionVersion => _actionVersion;
  List<int> get finishedSeats => [for (final win in _wins) win.seat];

  Iterable<int> get _live =>
      Iterable<int>.generate(seats).where((seat) => !_retired.contains(seat));

  MahjongView viewFor(int seat) => MahjongView(
    stage: _stage,
    guangdong: guangdong,
    exchangedSeats: List.unmodifiable(_exchanges.keys),
    wallCount: _wall.length,
    suits: [
      for (var i = 0; i < seats; i++)
        if (_stage != MahjongStage.selectSuit || seat == i) _suits[i] else null,
    ],
    rivers: [for (final river in _rivers) List.unmodifiable(river)],
    melds: [
      for (var i = 0; i < seats; i++)
        [
          for (final meld in _melds[i])
            if (seat != i &&
                meld.type == MeldType.hiddenGang &&
                _phase != RoundPhase.finished)
              MahjongMeld(meld.type, null)
            else
              meld,
        ],
    ],
    wins: List.unmodifiable(_wins),
    actions: _actionsFor(seat),
    gangTiles: _gangTiles(seat),
    lastDiscard: _lastDiscard,
    lastDiscardSeat: _lastDiscardSeat,
    claimTile: _claim?.tile,
    claimSeat: _claim?.from,
    robbingGang: _claim?.addedGang ?? false,
    drawnTile: seat == _turn && _stage == MahjongStage.discard
        ? _drawnTile
        : null,
  );

  Set<MahjongAction> _actionsFor(int seat) {
    if (_phase == RoundPhase.finished || _retired.contains(seat)) return {};
    switch (_stage) {
      case MahjongStage.exchange:
        return _exchanges.containsKey(seat) ? {} : {MahjongAction.exchange};
      case MahjongStage.selectSuit:
        return _suits[seat] == null ? {MahjongAction.selectSuit} : {};
      case MahjongStage.claim:
        final claim = _claim!;
        if (claim.replies.containsKey(seat)) return {};
        final choices = claim.options[seat];
        return choices == null ? {} : {...choices, MahjongAction.pass};
      case MahjongStage.discard:
        if (seat != _turn) return {};
        return {
          MahjongAction.discard,
          if (_drawnTile != null && _huPoints(seat) > 0) MahjongAction.hu,
          if (_gangTiles(seat).isNotEmpty) MahjongAction.gang,
        };
    }
  }

  List<int> _gangTiles(int seat) {
    if (_phase != RoundPhase.playing ||
        _stage != MahjongStage.discard ||
        _turn != seat ||
        _drawnTile == null ||
        _wall.isEmpty) {
      return [];
    }
    final kinds = _hands[seat].map(tileKind).toSet();
    return [
      for (final kind in kinds)
        if (!_isMissing(seat, kind * 4) &&
            (_matches(seat, kind).length == 4 ||
                _melds[seat].any(
                  (meld) =>
                      meld.type == MeldType.peng &&
                      meld.kind == kind &&
                      tileKind(_drawnTile!) == kind,
                )))
          kind,
    ];
  }

  bool _isMissing(int seat, int tile) =>
      !guangdong && _suits[seat] == tileSuit(tile);
  bool _hasMissingSuit(int seat) =>
      _hands[seat].any((tile) => _isMissing(seat, tile));

  List<int> _matches(int seat, int kind) =>
      _hands[seat].where((tile) => tileKind(tile) == kind).toList();

  int _huPoints(int seat, [int? tile, int bonus = 0]) {
    final hand = [..._hands[seat], ?tile];
    final melds = _melds[seat];
    if (guangdong) {
      return guangdongHuPoints(
        hand,
        melds,
        heavenly: _opening && tile == null,
        robbedTile: tile,
      );
    }
    return mahjongHuPoints(
      hand,
      melds.map((m) => m.kind!).toList(),
      _suits[seat]!,
      gangKinds: melds
          .where((m) => m.type != MeldType.peng)
          .map((m) => m.kind!),
      bonusFan: bonus,
    );
  }

  void act(int seat, MahjongAction action, int? value, {List<int>? tiles}) {
    if (seat < 0 || seat >= seats) throw const GameRuleException('座位无效。');
    if (!_actionsFor(seat).contains(action)) {
      throw const GameRuleException('当前不能进行这个操作。');
    }
    if (_stage == MahjongStage.claim) {
      _claim!.replies[seat] = action;
      if (_claim!.replies.length == _claim!.options.length) _resolveClaim();
      return;
    }
    switch (action) {
      case MahjongAction.exchange:
        if (tiles == null ||
            tiles.length != 3 ||
            tiles.toSet().length != 3 ||
            !tiles.every(_hands[seat].contains) ||
            tiles.map(tileSuit).toSet().length != 1) {
          throw const GameRuleException('请选择手中同一花色的三张牌。');
        }
        _exchanges[seat] = List.of(tiles);
        if (_exchanges.length == seats) {
          final offset = 1 + Random.secure().nextInt(seats - 1);
          for (var i = 0; i < seats; i++) {
            final incoming = _exchanges[(i - offset) % seats]!;
            _hands[i].removeWhere(_exchanges[i]!.contains);
            _hands[i].addAll(incoming);
            _hands[i].sort();
            if (i == _turn && _exchanges[i]!.contains(_drawnTile)) {
              _drawnTile = incoming.last;
            }
          }
          _stage = MahjongStage.selectSuit;
          _actionVersion++;
        }
      case MahjongAction.selectSuit:
        if (value == null || value < 0 || value >= TileSuit.values.length) {
          throw const GameRuleException('请选择要定缺的花色。');
        }
        _suits[seat] = TileSuit.values[value];
        if (_suits.every((suit) => suit != null)) {
          _beginDiscard(_turn, _drawnTile);
        }
      case MahjongAction.discard:
        if (value == null || !_hands[seat].contains(value)) {
          throw const GameRuleException('这张牌不在手牌中。');
        }
        if (_hasMissingSuit(seat) && tileSuit(value) != _suits[seat]) {
          throw const GameRuleException('请先打完定缺的花色。');
        }
        _effect = 'discard';
        _opening = false;
        _hands[seat].remove(value);
        _rivers[seat].add(value);
        _lastDiscard = value;
        _lastDiscardSeat = seat;
        _offerClaim(seat, value);
      case MahjongAction.gang:
        if (value == null || !_gangTiles(seat).contains(value)) {
          throw const GameRuleException('请选择一组可以杠的牌。');
        }
        _opening = false;
        final match = _matches(seat, value);
        if (match.length == 4) {
          _effect = 'gang';
          _hands[seat].removeWhere(match.contains);
          _melds[seat].add(MahjongMeld(MeldType.hiddenGang, value));
          for (final payer in _live.where((other) => other != seat)) {
            _payGang(payer, seat, 2);
          }
          _draw(seat, replacement: true);
        } else {
          _offerClaim(seat, match.single, addedGang: true);
        }
      case MahjongAction.hu:
        _recordWin(seat, _drawnTile!, null, bonus: _afterGang ? 1 : 0);
        _advanceAfterWin(seat);
      case MahjongAction.peng || MahjongAction.pass:
        throw const GameRuleException('当前没有可响应的出牌。');
    }
  }

  void _offerClaim(int from, int tile, {bool addedGang = false}) {
    final kind = tileKind(tile);
    final options = <int, Set<MahjongAction>>{};
    for (final seat in _live.where((seat) => seat != from)) {
      if (_isMissing(seat, tile)) continue;
      final matches = _matches(seat, kind).length;
      final choices = {
        if (seats == 4 &&
            (!guangdong || addedGang) &&
            _huPoints(seat, tile) > 0)
          MahjongAction.hu,
        if (!addedGang && _wall.isNotEmpty && matches == 3) MahjongAction.gang,
        if (!addedGang && matches >= 2) MahjongAction.peng,
      };
      if (choices.isNotEmpty) options[seat] = choices;
    }
    _claim = _Claim(from, tile, options, addedGang);
    _drawnTile = null;
    if (options.isEmpty) {
      _resolveClaim();
    } else {
      _stage = MahjongStage.claim;
      _actionVersion++;
    }
  }

  void _resolveClaim() {
    final claim = _claim!;
    _claim = null;
    final responders = [
      for (var distance = 1; distance < seats; distance++)
        (claim.from + distance) % seats,
    ];
    final winners = responders
        .where((seat) => claim.replies[seat] == MahjongAction.hu)
        .toList();
    if (winners.isNotEmpty) {
      if (claim.addedGang) {
        _hands[claim.from].remove(claim.tile);
        _lastDiscard = claim.tile;
        _lastDiscardSeat = claim.from;
      }
      if (_wins.isEmpty) {
        _nextDealer = !guangdong && winners.length > 1
            ? claim.from
            : winners.first;
      }
      for (final seat in guangdong ? winners.take(1) : winners) {
        _recordWin(
          seat,
          claim.tile,
          claim.from,
          bonus: (claim.addedGang || _afterGang) ? 1 : 0,
        );
      }
      _advanceAfterWin(claim.from);
      return;
    }
    final kind = tileKind(claim.tile);
    if (claim.addedGang) {
      final melds = _melds[claim.from];
      final index = melds.indexWhere(
        (meld) => meld.type == MeldType.peng && meld.kind == kind,
      );
      _effect = 'gang';
      melds[index] = MahjongMeld(MeldType.addedGang, kind);
      _hands[claim.from].remove(claim.tile);
      for (final payer in _live.where((seat) => seat != claim.from)) {
        _payGang(payer, claim.from, 1);
      }
      _draw(claim.from, replacement: true);
      return;
    }
    final claimant = responders.where((seat) {
      final reply = claim.replies[seat];
      return reply == MahjongAction.peng || reply == MahjongAction.gang;
    }).firstOrNull;
    if (claimant == null) {
      _draw(_nextLive(claim.from));
      return;
    }
    final gang = claim.replies[claimant] == MahjongAction.gang;
    final spent = _matches(claimant, kind).take(gang ? 3 : 2).toSet();
    _hands[claimant].removeWhere(spent.contains);
    _rivers[claim.from].removeLast();
    _melds[claimant].add(
      MahjongMeld(gang ? MeldType.openGang : MeldType.peng, kind),
    );
    _effect = gang ? 'gang' : 'peng';
    if (gang) {
      _payGang(claim.from, claimant, guangdong ? 3 : 2);
      _draw(claimant, replacement: true, openGangPayer: claim.from);
    } else {
      _afterGang = false;
      _openGangPayer = null;
      _beginDiscard(claimant, null);
    }
  }

  void _pay(int from, int to, int points) {
    _scores[from] -= points;
    _scores[to] += points;
  }

  void _payGang(int from, int to, int points) {
    _pay(from, to, points);
    _gangPayments.add((from, to, points));
  }

  void _recordWin(int seat, int tile, int? from, {required int bonus}) {
    _effect = 'hu';
    if (from == null && _wins.isEmpty) _nextDealer = seat;
    final points = _huPoints(seat, from == null ? null : tile, bonus);
    final solePayer = guangdong ? (from ?? _openGangPayer) : from;
    if (solePayer != null) {
      _pay(solePayer, seat, guangdong ? points * 3 : points);
    } else {
      for (final payer in _live.where((other) => other != seat)) {
        _pay(payer, seat, guangdong ? points : points + 1);
      }
    }
    _wins.add(MahjongWin(seat, from, tile, points));
    _retired.add(seat);
  }

  void _advanceAfterWin(int seat) {
    if (guangdong || firstSelfDraw || _live.length <= 1) {
      _finish();
    } else {
      _draw(_nextLive(seat));
    }
  }

  int _nextLive(int after) => Iterable<int>.generate(
    seats,
    (i) => (after + i + 1) % seats,
  ).firstWhere((seat) => !_retired.contains(seat));

  void _beginDiscard(int seat, int? tile) {
    _turn = seat;
    _stage = MahjongStage.discard;
    _drawnTile = tile;
    _actionVersion++;
  }

  void _draw(int seat, {bool replacement = false, int? openGangPayer}) {
    _afterGang = replacement;
    _openGangPayer = openGangPayer;
    if (_wall.isEmpty) {
      if (!guangdong) _settleExhaustion();
      _finish();
      return;
    }
    final tile = replacement ? _wall.removeLast() : _wall.removeFirst();
    _hands[seat].add(tile);
    _hands[seat].sort();
    _beginDiscard(seat, tile);
  }

  void _settleExhaustion() {
    final flowers = _live.where(_hasMissingSuit).toSet();
    final others = _live.where((seat) => !flowers.contains(seat)).toList();
    final ready = {for (final seat in others) seat: _highestWait(seat)};
    for (final flower in flowers) {
      for (final other in List<int>.generate(seats, (i) => i)) {
        if (!flowers.contains(other)) _pay(flower, other, 16);
      }
    }
    final notReady = ready.keys.where((seat) => ready[seat] == 0).toSet();
    for (final seat in notReady) {
      for (final entry in ready.entries.where((entry) => entry.value > 0)) {
        _pay(seat, entry.key, entry.value);
      }
    }
    for (final (payer, receiver, points) in _gangPayments) {
      if (flowers.contains(receiver) || notReady.contains(receiver)) {
        _pay(receiver, payer, points);
      }
    }
  }

  int _highestWait(int seat) {
    final known = List.filled(27, 0);
    for (final tile in {
      ..._hands[seat],
      ..._rivers.expand((river) => river),
      ..._wins.map((win) => win.tile),
    }) {
      known[tileKind(tile)]++;
    }
    for (var i = 0; i < seats; i++) {
      for (final meld in _melds[i]) {
        if (i == seat || meld.type != MeldType.hiddenGang) {
          known[meld.kind!] += meld.type == MeldType.peng ? 3 : 4;
        }
      }
    }
    var best = 0;
    for (var kind = 0; kind < known.length; kind++) {
      if (known[kind] >= 4) continue;
      best = max(best, _huPoints(seat, kind * 4));
    }
    return best;
  }

  void _finish() {
    _phase = RoundPhase.finished;
    _drawnTile = null;
    _actionVersion++;
  }
}

class _Claim {
  _Claim(this.from, this.tile, this.options, this.addedGang);

  final int from;
  final int tile;
  final Map<int, Set<MahjongAction>> options;
  final bool addedGang;
  final replies = <int, MahjongAction>{};
}
