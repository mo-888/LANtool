import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lantool/game/game_round.dart';
import 'package:lantool/game/mode.dart';
import 'package:lantool/game/sanguosha.dart';
import 'package:lantool/room/view.dart';
import 'package:lantool/ui/sanguosha_table.dart';

typedef StateData = Map<String, dynamic>;

StateData current(SanguoshaRound game) => game.viewFor(game.turn);
List<Map> options(SanguoshaRound game) =>
    (current(game)['actions'] as List).cast<Map>();
List<Map> players(StateData state) => (state['players'] as List).cast<Map>();
void choose(SanguoshaRound game, Map choice) =>
    game.act(game.turn, 'choose', {'index': choice['index']});
void generals(SanguoshaRound game) {
  while (current(game)['stage'] == '选将') {
    choose(game, options(game).first);
  }
}

Map label(SanguoshaRound game, String text) =>
    options(game).firstWhere((a) => a['label'] == text);

void main() {
  for (var seats = 5; seats <= 8; seats++) {
    test('$seats 人身份、选将保密、同时亮将、发牌与主公先手', () {
      final game = SanguoshaRound(seats: seats, random: Random(233 + seats));
      final lord = game.turn;
      final public = players(game.viewFor(-1));
      expect(public.where((p) => p['role'] != null).single['role'], '主公');
      expect(options(game), hasLength(5));
      final roles = [
        for (var i = 0; i < seats; i++) players(game.viewFor(i))[i]['role'],
      ];
      expect(roles.where((s) => s == '忠臣'), hasLength(seats >= 7 ? 2 : 1));
      expect(
        roles.where((s) => s == '反贼'),
        hasLength({5: 2, 6: 3, 7: 3, 8: 4}[seats]!),
      );
      expect(roles.where((s) => s == '内奸'), hasLength(1));
      expect(game.viewFor(-1)['drawCount'], 108);
      choose(game, options(game).first);
      for (var i = 1; i < seats; i++) {
        expect(options(game), hasLength(3));
        expect(
          players(game.viewFor(-1)).where((p) => p['general'] != null),
          hasLength(1),
        );
        choose(game, options(game).first);
      }
      expect(game.turn, lord);
      expect(game.effect, 'deal');
      expect(current(game)['stage'], '出牌阶段');
      final visible = players(game.viewFor(-1));
      expect(visible.map((p) => p['general']).toSet(), hasLength(seats));
      expect(visible[lord]['hp'], 5);
      expect(game.viewFor(-1)['cards'], isEmpty);
      expect(game.viewFor(-1)['actions'], isEmpty);
      expect(game.viewFor(-1)['drawCount'], 108 - 4 * seats - 2);
      final ids = <int>{};
      for (var i = 0; i < seats; i++) {
        expect(visible[i]['count'], i == lord ? 6 : 4);
        final private = game.viewFor(i);
        expect((private['cards'] as List).map((c) => c['id']), game.hand(i));
        expect(ids.intersection(game.hand(i).toSet()), isEmpty);
        ids.addAll(game.hand(i));
        expect((private['actions'] as List).isNotEmpty, i == lord);
        expect(jsonDecode(jsonEncode(private)), private);
      }
    });
  }
  test('拒绝错误座位与伪造动作，保留完整局面', () {
    final game = SanguoshaRound(seats: 5, random: Random(19));
    final before = jsonEncode(current(game));
    for (final (seat, action, index) in [
      ((game.turn + 1) % 5, 'choose', 0),
      (game.turn, 'fake', 0),
      (game.turn, 'choose', -1),
      (game.turn, 'choose', 200),
    ]) {
      expect(
        () => game.act(seat, action, {'index': index}),
        throwsA(isA<GameRuleException>()),
      );
      expect(jsonEncode(current(game)), before);
    }
  });
  test('杀只能打相邻目标，闪响应不掉血，同回合不可再杀，结束弃至体力', () {
    for (var seed = 0; seed < 256; seed++) {
      final game = SanguoshaRound(seats: 5, random: Random(seed));
      generals(game);
      final lord = game.turn;
      final attack = options(
        game,
      ).where((a) => a['label'] == '使用杀').firstOrNull;
      if (attack == null) continue;
      choose(game, attack);
      final targets = options(game).where((a) => a['label'] != '返回').toList();
      expect(
        targets.every(
          (a) => [
            (lord + 1) % 5,
            (lord + 4) % 5,
          ].contains(int.parse((a['label'] as String)[0]) - 1),
        ),
        isTrue,
      );
      choose(game, targets.first);
      expect(game.viewFor(-1)['playedCard'], '杀');
      final target = game.turn;
      final hp = players(current(game))[target]['hp'];
      if (!(current(game)['stage'] as String).contains('请出闪')) continue;
      final dodge = options(game).where((a) => a['card'] != null).firstOrNull;
      if (dodge == null) continue;
      choose(game, dodge);
      expect(players(current(game))[target]['hp'], hp);
      if (current(game)['stage'] != '出牌阶段') continue;
      expect(game.turn, lord);
      expect(options(game).any((a) => a['label'] == '使用杀'), isFalse);
      expect(game.handCount(lord), 5);
      choose(game, label(game, '结束出牌'));
      expect(game.turn, isNot(lord));
      return;
    }
    fail('未覆盖指定阵容');
  });
  test('无懈可击逐座私询，无中生有可以被无懈抵消，无懈也可以被反制', () {
    for (final doubles in [false, true]) {
      var matched = false;
      for (var seed = 0; seed < 3000 && !matched; seed++) {
        final game = SanguoshaRound(seats: 8, random: Random(seed));
        generals(game);
        final s = game.turn;
        final draw = options(
          game,
        ).where((a) => a['label'] == '使用无中生有').firstOrNull;
        if (draw == null) continue;
        final counters = [
          for (var i = 0; i < 8; i++)
            for (final c in game.viewFor(i)['cards'])
              if ((c['label'] as String).endsWith('无懈可击')) i,
        ];
        if (counters.toSet().length < (doubles ? 2 : 1)) continue;
        final before = game.handCount(s);
        choose(game, draw);
        final spent = <int>[];
        final asked = <int>{};
        while ((current(game)['stage'] as String).startsWith('无懈可击')) {
          final actor = game.turn;
          asked.add(actor);
          final choices = options(game);
          final play = choices
              .where((a) => (a['label'] as String).startsWith('打出'))
              .firstOrNull;
          if (play != null &&
              !spent.contains(actor) &&
              spent.length < (doubles ? 2 : 1)) {
            spent.add(actor);
            choose(game, play);
          } else {
            choose(game, label(game, '过'));
          }
        }
        expect(spent.length, doubles ? 2 : 1);
        expect(asked, hasLength(8));
        expect(
          game.handCount(s),
          before - 1 - (spent.contains(s) ? 1 : 0) + (doubles ? 2 : 0),
        );
        expect(current(game)['stage'], '出牌阶段');
        matched = true;
      }
      expect(matched, isTrue);
    }
  });
  test('同栏装备替换，旧装备进弃牌堆，新装备从手牌进入公开装备区', () {
    const weapons = {
      '诸葛连弩',
      '雌雄双股剑',
      '青釭剑',
      '青龙偃月刀',
      '丈八蛇矛',
      '贯石斧',
      '方天画戟',
      '麒麟弓',
      '寒冰剑',
    };
    for (var seed = 0; seed < 256; seed++) {
      final game = SanguoshaRound(seats: 5, random: Random(seed));
      generals(game);
      final s = game.turn;
      List<Map> weaponsInHand() => options(game)
          .where(
            (a) =>
                (a['label'] as String).startsWith('使用') &&
                weapons.contains((a['label'] as String).substring(2)),
          )
          .toList();
      final initial = weaponsInHand();
      if (initial.length < 2) continue;
      final discard = current(game)['discardCount'] as int;
      choose(game, initial.first);
      final old = (players(current(game))[s]['equipment'] as List).single;
      final next = weaponsInHand().first;
      choose(game, next);
      final newEquip = (players(current(game))[s]['equipment'] as List).single;
      expect(newEquip, contains((next['label'] as String).substring(2)));
      expect(game.hand(s), isNot(contains(initial.first['card'])));
      expect(game.hand(s), isNot(contains(next['card'])));
      expect(game.handCount(s), 4);
      expect(current(game)['discardCount'], discard + 1);
      expect(
        (players(game.viewFor(-1))[s]['equipment'] as List).single,
        newEquip,
      );
      expect(old, startsWith('武器 ·'));
      return;
    }
    fail('未覆盖双武器起手');
  });
  test('结束阶段只丢多出的手牌，剩余手牌保持原样', () {
    final game = SanguoshaRound(seats: 7, random: Random(4));
    generals(game);
    final lord = game.turn;
    final before = game.hand(lord).toSet();
    choose(game, label(game, '结束出牌'));
    expect(current(game)['stage'], '弃牌阶段 · 还需弃 1 张');
    final discarded = options(game).last;
    choose(game, discarded);
    expect(game.hand(lord).toSet(), before..remove(discarded['card']));
    expect(game.turn, isNot(lord));
  });
  test('真实动作驱动完整战局，救援、判定、死亡、奖惩及三个胜方', () {
    final endings = <String>{};
    final seen = <String>{};
    var resolves = 0;
    for (var seed = 0; seed < 300; seed++) {
      final random = Random(seed + 441);
      final game = SanguoshaRound(seats: 5 + seed % 4, random: random);
      var count = 0;
      while (game.phase != RoundPhase.finished && count++ < 4500) {
        final state = current(game);
        final actions = options(game);
        expect(
          actions,
          isNotEmpty,
          reason: '局 $seed 步骤 $count ${state['stage']}',
        );
        final stage = state['stage'] as String;
        Map? preferred;
        if (stage.startsWith('遗计 · 分配')) {
          expect(game.viewFor(-1)['stage'], '遗计 · 分配牌');
          expect(stage, isNot('遗计 · 分配牌'));
          seen.add('遗计保密');
        }
        if (stage.startsWith('濒死')) {
          final peaches = actions
              .where((a) => (a['label'] as String).startsWith('救援'))
              .toList();
          if (peaches.isNotEmpty && random.nextInt(4) == 0) {
            preferred = peaches.first;
            seen.add('救援');
          } else {
            preferred = actions.last;
          }
        } else if (stage == '出牌阶段') {
          final cards = actions.where((a) => a.containsKey('card')).toList()
            ..shuffle(random);
          preferred = cards.firstOrNull ?? actions.last;
        } else if (stage.contains('选择目标') || stage.contains('指定杀')) {
          final targets = actions.where((a) => a['label'] != '返回').toList();
          preferred = targets[random.nextInt(targets.length)];
        } else if (stage == '选将') {
          preferred = actions[random.nextInt(actions.length)];
        } else {
          final active = actions.where((a) => a['label'] != '返回').toList();
          preferred = active[random.nextInt(active.length)];
        }
        final wasAlive = players(state).where((p) => p['alive'] == true).length;
        choose(game, preferred);
        final after = game.viewFor(-1);
        final entries = players(after);
        expect(
          entries
              .where((p) => p['alive'] == false)
              .every(
                (p) =>
                    p['role'] != null &&
                    p['count'] == 0 &&
                    (p['equipment'] as List).isEmpty &&
                    (p['delayed'] as List).isEmpty,
              ),
          isTrue,
        );
        if (entries.where((p) => p['alive'] == true).length < wasAlive) {
          seen.add('死亡');
          final events = (after['log'] as List).cast<String>();
          final reward = RegExp(r'^(\d+)号.*击杀反贼，摸三张牌$').firstMatch(events.last);
          if (reward != null) {
            final killer = int.parse(reward.group(1)!) - 1;
            expect(
              entries[killer]['count'],
              (players(state)[killer]['count'] as int) + 3,
            );
          }
          if (events.last == '主公击杀忠臣，弃置全部手牌与装备') {
            final lord = entries.singleWhere((p) => p['role'] == '主公');
            expect(lord['count'], 0);
            expect(lord['equipment'], isEmpty);
          }
        }
        for (final event in (after['log'] as List).cast<String>().reversed.take(
          3,
        )) {
          if (event.contains('判定 ·')) seen.add('判定');
          if (event.contains('击杀反贼')) seen.add('杀反奖励');
          if (event.contains('击杀忠臣')) seen.add('杀忠惩罚');
          if (event.contains('洗混弃牌堆')) seen.add('洗牌');
        }
      }
      expect(
        game.phase,
        RoundPhase.finished,
        reason: '局 $seed 最后状态 ${current(game)}',
      );
      resolves += count;
      final state = game.viewFor(-1);
      final result = state['result'] as String;
      endings.add(result);
      final ps = players(state);
      final live = ps
          .where((p) => p['alive'] == true)
          .map((p) => p['role'])
          .toList();
      if (result == '主忠') {
        expect(live, contains('主公'));
        expect(live, isNot(contains('内奸')));
        expect(live, isNot(contains('反贼')));
      } else {
        expect(live, isNot(contains('主公')));
        expect(result, live.length == 1 && live.single == '内奸' ? '内奸' : '反贼');
      }
      for (var i = 0; i < game.seats; i++) {
        final winning = result == '主忠'
            ? ['主公', '忠臣'].contains(ps[i]['role'])
            : ps[i]['role'] == result;
        expect(game.scores[i], winning ? 1 : -1);
      }
      if (endings.length == 3 && seen.length == 7) {
        debugPrint('完整战局 ${seed + 1} 场，合法动作 $resolves，胜方 $endings，覆盖 $seen');
        return;
      }
    }
    fail('未覆盖全部条件 $endings $seen');
  }, timeout: const Timeout(Duration(minutes: 3)));
  testWidgets('桌面使用当前座位动作，点击选将经回调推进下一位，显示公开主公', (tester) async {
    final game = SanguoshaRound(seats: 5, random: Random(2));
    final lord = game.turn;
    RoomView view(int seat) => RoomView(
      roomId: 'test',
      localSeat: seat,
      seats: List.generate(
        5,
        (i) =>
            SeatView(nickname: '玩家$i', connected: true, ready: true, score: 0),
      ),
      mode: GameMode.sanguosha,
      phase: TablePhase.playing,
      turnVersion: 1,
      hostPaused: false,
      turn: game.turn,
      gameData: game.viewFor(seat),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SanguoshaTable(
            view: view(lord),
            onAction: (name, args) => game.act(lord, name, args),
          ),
        ),
      ),
    );
    final cao = find.textContaining('曹操 · 4体力');
    await tester.ensureVisible(cao);
    await tester.tap(cao);
    await tester.pump();
    expect(game.turn, (lord + 1) % 5);
    expect(players(game.viewFor(-1))[lord]['general'], '曹操');
    expect(tester.takeException(), isNull);
  });

  testWidgets('八人横屏同页显示座位、牌图及结束操作，点击手牌可出牌', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(560, 300);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final (game, action) = Iterable.generate(100, (seed) {
      final game = SanguoshaRound(seats: 8, random: Random(seed));
      generals(game);
      final action = options(
        game,
      ).where((item) => item['label'] == '使用无中生有').firstOrNull;
      return (game, action);
    }).firstWhere((value) => value.$2 != null);
    final local = game.turn;
    final hand = (current(game)['cards'] as List).cast<Map>();
    final card = hand.singleWhere((card) => card['id'] == action!['card']);
    var version = 1;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.only(top: 48),
            child: StatefulBuilder(
              builder: (context, setState) => SanguoshaTable(
                view: RoomView(
                  roomId: 'test',
                  localSeat: local,
                  seats: List.generate(
                    8,
                    (i) => SeatView(
                      nickname: '座位 ${i + 1}',
                      connected: true,
                      ready: true,
                      score: 0,
                    ),
                  ),
                  mode: GameMode.sanguosha,
                  phase: TablePhase.playing,
                  turnVersion: version,
                  hostPaused: false,
                  turn: game.turn,
                  gameData: game.viewFor(local),
                ),
                onAction: (name, args) => setState(() {
                  game.act(local, name, args);
                  version++;
                }),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(Scrollable), findsNothing);
    expect(find.textContaining('座位 8'), findsOneWidget);
    expect(find.byType(Image), findsNWidgets(hand.length));
    expect(find.text('结束出牌'), findsOneWidget);
    await tester.tap(find.byTooltip(card['label'] as String));
    await tester.pumpAndSettle();
    expect(game.viewFor(-1)['playedCard'], '无中生有');
    expect(game.effect, 'play');
    expect(find.byType(Scrollable), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
