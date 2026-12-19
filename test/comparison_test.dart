import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lantool/game/comparison.dart';
import 'package:lantool/game/game_round.dart';
import 'package:lantool/game/mode.dart';
import 'package:lantool/room/view.dart';
import 'package:lantool/ui/comparison_table.dart';
import 'package:lantool/ui/design.dart';

List<int> cards(String faces) => faces.split(' ').map((c) {
  final face = 'A23456789TJQK'.indexOf(c[0]) + 1;
  final suit = 'shcd'.indexOf(c[1]);
  assert(face > 0 && suit >= 0);
  return ((face + 10) % 13) * 4 + suit;
}).toList();
Map<String, dynamic> player(ComparisonRound r, int viewer, int seat) =>
    (r.viewFor(viewer)['players'] as List)[seat] as Map<String, dynamic>;
List<String> options(ComparisonRound r) =>
    (r.viewFor(r.turn)['actions'] as List).cast<String>();
void act(ComparisonRound r, String action, [int? amount]) =>
    r.act(r.turn, action, {'amount': ?amount});
ComparisonRound game(
  GameMode mode,
  String deck, {
  int seats = 2,
  List<int>? stacks,
}) => ComparisonRound(mode, seats: seats, deck: cards(deck), stacks: stacks);

void main() {
  test('牛牛特殊牌倍率、牛七和同牌面花色顺序', () {
    final ranks = [
      bullRank(cards('As Ah Ac 2d 4s')),
      bullRank(cards('Ks Kh Kc Kd Qs')),
      bullRank(cards('Js Jh Qs Kh Kd')),
      bullRank(cards('3s 7h Tc 4h 6s')),
      bullRank(cards('4s 6h Jc 9s 8d')),
    ];
    expect(ranks.map((r) => r.multiplier), [6, 5, 4, 3, 2]);
    expect(ranks.last.label, '牛7');
    for (var i = 1; i < ranks.length; i++) {
      expect(ranks[i - 1].compareTo(ranks[i]), greaterThan(0));
    }
    expect(
      bullRank(cards('4s 6h Js 9s 8d')).compareTo(ranks.last),
      greaterThan(0),
    );
  });
  test('三公公牌张数优先、十点豹子、混三公和大三公', () {
    final r = [
      '7s 2h Tc',
      '7c 2s Jh',
      'Js Qd Kc',
      'Ts Th Tc',
      'Js Jh Jd',
      'Ks Kh Kd',
    ].map((s) => dukesRank(cards(s))).toList();
    for (var i = 1; i < r.length; i++) {
      expect(r[i].compareTo(r[i - 1]), greaterThan(0));
    }
    expect(r.map((r) => r.multiplier), [3, 3, 5, 7, 9, 9]);
  });
  test('牛牛和三公同时亮牌，庄闲逐家结算', () {
    for (final mode in [GameMode.threeDukes, GameMode.niuniu]) {
      final r = game(
        mode,
        'Ks 7s 3s Kh 2h 3h Kc Tc 3c Kd Qh 3d Qs Jh 4s',
        seats: 3,
      );
      act(r, 'reveal');
      expect(player(r, 0, 1)['cards'], isEmpty);
      expect(r.viewFor(0)['actions'], isEmpty);
      expect(() => r.act(1, 'reveal', {}), throwsA(isA<GameRuleException>()));
      act(r, 'reveal');
      act(r, 'reveal');
      expect(r.phase, RoundPhase.finished);
      expect(r.scores, mode == GameMode.threeDukes ? [-2, 9, -7] : [0, 5, -5]);
      expect(
        player(r, 0, 1)['cards'],
        hasLength(mode == GameMode.niuniu ? 5 : 3),
      );
    }
  });
  test('炸金花 A23、QKA、KA2、235 和同点不比花色', () {
    HandRank rank(String s) => flowerRank(cards(s));
    expect(rank('As 2h 3c').key, [2, 3]);
    expect(rank('As Qh Kc').key, [2, 14]);
    expect(rank('Ks As 2c').label, '散牌');
    expect(rank('2s 3d 5c').label, '散牌');
    expect(rank('As Qh Kc').compareTo(rank('Ah Qc Ks')), 0);
  });
  test('炸金花看牌跟注翻倍，主动开牌平局输，弃牌局保密', () {
    final r = game(GameMode.goldenFlower, 'As Ah Qh Qc Kc Ks');
    expect(r.hand(1), isEmpty);
    expect(player(r, 1, 1)['cards'], isEmpty);
    act(r, 'look');
    expect(r.hand(1), hasLength(3));
    expect(player(r, 0, 1)['cards'], isEmpty);
    expect(r.viewFor(1)['call'], 2);
    act(r, 'call');
    act(r, 'open');
    expect(r.scores, [-3, 3]);
    expect(r.winner, 1);
    expect(player(r, 0, 1)['cards'], hasLength(3));
    final f = game(GameMode.goldenFlower, 'As Ah Qh Qc Kc Ks');
    act(f, 'fold');
    expect(player(f, 1, 0)['cards'], isEmpty);
    expect(f.scores, [1, -1]);
  });
  test('炸金花达到注额上限强制摊牌，平分余数从庄家下家起', () {
    final r = game(
      GameMode.goldenFlower,
      'As Ah 4d Qh Qc 6s Kc Ks 8h',
      seats: 3,
    );
    act(r, 'raise', 10);
    expect(r.phase, RoundPhase.finished);
    expect(r.scores, [-1, -4, 5]);
    expect(r.viewFor(1)['pots'], [
      {
        'amount': 13,
        'seats': [1, 2],
      },
    ]);
  });
  test('21点庄家暗牌保护，软17停牌及天然21的3:2', () {
    final r = game(GameMode.blackjack, 'As Ah Ks 6c 9s');
    act(r, 'wager', 10);
    expect(r.phase, RoundPhase.finished);
    expect(r.scores, [-15, 15]);
    final s = game(GameMode.blackjack, '9s Ah 9h 6c Kh');
    act(s, 'wager', 10);
    expect(s.hand(0), cards('Ah'));
    expect(player(s, 1, 0)['cards'], cards('Ah'));
    expect(player(s, 0, 1)['cards'], isEmpty);
    act(s, 'stand');
    expect(s.hand(0), cards('Ah 6c'));
    expect(s.scores, [-10, 10]);
    final t = game(GameMode.blackjack, 'Ac Ah Ks Kh');
    act(t, 'wager', 10);
    expect(t.scores, [0, 0]);
    final b = game(GameMode.blackjack, 'Ts Ah 8c Kh');
    act(b, 'wager', 10);
    expect(b.scores, [10, -10]);
  });
  test('21点分A每手一张且按普通21结算，其他分牌可加倍', () {
    final a = game(GameMode.blackjack, 'As 9c Ah 8c Ks 6s');
    expect(() => act(a, 'wager', 3), throwsA(isA<GameRuleException>()));
    act(a, 'wager', 10);
    act(a, 'split');
    expect(a.phase, RoundPhase.finished);
    expect(a.scores, [-10, 10]);
    expect((player(a, 1, 1)['hands'] as List).map((h) => h['net']), [10, 0]);
    final b = game(GameMode.blackjack, '8s 9s 8c 8h 3s 2c Ks Kd');
    act(b, 'wager', 10);
    act(b, 'split');
    act(b, 'double');
    act(b, 'hit');
    act(b, 'stand');
    expect(b.scores, [-30, 30]);
    expect((player(b, 1, 1)['hands'] as List).map((h) => h['net']), [20, 10]);
  });
  test('21点普通分牌可再分至四手，后续手牌张数独立', () {
    final r = game(GameMode.blackjack, '8s 9s 8h 8d 8c 2s 8d 3s 8s 8h 2h');
    act(r, 'wager', 10);
    for (var i = 0; i < 3; i++) {
      act(r, 'split');
    }
    expect(options(r), isNot(contains('split')));
    act(r, 'hit');
    expect(r.handCount(1), 3);
    act(r, 'stand');
    expect(r.handCount(1), 2);
    for (var i = 0; i < 3; i++) {
      act(r, 'stand');
    }
    expect(player(r, 0, 1)['hands'], hasLength(4));
    expect(r.phase, RoundPhase.finished);
  });
  test('德州扑克七选五、A2345、踢脚及两组三条葫芦', () {
    HandRank rank(String s) => holdemRank(cards(s));
    expect(rank('As 2h 3c 4s 5h 8s 9d').key, [4, 5]);
    expect(rank('As Ah Ad Kh Kc Kd 3s').key, [6, 14, 13]);
    expect(
      rank('Ks Kd As Qs 9c 6h 2s').compareTo(rank('Kh Kc Ad Qc 8s 6d 2h')),
      greaterThan(0),
    );
    expect(rank('Ts Js Qs Ks As 2h 2d').key, [8, 14]);
  });
  test('德州扑克双人盲注和烧牌，公共牌决定并列胜负', () {
    final r = game(GameMode.texas, '2s 3s 4h 5s 6d Ts Js Qs 7d Ks 8d As');
    expect(r.turn, 0);
    expect(player(r, 1, 0)['cards'], isEmpty);
    act(r, 'call');
    expect(r.turn, 1);
    act(r, 'check');
    expect(r.turn, 1);
    expect(r.viewFor(1)['board'], cards('Ts Js Qs'));
    for (var i = 0; i < 6; i++) {
      act(r, 'check');
    }
    expect(r.phase, RoundPhase.finished);
    expect(r.scores, [0, 0]);
    expect(r.winner, isNull);
    expect(r.viewFor(0)['board'], cards('Ts Js Qs Ks As'));
  });
  test('德州扑克不足额全下不能单独重开，累计足额允许加注', () {
    ComparisonRound round(int short) => game(
      GameMode.texas,
      'As Ah Ac Ad 2s Ks Kh Kc Kd 3s',
      seats: 5,
      stacks: [100, 100, 100, 5, short],
    );
    for (final short in [7, 8]) {
      final r = round(short);
      // Dealer 0, blinds 1/2, initial actor 3. Let 3 and 4 call before 0 raises to 4.
      act(r, 'call');
      act(r, 'call');
      act(r, 'raise', 4);
      act(r, 'call');
      act(r, 'call');
      act(r, 'allIn'); // seat 3 to 5 (+1).
      if (short == 7) {
        act(r, 'call');
        expect(options(r), isNot(contains('raise')));
        expect(() => act(r, 'raise', 7), throwsA(isA<GameRuleException>()));
      } else {
        // Full raise from 5 to 8 reopens to 11.
        act(r, 'allIn');
        expect(options(r), contains('raise'));
        expect(r.viewFor(0)['min'], 11);
      }
    }
    final r = game(
      GameMode.texas,
      'As Ah Ac Ad 2s Ks Kh Kc Kd 3s',
      seats: 5,
      stacks: [100, 100, 100, 8, 10],
    );
    act(r, 'call');
    act(r, 'call');
    act(r, 'raise', 6);
    act(r, 'call');
    act(r, 'call');
    act(r, 'allIn');
    act(r, 'allIn');
    expect(r.turn, 0);
    expect(options(r), contains('raise'));
    expect(r.viewFor(0)['min'], 14);
  });
  test('德州扑克全下分主池边池并退还单人超额，保存筹码', () {
    final r = game(
      GameMode.texas,
      'Ks Qs As Kh Qh Ah 6d 2s 4c 7h 8d 9c 3d Jd',
      seats: 3,
      stacks: [50, 100, 150],
    );
    act(r, 'allIn');
    act(r, 'allIn');
    act(r, 'call');
    expect(r.phase, RoundPhase.finished);
    expect(r.scores, [100, 0, -100]);
    expect(r.viewFor(0)['pots'], [
      {
        'amount': 150,
        'seats': [0],
      },
      {
        'amount': 100,
        'seats': [1],
      },
    ]);
    final f = game(
      GameMode.texas,
      'Ks Qs As Kh Qh Ah 6d 2s 4c 7h 8d 9c 3d Jd',
      seats: 3,
      stacks: [150, 50, 100],
    );
    act(f, 'allIn');
    act(f, 'call');
    act(f, 'call');
    expect(f.scores, [150, -50, -100]);
    expect((f.viewFor(0)['pots'] as List).last, {
      'amount': 50,
      'seats': [0],
    });
  });
  test('德州扑克短大盲按足额跟注，弃牌底牌保密', () {
    final r = game(
      GameMode.texas,
      'Ks Qs As Kh Qh Ah',
      seats: 3,
      stacks: [40, 40, 1],
    );
    expect(r.viewFor(0)['call'], 2);
    final f = game(GameMode.texas, 'Ks Qs Kh Qh');
    act(f, 'fold');
    expect(player(f, 0, 1)['cards'], isEmpty);
    expect(f.scores, [-1, 1]);
  });
  test('五种玩法各100局从合法动作走到结算，每局积分守恒', () {
    final random = math.Random(2718);
    for (final mode in [
      GameMode.texas,
      GameMode.goldenFlower,
      GameMode.blackjack,
      GameMode.niuniu,
      GameMode.threeDukes,
    ]) {
      for (var i = 0; i < 100; i++) {
        final seats = 2 + random.nextInt(mode.seats - 1);
        final deck = List.generate(
          mode == GameMode.blackjack ? 312 : 52,
          (i) => i % 52,
        )..shuffle(random);
        final r = ComparisonRound(
          mode,
          seats: seats,
          dealer: i % seats,
          deck: deck,
          stacks: [for (var s = 0; s < seats; s++) 1 + random.nextInt(40)],
        );
        var moves = 0;
        while (r.phase != RoundPhase.finished && moves++ < 300) {
          final actions = options(r);
          final a = actions[random.nextInt(actions.length)];
          act(
            r,
            a,
            a == 'wager'
                ? 10
                : a == 'raise'
                ? r.viewFor(r.turn)['min'] as int
                : null,
          );
        }
        expect(r.phase, RoundPhase.finished);
        expect(r.scores.reduce((a, b) => a + b), 0);
      }
    }
  });
  testWidgets('小横屏十人局显示座位，选择合法加注额并发送动作', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(640, 270);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final r = ComparisonRound(GameMode.texas, seats: 10);
    final view = RoomView(
      mode: GameMode.texas,
      roomId: 'room',
      localSeat: r.turn,
      turn: r.turn,
      seats: List.generate(
        10,
        (i) => SeatView(
          nickname: '玩家${i + 1}',
          connected: true,
          ready: true,
          score: 0,
        ),
      ),
      phase: TablePhase.playing,
      turnVersion: 0,
      hostPaused: false,
      gameData:
          jsonDecode(jsonEncode(r.viewFor(r.turn))) as Map<String, dynamic>,
    );
    final font = Platform.environment['COMPARISON_FONT'];
    if (font != null) {
      await tester.runAsync(() async {
        final bytes = await File(font).readAsBytes();
        final fontLoader = FontLoader('Noto Sans CJK SC')
          ..addFont(Future.value(ByteData.sublistView(bytes)));
        await fontLoader.load();
      });
    }
    final key = GlobalKey();
    String? action;
    Map<String, dynamic>? args;
    await tester.pumpWidget(
      MaterialApp(
        theme: font == null
            ? appTheme()
            : ThemeData(
                brightness: Brightness.dark,
                fontFamily: 'Noto Sans CJK SC',
                colorScheme: appTheme().colorScheme,
                scaffoldBackgroundColor: backdrop,
              ),
        home: Scaffold(
          body: RepaintBoundary(
            key: key,
            child: ComparisonTable(
              view: view,
              onAction: (a, m) {
                action = a;
                args = m;
              },
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final out = Platform.environment['COMPARISON_SCREENSHOT'];
    if (out != null) {
      await tester.runAsync(() async {
        final boundary =
            key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final image = await boundary.toImage();
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        await File(out).writeAsBytes(bytes!.buffer.asUint8List());
        image.dispose();
      });
    }
    await tester.tap(find.text('加注'));
    await tester.pumpAndSettle();
    expect(find.text('4 分'), findsOneWidget);
    await tester.tap(find.text('确认'));
    await tester.pumpAndSettle();
    expect(action, 'raise');
    expect(args, {'amount': 4});
    expect(tester.takeException(), isNull);
  });
}
