import '../game/cards.dart';
import '../game/mahjong_view.dart';
import '../game/mode.dart';

enum TablePhase { lobby, bidding, playing, finished }

class SeatView {
  const SeatView({
    required this.nickname,
    required this.connected,
    required this.ready,
    required this.score,
  });

  final String nickname;
  final bool connected;
  final bool ready;
  final int score;

  Map<String, dynamic> toJson() => {
    'nickname': nickname,
    'connected': connected,
    'ready': ready,
    'score': score,
  };

  factory SeatView.fromJson(Map<String, dynamic> json) => SeatView(
    nickname: json['nickname'] as String,
    connected: json['connected'] as bool,
    ready: json['ready'] as bool,
    score: json['score'] as int,
  );
}

class RoomView {
  RoomView({
    required this.roomId,
    required this.localSeat,
    required List<SeatView?> seats,
    required this.phase,
    required this.turnVersion,
    required this.hostPaused,
    this.mode = GameMode.landlord,
    this.roundNumber = 0,
    this.dealNumber = 0,
    this.turn,
    this.landlord,
    this.highBid = 0,
    this.multiplier = 1,
    this.lastPlayer,
    this.lastCombination,
    this.winner,
    this.spring = false,
    this.mahjong,
    this.opening = false,
    this.winningTeam,
    this.doubleShutout = false,
    List<int> hand = const [],
    List<int> bottom = const [],
    List<int> lastCards = const [],
    List<int> trickPasses = const [],
    List<int> finishOrder = const [],
    List<int?>? bids,
    List<int>? counts,
    List<int>? roundScores,
  }) : seats = List.unmodifiable(seats),
       hand = List.unmodifiable(hand),
       bottom = List.unmodifiable(bottom),
       lastCards = List.unmodifiable(lastCards),
       trickPasses = List.unmodifiable(trickPasses),
       finishOrder = List.unmodifiable(finishOrder),
       bids = List.unmodifiable(bids ?? List<int?>.filled(seats.length, null)),
       counts = List.unmodifiable(counts ?? List<int>.filled(seats.length, 0)),
       roundScores = List.unmodifiable(
         roundScores ?? List<int>.filled(seats.length, 0),
       );

  final String roomId;
  final int localSeat;
  final List<SeatView?> seats;
  final TablePhase phase;
  final int turnVersion;
  final bool hostPaused;
  final GameMode mode;
  final int roundNumber;
  final int dealNumber;
  final int? turn;
  final int? landlord;
  final int highBid;
  final int multiplier;
  final int? lastPlayer;
  final Combination? lastCombination;
  final int? winner;
  final bool spring;
  final MahjongView? mahjong;
  final bool opening;
  final int? winningTeam;
  final bool doubleShutout;
  final List<int> finishOrder;
  final List<int> hand;
  final List<int> bottom;
  final List<int> lastCards;
  final List<int> trickPasses;
  final List<int?> bids;
  final List<int> counts;
  final List<int> roundScores;

  bool get isHost => localSeat == 0;
  bool get active => phase == TablePhase.bidding || phase == TablePhase.playing;
  bool retired(int seat) =>
      finishOrder.contains(seat) ||
      (mahjong?.wins.any((win) => win.seat == seat) ?? false);
  bool get missingRequiredPlayer => seats.asMap().entries.any(
    (entry) =>
        entry.value?.connected != true &&
        (entry.key == 0 || !retired(entry.key)),
  );
  bool get paused => active && (hostPaused || missingRequiredPlayer);
  bool get myTurn => active && turn == localSeat && !paused;
  bool get canStart =>
      isHost &&
      phase == TablePhase.lobby &&
      !hostPaused &&
      seats.every((seat) => seat?.connected == true && seat?.ready == true);

  Map<String, dynamic> toJson() => {
    'roomId': roomId,
    'localSeat': localSeat,
    'seats': [for (final seat in seats) seat?.toJson()],
    'phase': phase.name,
    'turnVersion': turnVersion,
    'hostPaused': hostPaused,
    'mode': mode.name,
    'roundNumber': roundNumber,
    'dealNumber': dealNumber,
    'turn': turn,
    'landlord': landlord,
    'highBid': highBid,
    'multiplier': multiplier,
    'lastPlayer': lastPlayer,
    'lastKind': lastCombination?.kind.name,
    'lastRank': lastCombination?.rank,
    'lastBodyLength': lastCombination?.bodyLength,
    'winner': winner,
    'spring': spring,
    if (mahjong != null) 'mahjong': mahjong!.toJson(),
    if (mode.isFast) ...{
      'opening': opening,
      'finishOrder': finishOrder,
      'winningTeam': winningTeam,
      'doubleShutout': doubleShutout,
    },
    'hand': hand,
    'bottom': bottom,
    'lastCards': lastCards,
    'trickPasses': trickPasses,
    'bids': bids,
    'counts': counts,
    'roundScores': roundScores,
  };

  factory RoomView.fromJson(Map<String, dynamic> json) {
    final lastCards = (json['lastCards'] as List).cast<int>();
    return RoomView(
      roomId: json['roomId'] as String,
      localSeat: json['localSeat'] as int,
      seats: [
        for (final seat in json['seats'] as List)
          seat == null ? null : SeatView.fromJson(seat as Map<String, dynamic>),
      ],
      phase: TablePhase.values.byName(json['phase'] as String),
      turnVersion: json['turnVersion'] as int,
      hostPaused: json['hostPaused'] as bool,
      mode: GameMode.parse(json['mode']) ?? (throw const FormatException()),
      roundNumber: json['roundNumber'] as int,
      dealNumber: json['dealNumber'] as int,
      turn: json['turn'] as int?,
      landlord: json['landlord'] as int?,
      highBid: json['highBid'] as int,
      multiplier: json['multiplier'] as int,
      lastPlayer: json['lastPlayer'] as int?,
      lastCombination: switch (json['lastKind']) {
        final String kind => Combination(
          ComboKind.values.byName(kind),
          json['lastRank'] as int,
          lastCards.length,
          bodyLength: json['lastBodyLength'] as int,
        ),
        _ => null,
      },
      winner: json['winner'] as int?,
      spring: json['spring'] as bool,
      mahjong: switch (json['mahjong']) {
        final Map<String, dynamic> data => MahjongView.fromJson(data),
        _ => null,
      },
      opening: json['opening'] as bool? ?? false,
      finishOrder: (json['finishOrder'] as List?)?.cast<int>() ?? const [],
      winningTeam: json['winningTeam'] as int?,
      doubleShutout: json['doubleShutout'] as bool? ?? false,
      hand: (json['hand'] as List).cast<int>(),
      bottom: (json['bottom'] as List).cast<int>(),
      lastCards: lastCards,
      trickPasses: (json['trickPasses'] as List).cast<int>(),
      bids: (json['bids'] as List).cast<int?>(),
      counts: (json['counts'] as List).cast<int>(),
      roundScores: (json['roundScores'] as List).cast<int>(),
    );
  }
}
