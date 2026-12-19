import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../game/mode.dart';
import '../room/view.dart';
import 'design.dart';

class BoardTable extends StatefulWidget {
  const BoardTable({super.key, required this.view, required this.onAction});
  final RoomView view;
  final void Function(String, Map<String, dynamic>) onAction;

  @override
  State<BoardTable> createState() => _BoardTableState();
}

class _BoardTableState extends State<BoardTable> {
  int? selected;
  RoomView get view => widget.view;
  Map<String, dynamic> get data => view.gameData!;
  bool get chess => view.mode == GameMode.xiangqi;
  Set<String> get actions => view.paused || !view.active
      ? {}
      : Set<String>.from(data['actions'] as List);

  @override
  void didUpdateWidget(BoardTable oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.view.turnVersion != view.turnVersion ||
        oldWidget.view.roundNumber != view.roundNumber ||
        oldWidget.view.localSeat != view.localSeat) {
      selected = null;
    }
  }

  void _tap(int point) {
    if (actions.contains('markDead')) {
      if (data['board'][point] != 0) widget.onAction('markDead', {'at': point});
    } else if (actions.contains('place')) {
      if (data['board'][point] == 0) widget.onAction('place', {'at': point});
    } else if (actions.contains('move')) {
      final legal = data['legal'] as Map;
      if (selected != null &&
          (legal['$selected'] as List?)?.contains(point) == true) {
        widget.onAction('move', {'from': selected, 'to': point});
        setState(() => selected = null);
      } else {
        setState(
          () => selected = legal.containsKey('$point') && selected != point
              ? point
              : null,
        );
      }
    }
  }

  Future<void> _control(String action) async {
    if (action == 'resign') {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('认输并结束本局？'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('继续对局'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('确认认输'),
            ),
          ],
        ),
      );
      if (!mounted || confirmed != true || !actions.contains(action)) return;
    }
    widget.onAction(action, {});
  }

  @override
  Widget build(BuildContext context) {
    if (view.gameData == null) return const Center(child: Text('正在同步棋盘'));
    return LayoutBuilder(
      builder: (context, bounds) {
        final landscape = bounds.maxWidth > bounds.maxHeight * 1.18;
        final board = Center(
          child: AspectRatio(
            aspectRatio: (data['cols'] as int) / (data['rows'] as int),
            child: _surface(),
          ),
        );
        final controls = _controls();
        return Padding(
          padding: const EdgeInsets.all(3),
          child: landscape
              ? Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Flexible(child: board),
                    SizedBox(
                      width: math.min(195, bounds.maxWidth * .3),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: SizedBox(width: 166, child: controls),
                      ),
                    ),
                  ],
                )
              : Column(
                  children: [
                    Expanded(child: board),
                    controls,
                  ],
                ),
        );
      },
    );
  }

  Widget _controls() {
    final first = data['firstSeat'] == view.localSeat;
    final color = chess ? (first ? '红' : '黑') : (first ? '黑' : '白');
    final confirmed = (data['confirmed'] as List?) ?? [];
    final scoring = data['stage'] == 'scoring';
    final lastAction = data['lastAction'] as String?;
    final labels = {
      'pass': '虚着',
      'confirmScore': '确认数子',
      'resume': '恢复行棋',
      'offerDraw': '求和',
      'acceptDraw': '同意和棋',
      'declineDraw': '拒绝和棋',
      'resign': '认输',
    };
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          view.paused ? '等待玩家重连' : data['status'] as String,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: gold,
            fontWeight: FontWeight.bold,
            fontSize: 15,
          ),
        ),
        if (view.seated)
          Text(
            '你执$color · 第 ${data['plies']} 手',
            style: const TextStyle(color: muted, fontSize: 12),
          ),
        if (scoring)
          Text(
            '黑方 ${data['blackArea']} 子 · ${confirmed.length}/2 已确认',
            style: const TextStyle(fontSize: 12, color: ink),
          ),
        if (lastAction != null && lastAction != data['status'] && view.active)
          Text(
            lastAction,
            maxLines: 2,
            textAlign: TextAlign.center,
            style: const TextStyle(color: lime, fontSize: 12),
          ),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 4,
          runSpacing: 2,
          children: [
            for (final e in labels.entries)
              if (actions.contains(e.key))
                TextButton(
                  style: TextButton.styleFrom(
                    minimumSize: const Size(44, 34),
                    padding: const EdgeInsets.symmetric(horizontal: 9),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    foregroundColor: e.key == 'resign' ? muted : lime,
                  ),
                  onPressed: () => _control(e.key),
                  child: Text(e.value),
                ),
          ],
        ),
      ],
    );
  }

  Widget _surface() => LayoutBuilder(
    builder: (context, bounds) {
      final cols = data['cols'] as int, rows = data['rows'] as int;
      final grid = _Grid(
        bounds.biggest,
        cols,
        rows,
        chess && view.seated && view.localSeat != data['firstSeat'],
      );
      final targets =
          ((data['legal'] as Map?)?['$selected'] as List?)?.cast<int>() ??
          const <int>[];
      return InteractiveViewer(
        key: ValueKey((view.mode, view.roundNumber, view.localSeat)),
        maxScale: 3,
        child: GestureDetector(
          key: const ValueKey('board-surface'),
          behavior: HitTestBehavior.opaque,
          onTapUp: (details) {
            final point = grid.hit(details.localPosition);
            if (point != null) _tap(point);
          },
          child: Semantics(
            label: '${view.mode.title}棋盘，$cols 路，${data['status']}',
            child: TweenAnimationBuilder<double>(
              key: ValueKey((data['plies'], data['last'])),
              duration: const Duration(milliseconds: 210),
              curve: Curves.easeOutCubic,
              tween: Tween(begin: 0, end: 1),
              builder: (context, t, _) => CustomPaint(
                painter: _BoardPainter(
                  grid: grid,
                  board: (data['board'] as List).cast<int>(),
                  dead: ((data['dead'] as List?) ?? []).cast<int>().toSet(),
                  selected: selected,
                  targets: targets,
                  last: data['last'] as int?,
                  from: data['from'] as int?,
                  chess: chess,
                  t: t,
                ),
                size: bounds.biggest,
              ),
            ),
          ),
        ),
      );
    },
  );
}

