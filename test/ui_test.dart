import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lantool/game/mahjong_view.dart';
import 'package:lantool/game/mode.dart';
import 'package:lantool/room/view.dart';
import 'package:lantool/ui/design.dart';
import 'package:lantool/ui/home.dart';
import 'package:lantool/ui/game_picker.dart';
import 'package:lantool/ui/table.dart';

void main() {
  testWidgets('home creates a room directly on narrow and wide layouts', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final nickname = TextEditingController(text: '一个很长的测试玩家昵称用于验证截断');
    final address = TextEditingController();
    addTearDown(nickname.dispose);
    addTearDown(address.dispose);
    var created = 0;
    for (final size in [const Size(320, 640), const Size(1280, 800)]) {
      tester.view.physicalSize = size;
      await tester.pumpWidget(
        MaterialApp(
          theme: appTheme(),
          home: Scaffold(
            body: Column(
              children: [
                AppHeader(connected: true, onLeave: () {}),
                Expanded(
                  child: HomePage(
                    nickname: nickname,
                    address: address,
                    rooms: const [],
                    searching: false,
                    searchUnavailable: false,
                    joining: false,
                    canScan: true,
                    onCreate: () => created++,
                    onJoin: () {},
                    onScan: () {},
                    onRefresh: () {},
                    onNearby: (_) {},
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('好友牌桌'), findsOneWidget);
      expect(find.text('创建房间'), findsOneWidget);
      expect(find.text('加入房间'), findsWidgets);
      await tester.tap(find.text('创建房间'));
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsNothing);
      expect(tester.takeException(), isNull);
    }
    expect(created, 2);
  });

  testWidgets(
    'the picker groups games and filters the supported player count',
    (tester) async {
      (GameMode, int)? selected;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () async => selected = await pickGame(context, 3),
                child: const Text('打开目录'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('打开目录'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ChoiceChip, '板子炮'));
      await tester.pumpAndSettle();
      expect(find.text('三人上中下游'), findsOneWidget);
      expect(find.text('四人包牌与组队'), findsOneWidget);
      await tester.runAsync(() async {
        await tester.tap(find.byTooltip('查看三人上中下游规则'));
        await rootBundle.loadString('docs/game-rules/板子炮.md');
      });
      await tester.pumpAndSettle();
      expect(find.text(GameMode.banzi.label), findsOneWidget);
      expect(
        find.byWidgetPredicate(
          (widget) =>
              widget is SelectableText &&
              widget.data?.contains('发完 51 张，每人 17 张') == true,
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('关闭'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ChoiceChip, '麻将'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('四川麻将'));
      await tester.pumpAndSettle();
      expect(find.text('首位自摸'), findsNothing);
      await tester.tap(find.text('血战到底'));
      await tester.pumpAndSettle();
      var send = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, '发送游戏邀请'),
      );
      expect(send.onPressed, isNull);
      await tester.tap(find.text('三人自摸血战'));
      await tester.pumpAndSettle();
      send = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, '发送游戏邀请'),
      );
      expect(send.onPressed, isNotNull);
      await tester.tap(find.text('发送游戏邀请'));
      await tester.pumpAndSettle();
      expect(selected, (GameMode.mahjongThree, 3));
    },
  );

  testWidgets('all 20 cards and play controls fit without scrolling', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final view = RoomView(
      roomId: 'ABCDEFGH',
      localSeat: 0,
      phase: TablePhase.playing,
      turnVersion: 2,
      hostPaused: false,
      turn: 0,
      landlord: 0,
      highBid: 3,
      roundNumber: 1,
      seats: _players(3),
      hand: List.generate(20, (index) => index),
      counts: const [20, 17, 17],
      bottom: const [17, 18, 19],
    );
    for (final size in [const Size(560, 300), const Size(350, 690)]) {
      tester.view.physicalSize = size;
      List<int>? played;
      await tester.pumpWidget(
        _table(view, onPlay: (cards) => played = cards, key: ValueKey(size)),
      );
      await tester.pumpAndSettle();
      expect(find.byType(Scrollable), findsNothing);
      final last = find.byKey(const ValueKey(19));
      expect((Offset.zero & size).contains(tester.getCenter(last)), isTrue);
      await tester.tap(last);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, '出牌'));
      expect(played, [19]);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets(
    'a small landscape phone fits four Mahjong seats, a full hand and action buttons',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(560, 300);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final view = RoomView(
        roomId: 'ABCDEFGH',
        localSeat: 0,
        mode: GameMode.mahjongFour,
        phase: TablePhase.playing,
        turnVersion: 2,
        hostPaused: false,
        turn: 0,
        roundNumber: 1,
        seats: _players(4),
        hand: List.generate(14, (i) => i * 4),
        counts: const [14, 13, 13, 13],
        mahjong: MahjongView(
          stage: MahjongStage.discard,
          wallCount: 1,
          suits: List.filled(4, TileSuit.bamboo),
          rivers: List.generate(4, (seat) => List.generate(13, (i) => 56 + i)),
          melds: List.generate(
            4,
            (_) => [const MahjongMeld(MeldType.peng, 12)],
          ),
          wins: const [],
          actions: const {MahjongAction.discard},
          gangTiles: const [],
          drawnTile: 52,
        ),
      );
      (MahjongAction, int?)? sent;
      await tester.pumpWidget(
        _table(view, onMahjong: (action, [value]) => sent = (action, value)),
      );
      await tester.pumpAndSettle();
      expect(find.byType(Scrollable), findsNothing);
      expect(find.text('玩家4'), findsWidgets);
      await tester.tap(find.byKey(const ValueKey(52)));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, '打出'));
      expect(sent, (MahjongAction.discard, 52));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'the landscape settlement offers the next round and screen controls',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(560, 300);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final view = RoomView(
        roomId: 'ABCDEFGH',
        localSeat: 0,
        mode: GameMode.fastFour,
        phase: TablePhase.finished,
        turnVersion: 2,
        hostPaused: false,
        turn: 0,
        roundNumber: 1,
        seats: _players(4),
        counts: const [0, 2, 0, 3],
        roundScores: const [10, -10, 10, -10],
        finishOrder: const [0, 2],
        winningTeam: 0,
        doubleShutout: true,
      );
      var reset = false;
      await tester.pumpWidget(_table(view, onReset: () => reset = true));
      await tester.pumpAndSettle();
      expect(find.text('甲队获胜'), findsOneWidget);
      expect(find.text('败队剩 5 张 · 双关 ×2'), findsOneWidget);
      expect(find.byTooltip('全屏'), findsOneWidget);
      expect(find.byTooltip('关闭音乐'), findsOneWidget);
      await tester.tap(find.text('再来一局'));
      expect(reset, isTrue);
      expect(tester.takeException(), isNull);
    },
  );
}

List<SeatView> _players(int count) => List.generate(
  count,
  (index) => SeatView(
    nickname: '玩家${index + 1}',
    connected: true,
    ready: true,
    score: 0,
  ),
);

Widget _table(
  RoomView view, {
  Key? key,
  ValueChanged<List<int>>? onPlay,
  SendMahjongAction? onMahjong,
  VoidCallback? onReset,
}) => MaterialApp(
  key: key,
  theme: appTheme(),
  home: Scaffold(
    body: TablePage(
      view: view,
      connected: true,
      onBid: (_) {},
      onPlay: onPlay ?? (_) {},
      onMahjong: onMahjong,
      onReset: onReset ?? () {},
      onToggleFullscreen: () {},
      onToggleMusic: () {},
      onLeave: () {},
    ),
  ),
);
