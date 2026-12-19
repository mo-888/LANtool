import 'cards.dart';

enum RoundPhase { bidding, playing, finished }

class GameRuleException implements Exception {
  const GameRuleException(this.message);
  final String message;
}

abstract interface class GameRound {
  RoundPhase get phase;
  int get turn;
  List<int> hand(int seat);
  int handCount(int seat);
  List<int> get scores;
}

abstract interface class CardRound implements GameRound {
  void play(int seat, List<int> cards);
  int? get winner;
  int? get lastPlayer;
  Combination? get lastCombination;
  List<int> get lastCards;
  List<int> get trickPasses;
}

abstract interface class InteractiveRound implements GameRound {
  void act(int seat, String action, Map<String, dynamic> arguments);
  Map<String, dynamic> viewFor(int seat);
  int? get winner;
  String? get effect;
}
