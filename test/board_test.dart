import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lantool/game/board.dart';
import 'package:lantool/game/game_round.dart';
import 'package:lantool/game/mode.dart';
import 'package:lantool/room/view.dart';
import 'package:lantool/ui/board_table.dart';
import 'package:lantool/ui/design.dart';

void place(BoardRound r, int point) => r.act(r.turn, 'place', {'at': point});
void move(BoardRound r, int from, int to) =>
    r.act(r.turn, 'move', {'from': from, 'to': to});
void pass(BoardRound r) => r.act(r.turn, 'pass', {});
List<int> cells(BoardRound r) => (r.viewFor(0)['board'] as List).cast<int>();
final invalid = throwsA(isA<GameRuleException>());

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final path = Platform.environment['BOARD_TEST_FONT'];
    if (path == null) return;
    final bytes = ByteData.sublistView(await File(path).readAsBytes());
    await (FontLoader(
      'Geist',
    )..addFont(rootBundle.load('assets/fonts/Geist.ttf'))).load();
    for (final family in ['Noto Sans CJK SC', 'Noto Serif CJK SC']) {
      await (FontLoader(family)..addFont(Future.value(bytes))).load();
    }
  });
  test(
    'freestyle counts a gap-closing overline and rejects invalid, occupied and off-turn plays',
    () {
      final r = BoardRound(GameMode.gomoku, firstSeat: 1);
      for (final at in [-1, 225]) {
        expect(() => place(r, at), invalid);
      }
      expect(() => r.act(0, 'place', {'at': 0}), invalid);
      for (final at in [0, 150, 1, 152, 2, 154, 4, 156, 5, 158]) {
        place(r, at);
      }
      expect(() => place(r, 5), invalid);
      place(r, 3);
      expect(r.winner, 1);
      expect(r.scores, [-1, 1]);
      expect(() => place(r, 10), invalid);
    },
  );
  test('gomoku wins on both diagonals and on the last file', () {
    for (final line in [
      [14, 28, 42, 56, 70],
      [0, 16, 32, 48, 64],
      [14, 29, 44, 59, 74],
    ]) {
      final r = BoardRound(GameMode.gomoku);
      for (var i = 0; i < 5; i++) {
        place(r, line[i]);
        if (i < 4) place(r, 210 + 2 * i);
      }
      expect(r.winner, 0);
    }
  });
  test('full 225-point board without any five draws', () {
    final r = BoardRound(GameMode.gomoku);
    bool black(int i) => (i % 15 + 2 * (i ~/ 15)) % 4 < 2;
    final first = [
          for (var i = 0; i < 225; i++)
            if (black(i)) i,
        ],
        second = [
          for (var i = 0; i < 225; i++)
            if (!black(i)) i,
        ];
    for (var i = 0; i < 225; i++) {
      place(r, (i.isEven ? first : second)[i ~/ 2]);
    }
    expect(r.phase, RoundPhase.finished);
    expect(r.winner, isNull);
    expect(cells(r), isNot(contains(0)));
  });
  test(
    'Go captures before self-check, prohibits positional ko and allows a later changed-board recapture',
    () {
      final r = BoardRound(GameMode.go);
      for (final at in [21, 40, 39, 22, 59, 42, 340, 60, 41]) {
        place(r, at);
      }
      expect(cells(r)[40], 0);
      expect(r.effect, contains('提 1'));
      final before = r.viewFor(r.turn);
      expect(() => place(r, 40), invalid);
      expect(r.viewFor(r.turn), before);
      pass(r);
      pass(r);
      r.act(1, 'resume', {});
      expect(() => place(r, 40), invalid);
      place(r, 350);
      place(r, 330);
      place(r, 40);
      expect(cells(r)[41], 0);
      expect(cells(r)[40], -1);
    },
  );
  test(
    'Go rejects suicide, tracks whole connected dead groups, invalidates consent and resumes',
    () {
      final r = BoardRound(GameMode.go);
      for (final at in [1, 210, 19, 211, 5]) {
        place(r, at);
      }
      expect(() => place(r, 0), invalid);
      pass(r);
      pass(r);
      expect(r.viewFor(0)['stage'], 'scoring');
      r.act(0, 'confirmScore', {});
      r.act(1, 'markDead', {'at': 210});
      expect(r.viewFor(1)['dead'], unorderedEquals([210, 211]));
      expect(r.viewFor(0)['confirmed'], isEmpty);
      r.act(1, 'markDead', {'at': 211});
      expect(r.viewFor(1)['dead'], isEmpty);
      r.act(0, 'resume', {});
      expect(r.turn, 1);
      expect(cells(r)[211], -1);
      place(r, 212);
      pass(r);
      pass(r);
      r.act(0, 'markDead', {'at': 212});
      r.act(0, 'confirmScore', {});
      expect(() => r.act(0, 'confirmScore', {}), invalid);
      r.act(1, 'confirmScore', {});
      expect(cells(r).where((v) => v == -1), isEmpty);
      expect(r.viewFor(0)['blackArea'], 361);
      expect(r.winner, 0);
    },
  );
  test(
    'Go splits shared area and awards white 3.75 stones on an empty-board agreement',
    () {
      final r = BoardRound(GameMode.go, firstSeat: 1);
      pass(r);
      pass(r);
      r.act(1, 'confirmScore', {});
      r.act(0, 'confirmScore', {});
      expect(r.viewFor(1)['blackArea'], 180.5);
      expect(r.winner, 0);
      expect(r.effect, contains('白方胜 3.75 子'));
    },
  );

  test(
    'xiangqi initial board, cannon screens, pawn river, elephant eye, horse leg and flying generals',
    () {
      final r = BoardRound(GameMode.xiangqi);
      expect(cells(r).where((v) => v != 0).length, 32);
      expect(() => move(r, 64, 19), invalid);
      expect(() => move(r, 54, 55), invalid);
      move(r, 64, 1);
      expect(cells(r)[1], 6);
      final knight = BoardRound(GameMode.xiangqi);
      move(knight, 64, 73);
      move(knight, 27, 36);
      expect(() => move(knight, 82, 65), invalid);
      final eye = BoardRound(GameMode.xiangqi);
      move(eye, 64, 73);
      move(eye, 27, 36);
      expect(() => move(eye, 83, 63), invalid);
      final generals = BoardRound(GameMode.xiangqi);
      for (final (f, t) in [
        (58, 49),
        (27, 36),
        (49, 40),
        (29, 38),
        (40, 31),
        (33, 42),
      ]) {
        move(generals, f, t);
      }
      expect(() => move(generals, 31, 30), invalid);
      expect(() => move(generals, 31, 32), invalid);
    },
  );
  test(
    'xiangqi agreement and refusal, out of turn resignation, threefold neutral repetition',
    () {
      final r = BoardRound(GameMode.xiangqi);
      r.act(1, 'offerDraw', {});
      expect(() => r.act(1, 'acceptDraw', {}), invalid);
      r.act(0, 'declineDraw', {});
      r.act(0, 'offerDraw', {});
      r.act(1, 'acceptDraw', {});
      expect(r.winner, isNull);
      expect(r.phase, RoundPhase.finished);
      final resignation = BoardRound(GameMode.gomoku);
      resignation.act(1, 'resign', {});
      expect(resignation.winner, 0);
      final repeat = BoardRound(GameMode.xiangqi);
      for (var i = 0; i < 2; i++) {
        for (final (f, t) in [(82, 65), (1, 20), (65, 82), (20, 1)]) {
          move(repeat, f, t);
        }
      }
      expect(repeat.winner, isNull);
      expect(repeat.effect, contains('三次同局面'));
    },
  );
  test('xiangqi 将死 from standard opening', () {
    final r = BoardRound(GameMode.xiangqi);
    for (final (from, to) in [
      (70, 7),
      (25, 61),
      (64, 67),
      (19, 28),
      (7, 5),
      (61, 58),
      (67, 31),
      (28, 31),
    ]) {
      move(r, from, to);
    }
    expect(r.phase, RoundPhase.finished);
    expect(r.effect, contains('将死'));
    expect(r.winner, 1);
  });
  test('xiangqi 困毙 from standard opening', () {
    final r = BoardRound(GameMode.xiangqi);
    for (final (from, to) in [
      (64, 1),
      (0, 1),
      (70, 7),
      (8, 17),
      (7, 5),
      (2, 22),
      (5, 3),
      (25, 24),
      (3, 6),
      (22, 6),
      (83, 67),
      (1, 0),
      (62, 53),
      (4, 5),
      (54, 45),
      (24, 60),
      (45, 36),
      (60, 56),
      (81, 63),
      (17, 16),
      (89, 62),
      (56, 62),
      (36, 27),
      (0, 27),
      (67, 51),
      (16, 88),
      (63, 45),
      (27, 45),
      (84, 76),
      (45, 51),
      (76, 66),
      (51, 53),
      (58, 49),
      (53, 49),
      (85, 84),
      (62, 57),
      (82, 75),
      (88, 87),
    ]) {
      move(r, from, to);
    }
    expect(r.phase, RoundPhase.finished);
    expect(r.effect, contains('困毙'));
    expect(r.winner, 1);
  });
  test('xiangqi 长将 from standard opening', () {
    final r = BoardRound(GameMode.xiangqi);
    for (final (from, to) in [
      (70, 7),
      (0, 9),
      (7, 5),
      (19, 82),
      (5, 8),
      (25, 7),
      (81, 82),
      (9, 15),
      (64, 68),
      (2, 22),
      (68, 23),
      (15, 12),
      (82, 1),
      (33, 42),
      (8, 6),
      (12, 84),
      (85, 84),
      (7, 8),
      (23, 26),
      (8, 7),
      (1, 3),
      (4, 13),
      (3, 12),
      (13, 4),
      (12, 3),
      (4, 13),
      (3, 12),
      (13, 4),
      (12, 3),
    ]) {
      move(r, from, to);
    }
    expect(r.phase, RoundPhase.finished);
    expect(r.effect, contains('长将'));
    expect(r.winner, 1);
  });
  for (final mode in [GameMode.gomoku, GameMode.go, GameMode.xiangqi]) {
    testWidgets('${mode.name} surface accepts real taps at 560x300', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(560, 300);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final r = BoardRound(mode);
      final seen = <String>[];
      final boundary = GlobalKey();
      if (mode != GameMode.xiangqi) {
        final center = (r.rows * r.cols) ~/ 2;
        for (final p in [
          center - 1,
          center + 1,
          center - r.cols,
          center + r.cols,
        ]) {
          place(r, p);
        }
      }
      final local = mode == GameMode.xiangqi ? 1 : 0;
      if (mode == GameMode.xiangqi) move(r, 54, 45);
      await tester.pumpWidget(
        MaterialApp(
          theme: appTheme(),
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) {
                const seat = SeatView(
                  nickname: '玩家',
                  connected: true,
                  ready: true,
                  score: 0,
                );
                final view = RoomView(
                  roomId: '1',
                  mode: mode,
                  localSeat: local,
                  seats: const [seat, seat],
                  phase: TablePhase.playing,
                  turn: r.turn,
                  turnVersion: r.viewFor(local)['plies'] as int,
                  hostPaused: false,
                  gameData: r.viewFor(local),
                  effect: 'move',
                );
                return RepaintBoundary(
                  key: boundary,
                  child: ColoredBox(
                    color: backdrop,
                    child: BoardTable(
                      view: view,
                      onAction: (action, args) {
                        seen.add(action);
                        setState(() => r.act(local, action, args));
                      },
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final bounds = tester.getRect(
        find.byKey(const ValueKey('board-surface')),
      );
      final step = bounds.width / (r.cols + .35);
      Offset at(int p) {
        if (mode == GameMode.xiangqi) p = 89 - p;
        return bounds.center +
            Offset(
              (p % r.cols - (r.cols - 1) / 2) * step,
              (p ~/ r.cols - (r.rows - 1) / 2) * step,
            );
      }

      if (mode == GameMode.xiangqi) {
        await tester.tapAt(at(27));
        await tester.pumpAndSettle();
        await tester.tapAt(at(36));
        expect(cells(r)[36], -7);
      } else {
        final point = (r.rows * r.cols) ~/ 2;
        await tester.tapAt(at(point));
        expect(cells(r)[point], 1);
      }
      await tester.pumpAndSettle();
      expect(seen, [mode == GameMode.xiangqi ? 'move' : 'place']);
      expect(find.text(r.effect!), findsOneWidget);
      expect(find.text('move'), findsNothing);
      expect(tester.takeException(), isNull);
      final evidence = Platform.environment['BOARD_EVIDENCE'];
      if (evidence != null) {
        await tester.runAsync(() async {
          final image =
              await (boundary.currentContext!.findRenderObject()!
                      as RenderRepaintBoundary)
                  .toImage(pixelRatio: 1);
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          await File(
            '$evidence/${mode.name}-560x300.png',
          ).writeAsBytes(bytes!.buffer.asUint8List());
          image.dispose();
        });
      }
    });
  }
}
