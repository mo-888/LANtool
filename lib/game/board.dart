import 'game_round.dart';
import 'mode.dart';

/// Positive pieces belong to the starting side. Points are numbered by row,
/// starting in the top left (black's home rank in xiangqi).
class BoardRound implements InteractiveRound {
  BoardRound(this.mode, {this.firstSeat = 0}) : turn = firstSeat {
    if (!mode.isBoard || firstSeat < 0 || firstSeat > 1) {
      throw ArgumentError('棋类对局需要两席及有效先手');
    }
    _board = mode == GameMode.xiangqi
        ? _Xiangqi.start()
        : List.filled(rows * cols, 0);
    if (mode == GameMode.go) _goHistory.add(_board.join(','));
    if (mode == GameMode.xiangqi) _chessPositions.add(_chessKey);
  }

  final GameMode mode;
  final int firstSeat;
  int get cols => switch (mode) {
    GameMode.xiangqi => 9,
    GameMode.go => 19,
    _ => 15,
  };
  int get rows => mode == GameMode.xiangqi ? 10 : cols;
  late List<int> _board;
  @override
  int turn;
  @override
  RoundPhase phase = RoundPhase.playing;
  @override
  int? winner;
  @override
  String? effect;
  @override
  List<int> get scores => [
    for (var i = 0; i < 2; i++) winner == null ? 0 : (winner == i ? 1 : -1),
  ];
  @override
  List<int> hand(int seat) => const [];
  @override
  int handCount(int seat) => 0;

  int? _last, _from, _drawOffer;
  int _plies = 0, _passes = 0;
  bool _scoring = false;
  String? _outcome;
  final _goHistory = <String>{};
  final _dead = <int>{}, _confirmed = <int>{};
  final _chessPositions = <String>[];
  final _chessMoves = <({int seat, bool check})>[];
  Map<String, List<int>>? _legalCache;

  int _color(int seat) => seat == firstSeat ? 1 : -1;
  String _name(int seat) => mode == GameMode.xiangqi
      ? (seat == firstSeat ? '红方' : '黑方')
      : (seat == firstSeat ? '黑方' : '白方');
  String get _chessKey => '${_board.join(',')}:$turn';
  int _point(Object? value) {
    if (value is! int || value < 0 || value >= _board.length) {
      throw const GameRuleException('交叉点超出棋盘');
    }
    return value;
  }

  List<String> _actions(int seat) {
    if (phase == RoundPhase.finished || seat < 0 || seat > 1) return [];
    if (_scoring) {
      return [
        'markDead',
        if (!_confirmed.contains(seat)) 'confirmScore',
        'resume',
        'resign',
      ];
    }
    return [
      if (seat == turn) ...[
        mode == GameMode.xiangqi ? 'move' : 'place',
        if (mode == GameMode.go) 'pass',
      ],
      if (mode == GameMode.xiangqi && _drawOffer == null) 'offerDraw',
      if (_drawOffer == 1 - seat) ...['acceptDraw', 'declineDraw'],
      'resign',
    ];
  }

  @override
  Map<String, dynamic> viewFor(int seat) => {
    'board': List<int>.of(_board),
    'rows': rows,
    'cols': cols,
    'firstSeat': firstSeat,
    'stage': phase == RoundPhase.finished
        ? 'finished'
        : (_scoring ? 'scoring' : 'playing'),
    'status':
        _outcome ??
        (_scoring
            ? '标记公认死子，双方确认数子'
            : _drawOffer != null
            ? '${_name(_drawOffer!)}提议和棋'
            : mode == GameMode.xiangqi && _Xiangqi.checked(_board, _color(turn))
            ? '${_name(turn)}被将军'
            : '${_name(turn)}行棋'),
    'actions': _actions(seat),
    'plies': _plies,
    'last': _last,
    'from': _from,
    'lastAction': ?effect,
    if (mode == GameMode.xiangqi && seat == turn && phase == RoundPhase.playing)
      'legal': {for (final e in _legal.entries) e.key: List<int>.of(e.value)},
    if (mode == GameMode.go) ...{
      'passes': _passes,
      'dead': _dead.toList(),
      'confirmed': _confirmed.toList(),
      if (_scoring || _outcome?.startsWith('数子') == true)
        'blackArea': _blackArea(),
    },
  };

