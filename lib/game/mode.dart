enum GameMode {
  landlord('斗地主', '三人叫分', 3),
  fastThree('跑得快', '上中下游', 3),
  fastFour('跑得快', '四人组队', 4),
  mahjongThree('川麻', '谁先自摸', 3),
  mahjongFour('川麻', '血战到底', 4);

  const GameMode(this.title, this.variant, this.seats);

  final String title;
  final String variant;
  final int seats;

  bool get isMahjong => this == mahjongThree || this == mahjongFour;
  bool get isFast => this == fastThree || this == fastFour;
  String get label => '$title · $variant';

  static GameMode? parse(Object? value) =>
      values.where((mode) => mode.name == value).firstOrNull;
}

int fastTeam(int seat) => seat % 2;
String fastTeamName(int seat) => fastTeam(seat) == 0 ? '甲队' : '乙队';