class _Grid {
  _Grid(this.size, this.cols, this.rows, this.flipped);
  final Size size;
  final int cols, rows;
  final bool flipped;
  double get step =>
      math.min(size.width / (cols + .35), size.height / (rows + .35));
  Offset get start => Offset(
    (size.width - (cols - 1) * step) / 2,
    (size.height - (rows - 1) * step) / 2,
  );
  Offset xy(int x, int y) => start + Offset(x * step, y * step);
  Offset at(int p) {
    if (flipped) p = rows * cols - 1 - p;
    return xy(p % cols, p ~/ cols);
  }

  int? hit(Offset pos) {
    final d = pos - start, x = (d.dx / step).round(), y = (d.dy / step).round();
    if (x < 0 || x >= cols || y < 0 || y >= rows) return null;
    final p = y * cols + x;
    return flipped ? cols * rows - 1 - p : p;
  }
}

class _BoardPainter extends CustomPainter {
  const _BoardPainter({
    required this.grid,
    required this.board,
    required this.dead,
    required this.selected,
    required this.targets,
    required this.last,
    required this.from,
    required this.chess,
    required this.t,
  });
  final _Grid grid;
  final List<int> board, targets;
  final Set<int> dead;
  final int? selected, last, from;
  final bool chess;
  final double t;
  static const darkWood = Color(0xff60401f);
  @override
  void paint(Canvas canvas, Size size) {
    final frame = Offset.zero & size;
    final edge = RRect.fromRectAndRadius(
      frame,
      Radius.circular(grid.step * .35),
    );
    canvas.save();
    canvas.clipRRect(edge);
    canvas.drawRect(
      frame,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xffb37840),
            Color(0xffedca8c),
            Color(0xffd8a364),
            Color(0xffb77d42),
          ],
          stops: [0, .28, .74, 1],
        ).createShader(frame),
    );
    final grain = Paint()
      ..color = const Color(0x15734420)
      ..style = PaintingStyle.stroke
      ..strokeWidth = .6;
    for (var i = 0; i < 62; i++) {
      final y = size.height * (i + .5) / 62;
      final phase = math.sin(i * 2.1) * size.height * .012;
      final path = Path()
        ..moveTo(0, y)
        ..cubicTo(
          size.width * .25,
          y + phase,
          size.width * .62,
          y - phase * 1.2,
          size.width,
          y + phase * .5,
        );
      canvas.drawPath(path, grain);
    }
    final linePaint = Paint()
      ..color = darkWood
      ..strokeWidth = math.max(.7, grid.step * .035);
    void line(int x, int y, int xx, int yy) =>
        canvas.drawLine(grid.xy(x, y), grid.xy(xx, yy), linePaint);
    for (var y = 0; y < grid.rows; y++) {
      line(0, y, grid.cols - 1, y);
    }
    for (var x = 0; x < grid.cols; x++) {
      if (chess && x > 0 && x < 8) {
        line(x, 0, x, 4);
        line(x, 5, x, 9);
      } else {
        line(x, 0, x, grid.rows - 1);
      }
    }
    if (chess) {
      for (final y in [0, 7]) {
        line(3, y, 5, y + 2);
        line(5, y, 3, y + 2);
      }
      for (final (x, label) in [(2, '楚 河'), (6, '汉 界')]) {
        _text(
          canvas,
          grid.xy(x, 4) + Offset(0, grid.step * .5),
          label,
          grid.step * .56,
          darkWood,
        );
      }
    } else {
      final stars = grid.cols == 19 ? [3, 9, 15] : [3, 7, 11];
      for (final x in stars) {
        for (final y in stars) {
          if (grid.cols == 15 && (x == 7) != (y == 7)) continue;
          canvas.drawCircle(
            grid.xy(x, y),
            grid.step * .105,
            Paint()..color = darkWood,
          );
        }
      }
    }
    for (var p = 0; p < board.length; p++) {
      if (board[p] != 0 && p != last) _piece(canvas, p, grid.at(p), 1);
    }
    if (last != null && board[last!] != 0) {
      final pos = grid.at(last!);
      _piece(
        canvas,
        last!,
        chess && from != null ? Offset.lerp(grid.at(from!), pos, t)! : pos,
        chess ? 1 : .48 + .52 * t,
      );
      final dot =
          pos +
          Offset(chess ? grid.step * .27 : 0, chess ? grid.step * .30 : 0);
      canvas.drawCircle(
        dot,
        grid.step * (chess ? .071 : .10),
        Paint()
          ..color = chess || board[last!] < 0
              ? const Color(0xffa63729)
              : const Color(0xffffdba1),
      );
    }
    final highlights = Paint()
      ..color = const Color(0xff17766b)
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1.4, grid.step * .065);
    if (selected != null) {
      canvas.drawCircle(grid.at(selected!), grid.step * .47, highlights);
    }
    for (final p in targets) {
      if (board[p] != 0) {
        canvas.drawCircle(grid.at(p), grid.step * .465, highlights);
      } else {
        canvas.drawCircle(
          grid.at(p),
          grid.step * .14,
          Paint()..color = const Color(0xff26786b),
        );
      }
    }
    canvas.restore();
  }

  void _piece(Canvas canvas, int p, Offset center, double scale) {
    final piece = board[p];
    final r = grid.step * (chess ? .43 : .455) * scale;
    final rect = Rect.fromCircle(center: center, radius: r);
    canvas.drawCircle(
      center + Offset(r * .08, r * .12),
      r,
      Paint()..color = const Color(0x65402716),
    );
    final colors = chess
        ? const [Color(0xffffe6ad), Color(0xffe4bb76), Color(0xffa86a30)]
        : piece > 0
        ? const [Color(0xff585853), Color(0xff262927), Color(0xff101111)]
        : const [Color(0xfffffff9), Color(0xffe9e7db), Color(0xffaca899)];
    canvas.drawCircle(
      center,
      r,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-.34, -.42),
          radius: .91,
          colors: colors,
        ).createShader(rect),
    );
    if (chess) {
      final color = piece > 0
          ? const Color(0xff9e2e1c)
          : const Color(0xff352b23);
      canvas.drawCircle(
        center,
        r * .84,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = r * .067
          ..color = color,
      );
      final glyph = (piece > 0 ? ' 帅仕相马车炮兵' : ' 将士象马车砲卒')[piece.abs()];
      _text(canvas, center, glyph, r * 1.31, color);
    }
    if (dead.contains(p)) {
      final paint = Paint()
        ..color = const Color(0xffbf4941)
        ..strokeWidth = math.max(1.3, r * .24);
      for (final sign in [-1, 1]) {
        final d = Offset(r * .44, r * .44 * sign);
        canvas.drawLine(center - d, center + d, paint);
      }
    }
  }

  void _text(
    Canvas canvas,
    Offset center,
    String text,
    double size,
    Color color,
  ) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: color,
          fontSize: size,
          height: 1,
          fontWeight: FontWeight.w700,
          fontFamilyFallback: const [
            'Noto Serif CJK SC',
            'Microsoft YaHei',
            'PingFang SC',
          ],
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    painter.paint(
      canvas,
      center - Offset(painter.width / 2, painter.height / 2),
    );
  }

  @override
  bool shouldRepaint(_BoardPainter oldDelegate) => true;
}