  @override
  void act(int seat, String action, Map<String, dynamic> arguments) {
    if (!_actions(seat).contains(action)) {
      throw const GameRuleException('当前不能执行此操作');
    }
    switch (action) {
      case 'resign':
        _finish(1 - seat, '${_name(seat)}认输，${_name(1 - seat)}胜');
      case 'offerDraw':
        _drawOffer = seat;
        effect = '${_name(seat)}提议和棋';
      case 'acceptDraw':
        _finish(null, '双方同意和棋');
      case 'declineDraw':
        _drawOffer = null;
        effect = '继续行棋';
      case 'pass':
        _passes++;
        _plies++;
        _scoring = _passes >= 2;
        turn = 1 - seat;
        effect = _scoring ? '连续虚着，开始数子' : '${_name(seat)}虚着';
      case 'markDead':
        final at = _point(arguments['at']);
        if (_board[at] == 0) throw const GameRuleException('请选择盘上的棋块');
        final group = _region(_board, at);
        if (_dead.contains(at)) {
          _dead.removeAll(group);
        } else {
          _dead.addAll(group);
        }
        _confirmed.clear();
        effect = '已更新死子标记';
      case 'confirmScore':
        _confirmed.add(seat);
        effect = '${_name(seat)}已确认数子';
        if (_confirmed.length == 2) {
          for (final at in _dead) {
            _board[at] = 0;
          }
          _dead.clear();
          final margin = _blackArea() - 184.25;
          final winningSeat = margin > 0 ? firstSeat : 1 - firstSeat;
          _finish(winningSeat, '数子 · ${_name(winningSeat)}胜 ${margin.abs()} 子');
        }
      case 'resume':
        _passes = 0;
        _scoring = false;
        _dead.clear();
        _confirmed.clear();
        effect = '恢复行棋';
      case 'place':
        final at = _point(arguments['at']);
        if (_board[at] != 0) throw const GameRuleException('此处已有棋子');
        if (mode == GameMode.go) {
          _goPlace(at, _color(seat));
        } else {
          _board[at] = _color(seat);
          effect = '${_name(seat)}落子';
        }
        _last = at;
        _plies++;
        turn = 1 - seat;
        if (mode == GameMode.gomoku) {
          if (_five(at)) {
            _finish(seat, '五子连珠，${_name(seat)}胜');
          } else if (_plies == _board.length) {
            _finish(null, '棋盘已满，和棋');
          }
        }
      case 'move':
        _chessMove(seat, _point(arguments['from']), _point(arguments['to']));
    }
  }

  void _finish(int? winningSeat, String result) {
    winner = winningSeat;
    phase = RoundPhase.finished;
    _outcome = effect = result;
  }

  bool _five(int at) {
    for (final (dx, dy) in [(1, 0), (0, 1), (1, 1), (1, -1)]) {
      var count = 1;
      for (final step in [-1, 1]) {
        var x = at % cols + dx * step, y = at ~/ cols + dy * step;
        while (x >= 0 &&
            x < cols &&
            y >= 0 &&
            y < rows &&
            _board[y * cols + x] == _board[at]) {
          count++;
          x += dx * step;
          y += dy * step;
        }
      }
      if (count >= 5) return true;
    }
    return false;
  }

  Iterable<int> _neighbors(int at) sync* {
    if (at % cols > 0) yield at - 1;
    if (at % cols < cols - 1) yield at + 1;
    if (at >= cols) yield at - cols;
    if (at + cols < _board.length) yield at + cols;
  }

  Set<int> _region(List<int> board, int at) {
    final group = {at}, stack = [at];
    while (stack.isNotEmpty) {
      for (final n in _neighbors(stack.removeLast())) {
        if (board[n] == board[at] && group.add(n)) stack.add(n);
      }
    }
    return group;
  }

  bool _hasLiberty(List<int> board, Set<int> group) =>
      group.any((p) => _neighbors(p).any((n) => board[n] == 0));

  void _goPlace(int at, int color) {
    final next = List<int>.of(_board)..[at] = color;
    var captured = 0;
    for (final n in _neighbors(at)) {
      if (next[n] != -color) continue;
      final group = _region(next, n);
      if (!_hasLiberty(next, group)) {
        for (final p in group) {
          next[p] = 0;
        }
        captured += group.length;
      }
    }
    if (!_hasLiberty(next, _region(next, at))) {
      throw const GameRuleException('禁着：己方棋块无气');
    }
    if (!_goHistory.add(next.join(','))) {
      throw const GameRuleException('禁着：全局同形再现');
    }
    _board = next;
    _passes = 0;
    effect = captured == 0 ? '${_name(turn)}落子' : '${_name(turn)}提 $captured 子';
  }

  double _blackArea() {
    final board = List<int>.of(_board);
    for (final p in _dead) {
      board[p] = 0;
    }
    var black = board.where((c) => c == 1).length.toDouble();
    final visited = <int>{};
    for (var p = 0; p < board.length; p++) {
      if (board[p] != 0 || visited.contains(p)) continue;
      final region = _region(board, p);
      visited.addAll(region);
      final border = {
        for (final q in region)
          for (final n in _neighbors(q))
            if (board[n] != 0) board[n],
      };
      if (border.length == 1) {
        if (border.single == 1) black += region.length;
      } else {
        black += region.length / 2;
      }
    }
    return black;
  }

  Map<String, List<int>> get _legal =>
      _legalCache ??= _Xiangqi.legal(_board, _color(turn));

