enum TileSuit {
  characters('万'),
  dots('筒'),
  bamboo('条');

  const TileSuit(this.label);
  final String label;

  static const _numbers = ['一', '二', '三', '四', '五', '六', '七', '八', '九'];
  static const _honors = ['东', '南', '西', '北', '中', '发', '白'];
  static String labelFor(int kind) => isHonorKind(kind)
      ? _honors[kind - 27]
      : '${_numbers[kind % 9]}${values[kind ~/ 9].label}';
}

int tileKind(int tile) => tile ~/ 4;
bool isHonorKind(int kind) => kind >= 27 && kind < 34;
TileSuit? tileSuit(int tile) =>
    isHonorKind(tileKind(tile)) ? null : TileSuit.values[tile ~/ 36];

enum MahjongStage { exchange, selectSuit, discard, claim }

enum MahjongAction { exchange, selectSuit, discard, peng, gang, hu, pass }

enum MeldType {
  peng('碰'),
  openGang('明杠'),
  hiddenGang('暗杠'),
  addedGang('补杠');

  const MeldType(this.label);
  final String label;
}

class MahjongMeld {
  const MahjongMeld(this.type, this.kind);
  final MeldType type;
  final int? kind;

  Map<String, Object?> toJson() => {'type': type.name, 'kind': kind};

  factory MahjongMeld.fromJson(Map<String, dynamic> json) => MahjongMeld(
    MeldType.values.byName(json['type'] as String),
    json['kind'] as int?,
  );
}

class MahjongWin {
  const MahjongWin(this.seat, this.from, this.tile, this.points);
  final int seat;
  final int? from;
  final int tile;
  final int points;

  Map<String, Object?> toJson() => {
    'seat': seat,
    'from': from,
    'tile': tile,
    'points': points,
  };

  factory MahjongWin.fromJson(Map<String, dynamic> json) => MahjongWin(
    json['seat'] as int,
    json['from'] as int?,
    json['tile'] as int,
    json['points'] as int,
  );
}

class MahjongView {
  const MahjongView({
    required this.stage,
    required this.wallCount,
    required this.suits,
    required this.rivers,
    required this.melds,
    required this.wins,
    required this.actions,
    required this.gangTiles,
    this.guangdong = false,
    this.exchangedSeats = const [],
    this.lastDiscard,
    this.lastDiscardSeat,
    this.drawnTile,
    this.claimTile,
    this.claimSeat,
    this.robbingGang = false,
  });

  final bool guangdong;
  final List<int> exchangedSeats;
  final MahjongStage stage;
  final int wallCount;
  final List<TileSuit?> suits;
  final List<List<int>> rivers;
  final List<List<MahjongMeld>> melds;
  final List<MahjongWin> wins;
  final Set<MahjongAction> actions;
  final List<int> gangTiles;
  final int? lastDiscard;
  final int? lastDiscardSeat;
  final int? drawnTile;
  final int? claimTile;
  final int? claimSeat;
  final bool robbingGang;

  Map<String, Object?> toJson() => {
    'guangdong': guangdong,
    'exchangedSeats': exchangedSeats,
    'stage': stage.name,
    'wallCount': wallCount,
    'suits': suits.map((suit) => suit?.name).toList(),
    'rivers': rivers,
    'melds': [
      for (final group in melds) group.map((meld) => meld.toJson()).toList(),
    ],
    'wins': wins.map((win) => win.toJson()).toList(),
    'actions': actions.map((action) => action.name).toList(),
    'gangTiles': gangTiles,
    'lastDiscard': lastDiscard,
    'lastDiscardSeat': lastDiscardSeat,
    'drawnTile': drawnTile,
    'claimTile': claimTile,
    'claimSeat': claimSeat,
    'robbingGang': robbingGang,
  };

  factory MahjongView.fromJson(Map<String, dynamic> json) => MahjongView(
    guangdong: json['guangdong'] as bool? ?? false,
    exchangedSeats: (json['exchangedSeats'] as List?)?.cast<int>() ?? const [],
    stage: MahjongStage.values.byName(json['stage'] as String),
    wallCount: json['wallCount'] as int,
    suits: [
      for (final suit in json['suits'] as List)
        suit == null ? null : TileSuit.values.byName(suit as String),
    ],
    rivers: [
      for (final river in json['rivers'] as List) (river as List).cast<int>(),
    ],
    melds: [
      for (final group in json['melds'] as List)
        [
          for (final meld in group as List)
            MahjongMeld.fromJson(meld as Map<String, dynamic>),
        ],
    ],
    wins: [
      for (final win in json['wins'] as List)
        MahjongWin.fromJson(win as Map<String, dynamic>),
    ],
    actions: {
      for (final action in json['actions'] as List)
        MahjongAction.values.byName(action as String),
    },
    gangTiles: (json['gangTiles'] as List).cast<int>(),
    lastDiscard: json['lastDiscard'] as int?,
    lastDiscardSeat: json['lastDiscardSeat'] as int?,
    drawnTile: json['drawnTile'] as int?,
    claimTile: json['claimTile'] as int?,
    claimSeat: json['claimSeat'] as int?,
    robbingGang: json['robbingGang'] as bool,
  );
}
