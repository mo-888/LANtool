import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lantool/room/view.dart';
import 'package:lantool/ui/design.dart';
import 'package:lantool/ui/home.dart';
import 'package:lantool/ui/table.dart';

void main() {
  testWidgets('the home screen fits a narrow phone and a wide desktop', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final nickname = TextEditingController(text: '一个很长的测试玩家昵称用于验证截断');
    final address = TextEditingController();
    addTearDown(nickname.dispose);
    addTearDown(address.dispose);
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
                    onCreate: () {},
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
      expect(find.text('斗地主'), findsOneWidget);
      expect(find.text('创建房间'), findsOneWidget);
      expect(find.text('加入房间'), findsWidgets);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('a phone can scroll to the end of a 20-card hand and play it', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(350, 690);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final hand = List.generate(20, (index) => index);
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
      seats: List.generate(
        3,
        (index) => SeatView(
          nickname: '玩家${index + 1}',
          connected: true,
          ready: true,
          score: 0,
        ),
      ),
      hand: hand,
      counts: const [20, 17, 17],
      bottom: const [17, 18, 19],
    );
    List<int>? played;
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(),
        home: Scaffold(
          body: TablePage(
            view: view,
            connected: true,
            onBid: (_) {},
            onPlay: (cards) => played = cards,
            onReset: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final handScroll = find.byWidgetPredicate(
      (widget) =>
          widget is SingleChildScrollView &&
          widget.scrollDirection == Axis.horizontal,
    );
    await tester.drag(handScroll, const Offset(-560, 0));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey(19)));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '出牌'));
    expect(played, [19]);
    expect(tester.takeException(), isNull);
  });
}