  void _chessMove(int seat, int from, int to) {
    if (_legal['$from']?.contains(to) != true) {
      throw const GameRuleException('此着不符合走法，或会使己方将帅受攻');
    }
    final taken = _board[to];
    _board[to] = _board[from];
    _board[from] = 0;
    _from = from;
    _last = to;
    _plies++;
    turn = 1 - seat;
    if (_drawOffer == turn) _drawOffer = null;
    _legalCache = null;
    final check = _Xiangqi.checked(_board, _color(turn));
    effect = check
        ? '将军'
        : (taken == 0 ? '${_name(seat)}走棋' : '${_name(seat)}吃子');
    _chessMoves.add((seat: seat, check: check));
    _chessPositions.add(_chessKey);
    if (_legal.isEmpty) {
      _finish(seat, '${check ? "将死" : "困毙"}，${_name(seat)}胜');
      return;
    }
    if (_board.every((c) => c.abs() <= 3)) {
      _finish(null, '双方仅余防守棋子，和棋');
      return;
    }
    final repeats = [
      for (var i = 0; i < _chessPositions.length; i++)
        if (_chessPositions[i] == _chessPositions.last) i,
    ];
    if (repeats.length < 2) return;
    final start = repeats[repeats.length >= 3 ? repeats.length - 3 : 0];
    final cycle = _chessMoves.skip(start);
    final checkers = [
      for (var s = 0; s < 2; s++)
        if (cycle.where((m) => m.seat == s).every((m) => m.check)) s,
    ];
    if (repeats.length >= 3) {
      if (checkers.length == 1) {
        _finish(1 - checkers.single, '${_name(checkers.single)}长将未变着，判负');
      } else {
        _finish(null, '三次同局面，和棋');
      }
    } else if (checkers.length == 1) {
      effect = '${_name(checkers.single)}连续将军，须变着';
    }
  }
}

class _Xiangqi {
  static List<int> start() {
    final board = List.filled(90, 0);
    for (final side in [-1, 1]) {
      int point(int x, int rank) => (side == 1 ? 9 - rank : rank) * 9 + x;
      const home = [5, 4, 3, 2, 1, 2, 3, 4, 5];
      for (var x = 0; x < 9; x++) {
        board[point(x, 0)] = side * home[x];
        if (x.isEven) board[point(x, 3)] = side * 7;
      }
      for (final x in [1, 7]) {
        board[point(x, 2)] = side * 6;
      }
    }
    return board;
  }

  static bool _reaches(List<int> board, int from, int to) {
    final piece = board[from], target = board[to], side = piece.sign;
    if (piece == 0 || from == to || target.sign == side) return false;
    final x = from % 9, y = from ~/ 9, tx = to % 9, ty = to ~/ 9;
    final dx = tx - x, dy = ty - y, ax = dx.abs(), ay = dy.abs();
    final palace = tx >= 3 && tx <= 5 && (side == 1 ? ty >= 7 : ty <= 2);
    switch (piece.abs()) {
      case 1:
        if (target == -side && dx == 0) return _screens(board, from, to) == 0;
        return palace && ax + ay == 1;
      case 2:
        return palace && ax == 1 && ay == 1;
      case 3:
        return ax == 2 &&
            ay == 2 &&
            (side == 1 ? ty >= 5 : ty <= 4) &&
            board[(from + to) ~/ 2] == 0;
      case 4:
        return ax == 2 && ay == 1 && board[from + dx.sign] == 0 ||
            ax == 1 && ay == 2 && board[from + 9 * dy.sign] == 0;
      case 5:
        return (ax == 0 || ay == 0) && _screens(board, from, to) == 0;
      case 6:
        return (ax == 0 || ay == 0) &&
            _screens(board, from, to) == (target == 0 ? 0 : 1);
      case 7:
        return (dx == 0 && dy == -side) ||
            ((side == 1 ? y <= 4 : y >= 5) && ax == 1 && dy == 0);
    }
    return false;
  }

  static int _screens(List<int> board, int from, int to) {
    final step = (to - from).sign * (from ~/ 9 == to ~/ 9 ? 1 : 9);
    var count = 0;
    for (var p = from + step; p != to; p += step) {
      if (board[p] != 0) count++;
    }
    return count;
  }

  static bool checked(List<int> board, int side) {
    final king = board.indexOf(side);
    if (king < 0) return true;
    for (var p = 0; p < 90; p++) {
      if (board[p].sign == -side && _reaches(board, p, king)) return true;
    }
    return false;
  }

  static Map<String, List<int>> legal(List<int> board, int side) {
    final moves = <String, List<int>>{};
    for (var from = 0; from < 90; from++) {
      if (board[from].sign != side) continue;
      for (var to = 0; to < 90; to++) {
        if (!_reaches(board, from, to)) continue;
        final piece = board[from], target = board[to];
        board[to] = piece;
        board[from] = 0;
        final safe = !checked(board, side);
        board[from] = piece;
        board[to] = target;
        if (safe) (moves['$from'] ??= []).add(to);
      }
    }
    return moves;
  }
}
