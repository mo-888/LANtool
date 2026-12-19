enum GameCategory {
  cards('扑克'),
  mahjong('麻将'),
  board('棋类'),
  tabletop('桌游');

  const GameCategory(this.label);
  final String label;
}

enum GameMode {
  landlord(GameCategory.cards, '斗地主', '经典叫分', 3),
  fastThree(GameCategory.cards, '跑得快', '16 张', 3),
  fastRanking(GameCategory.cards, '跑得快', '上中下游', 3),
  fastFour(GameCategory.cards, '跑得快', '对座组队', 4),
  climb(GameCategory.cards, '争上游', '四人单副牌', 4),
  doubleRun(GameCategory.cards, '双扣', '温州普通双扣', 4),
  guandan(GameCategory.cards, '掼蛋', '四人对家', 4),
  banzi(GameCategory.cards, '板子', '三人板子炮', 3),
  banziFour(GameCategory.cards, '板子', '四人板子炮', 4),
  goldenFlower(GameCategory.cards, '炸金花', '明暗注', 6, minSeats: 2),
  texas(GameCategory.cards, '德州扑克', '无限注', 10, minSeats: 2),
  blackjack(
    GameCategory.cards,
    '21 点',
    '软 17 停牌',
    7,
    minSeats: 2,
    ruleFile: '21点',
  ),
  niuniu(GameCategory.cards, '牛牛', '庄闲比牌', 6, minSeats: 2),
  threeDukes(GameCategory.cards, '三公', '庄闲比牌', 6, minSeats: 2),
  mahjongThree(GameCategory.mahjong, '四川麻将', '三人自摸血战', 3),
  mahjongFirst(GameCategory.mahjong, '四川麻将', '首位自摸', 3),
  mahjongFour(GameCategory.mahjong, '四川麻将', '血战到底', 4),
  guangdong(GameCategory.mahjong, '广东麻将', '推倒胡', 4),
  gomoku(GameCategory.board, '五子棋', '自由五子棋', 2),
  xiangqi(GameCategory.board, '中国象棋', '标准棋盘', 2),
  go(GameCategory.board, '围棋', '19 路中国规则', 2),
  sanguosha(GameCategory.tabletop, '三国杀', '标准身份场', 8, minSeats: 5);

  const GameMode(
    this.category,
    this.title,
    this.variant,
    this.seats, {
    int? minSeats,
    String? ruleFile,
  }) : minSeats = minSeats ?? seats,
       ruleFile = ruleFile ?? title;

  final GameCategory category;
  final String title;
  final String variant;
  final int minSeats;
  final int seats;
  final String ruleFile;

  bool get isMahjong => category == GameCategory.mahjong;
  bool get isClimbing =>
      this == climb ||
      this == doubleRun ||
      this == guandan ||
      this == banzi ||
      this == banziFour;
  bool get isComparison =>
      this == goldenFlower ||
      this == texas ||
      this == blackjack ||
      this == niuniu ||
      this == threeDukes;
  bool get isBoard => category == GameCategory.board;
  bool get isFast =>
      this == fastThree || this == fastRanking || this == fastFour;
  bool supports(int players) => players >= minSeats && players <= seats;
  String get label => '$title · $variant';
  String get playerLabel =>
      minSeats == seats ? '$seats 人' : '$minSeats–$seats 人';

  static GameMode? parse(Object? value) =>
      values.where((mode) => mode.name == value).firstOrNull;
}

int fastTeam(int seat) => seat % 2;
String fastTeamName(int seat) => fastTeam(seat) == 0 ? '甲队' : '乙队';
