import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lantool/game/fast.dart';
import 'package:lantool/game/mahjong_view.dart';
import 'package:lantool/game/mode.dart';
import 'package:lantool/room/client.dart';
import 'package:lantool/room/invite.dart';
import 'package:lantool/room/message.dart';
import 'package:lantool/room/server.dart';
import 'package:lantool/room/view.dart';

Future<void> _wait(String label, bool Function() condition) async {
  final elapsed = Stopwatch()..start();
  while (!condition()) {
    if (elapsed.elapsed > const Duration(seconds: 5)) fail('Timed out: $label');
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
}

Future<(RoomServer, List<RoomClient>)> _open(int count) async {
  final server = await RoomServer.open('房主');
  addTearDown(server.close);
  final clients = <RoomClient>[];
  for (var i = 0; i < count; i++) {
    final client = await RoomClient.connect(
      invite: server.loopback,
      nickname: i == 0 ? '房主' : '成员$i',
      seatToken: i == 0 ? server.hostToken : null,
    );
    addTearDown(client.close);
    expect(client.view.selectedMode, isNull);
    expect(client.view.localSeat, -1);
    clients.add(client);
  }
  // A message sent after hello/confirm is an in-order barrier for each socket.
  for (final c in clients) {
    c.sendText('入房 ${c.view.localMember}');
  }
  await _wait(
    'members confirmed',
    () => clients.every(
      (c) =>
          c.view.onlineCount == count &&
          c.messages.where((m) => m.kind == MessageKind.text).length == count,
    ),
  );
  return (server, clients);
}

Future<int> _invite(List<RoomClient> clients, GameMode mode, int seats) async {
  final host = clients.first;
  final old = host.view.proposal;
  host.propose(mode, seats);
  await _wait(
    'new proposal for ${mode.name}',
    () => clients.every(
      (c) =>
          c.view.proposal != null &&
          c.view.proposal != old &&
          c.view.selectedMode == mode &&
          c.messages.any(
            (m) =>
                m.kind == MessageKind.game &&
                m.proposal == c.view.proposal &&
                m.players == seats &&
                m.mode == mode,
          ),
    ),
  );
  return host.view.proposal!;
}

Future<void> _start(List<RoomClient> clients, int id, int seats) async {
  final host = clients.first;
  for (var i = 1; i < seats; i++) {
    clients[i].joinGame(id);
    await _wait('join seat $i', () => clients[i].view.localSeat == i);
  }
  await _wait('ready players', () => host.view.canStart);
  host.startRound();
  try {
    await _wait(
      'public start',
      () => clients.every((c) => c.view.phase != TablePhase.lobby),
    );
  } catch (error) {
    fail(
      '$error; participants: ${clients.map((c) => [c.view.localSeat, c.view.phase, c.connected, c.takeNotice(), c.endReason]).toList()}',
    );
  }
}

void main() {
  test('自由房邀请链接、过期邀请、两席开局后第三人继续聊天', () async {
    final (_, members) = await _open(3);
    final host = members.first, guest = members[1], observer = members[2];
    final old = await _invite(members, GameMode.go, 2);
    final current = await _invite(members, GameMode.gomoku, 2);
    final link = RoomInvite.parse(host.gameInvite(current).shareLink);
    expect(link.roomId, host.view.roomId);
    expect(link.game, current);
    guest.joinGame(old);
    String? notice;
    await _wait('stale rejection', () => (notice = guest.takeNotice()) != null);
    expect(notice, contains('邀请已经结束'));
    expect(guest.view.seated, isFalse);
    expect(host.view.canStart, isFalse);
    await _start(members, link.game!, 2);
    expect(observer.view.localSeat, -1);
    expect(observer.view.inTable, isFalse);
    expect(observer.view.hand, isEmpty);
    expect(observer.view.gameData, isNull);
    expect(observer.view.onlineCount, 3);
    members[host.view.turn!].act('place', {'at': 8});
    await _wait(
      'piece placed',
      () => [
        host,
        guest,
      ].every((client) => (client.view.gameData?['board'] as List)[8] != 0),
    );
    expect(guest.view.gameData?['lastAction'], '黑方落子');
    expect(guest.view.effect, 'move');
    observer.sendText('旁观成员还在房间');
    guest.sendText('牌桌成员收到');
    await _wait(
      'cross-room chat',
      () => members.every(
        (c) =>
            c.messages.any(
              (m) =>
                  m.author == observer.view.localMember && m.text == '旁观成员还在房间',
            ) &&
            c.messages.any(
              (m) => m.author == guest.view.localMember && m.text == '牌桌成员收到',
            ),
      ),
    );
    expect(observer.view.gameData, isNull);
  });

  test('成员收到附件元数据，匿名读取拒绝，手动下载逐字节一致', () async {
    final (server, members) = await _open(2);
    final directory = await Directory.systemTemp.createTemp(
      'free-room-download-',
    );
    addTearDown(() => directory.delete(recursive: true));
    final bytes = List.generate(131103, (i) => (i * 37 + 11) % 256);
    await members.first.upload(
      Stream.fromIterable([bytes.sublist(0, 65536), bytes.sublist(65536)]),
      name: '样本 二进制.bin',
      bytes: bytes.length,
      kind: MessageKind.file,
    );
    final client = members.last;
    await _wait(
      'file metadata',
      () => client.messages.any((m) => m.kind == MessageKind.file),
    );
    final item = client.messages.lastWhere((m) => m.kind == MessageKind.file);
    expect(item.fileName, '样本 二进制.bin');
    expect(item.bytes, bytes.length);
    expect(item.author, members.first.view.localMember);
    expect(item.attachment, isNotEmpty);
    expect(item.text, isNull);
    expect(item.toJson().keys.toSet(), {
      'id',
      'author',
      'name',
      'kind',
      'time',
      'fileName',
      'bytes',
      'attachment',
    });
    final uri = Uri(
      scheme: 'http',
      host: server.loopback.ip,
      port: server.port,
      pathSegments: ['attachments', item.attachment!],
    );
    final http = HttpClient()..findProxy = null;
    addTearDown(() => http.close(force: true));
    final unauthenticated = await (await http.getUrl(uri)).close();
    expect(unauthenticated.statusCode, HttpStatus.forbidden);
    expect(await unauthenticated.expand((b) => b).toList(), isEmpty);
    final file = File('${directory.path}/received.bin');
    expect(await file.exists(), isFalse);
    await client.download(item, file);
    expect(await file.readAsBytes(), orderedEquals(bytes));
    expect(await directory.list().length, 1);
  });

  test('通话信令仅投递到匹配的双方当前会话，重入和离开均隔离旧信令', () async {
    final (_, members) = await _open(3);
    final host = members[0], peer = members[1], observer = members[2];
    const source = 'sourceSession0000000000001',
        first = 'targetSession0000000000001',
        second = 'targetSession0000000000002';
    final delivered = <(int, Map<String, dynamic>)>[],
        stray = <(int, Map<String, dynamic>)>[];
    final sub = peer.signals.listen(delivered.add),
        outside = observer.signals.listen(stray.add);
    addTearDown(sub.cancel);
    addTearDown(outside.cancel);
    host.setCall(joined: true, session: source);
    peer.setCall(joined: true, camera: true, session: first);
    bool session(String? id) =>
        host.view.members
            .singleWhere((m) => m.id == peer.view.localMember)
            .session ==
        id;
    await _wait(
      'call membership',
      () => session(first) && host.view.members.first.session == source,
    );
    expect(
      host.view.members
          .singleWhere((m) => m.id == peer.view.localMember)
          .camera,
      isTrue,
    );
    Map<String, dynamic> signal(String from, String to, String marker) => {
      'session': from,
      'remote': to,
      'marker': marker,
    };
    host.signal(peer.view.localMember, signal(source, first, 'initial'));
    await _wait('first signal', () => delivered.isNotEmpty);
    peer.setCall(joined: false);
    await _wait('left call', () => session(null));
    host.signal(peer.view.localMember, signal(source, first, 'after leave'));
    host.sendText('离开通话屏障');
    await _wait(
      'ordered barrier',
      () => peer.messages.any((m) => m.text == '离开通话屏障'),
    );
    peer.setCall(joined: true, session: second);
    await _wait('rejoin session', () => session(second));
    host.signal(
      peer.view.localMember,
      signal('staleSource', second, 'wrong source'),
    );
    host.signal(peer.view.localMember, signal(source, first, 'wrong target'));
    host.signal(
      observer.view.localMember,
      signal(source, second, 'nonparticipant'),
    );
    host.signal(peer.view.localMember, signal(source, second, 'current'));
    host.sendText('信令屏障');
    await _wait(
      'ordered delivery',
      () =>
          members.every((c) => c.messages.any((m) => m.text == '信令屏障')) &&
          delivered.length >= 2,
    );
    expect(delivered.map((v) => v.$2['marker']), ['initial', 'current']);
    expect(delivered.map((v) => v.$1).toSet(), {host.view.localMember});
    expect(stray, isEmpty);
  });

  for (final mode in GameMode.values) {
    test('自由房 ${mode.name}：${mode.seats} 名成员经邀请开局，核对各座位首局快照', () async {
      final (_, members) = await _open(mode.seats);
      final proposal = await _invite(members, mode, mode.seats);
      await _start(members, proposal, mode.seats);
      final unique = <int>{};
      for (final c in members) {
        final v = c.view;
        final seat = v.localSeat;
        expect(v.mode, mode);
        expect(v.roundNumber, 1);
        expect(v.inTable, isTrue);
        expect(v.seatMembers[seat], v.localMember);
        expect(v.seats.every((s) => s?.ready == true), isTrue);
        final data = v.gameData;
        if (mode.isComparison) {
          final players = (data!['players'] as List);
          final handSize = switch (mode) {
            GameMode.texas => 2,
            GameMode.niuniu => 5,
            GameMode.blackjack || GameMode.goldenFlower => 0,
            _ => 3,
          };
          expect(v.hand, hasLength(handSize));
          expect(players[seat]['cards'], v.hand);
          expect(
            players
                .where((p) => p != players[seat])
                .every((p) => (p['cards'] as List).isEmpty),
            isTrue,
          );
          expect(
            (players[seat]['count']),
            mode == GameMode.goldenFlower ? 3 : handSize,
          );
          expect(data['actions'], v.myTurn ? isNotEmpty : isEmpty);
        } else if (mode.isBoard) {
          expect(v.hand, isEmpty);
          final points = mode == GameMode.gomoku
              ? 225
              : mode == GameMode.go
              ? 361
              : 90;
          expect(data!['board'], hasLength(points));
          expect(data['stage'], 'playing');
          expect(
            (data['board'] as List).where((v) => v != 0),
            hasLength(mode == GameMode.xiangqi ? 32 : 0),
          );
        } else if (mode == GameMode.sanguosha) {
          final players = data!['players'] as List;
          expect(v.hand, isEmpty);
          expect(players[seat]['role'], isNotNull);
          expect(
            players.where((p) => p['role'] != null && p['role'] != '主公').length,
            players[seat]['role'] == '主公' ? 0 : 1,
          );
          expect(data['actions'], v.myTurn ? isNotEmpty : isEmpty);
        } else if (mode.isMahjong) {
          expect(
            v.mahjong!.stage,
            mode == GameMode.guangdong
                ? MahjongStage.discard
                : MahjongStage.selectSuit,
          );
          expect(v.hand.length, isIn([13, 14]));
          expect(v.counts.reduce((a, b) => a + b), mode.seats * 13 + 1);
          if (mode != GameMode.guangdong) {
            expect(v.mahjong!.actions, {MahjongAction.selectSuit});
          }
        } else {
          final count = switch (mode) {
            GameMode.landlord || GameMode.banzi => 17,
            GameMode.fastThree || GameMode.fastRanking => 16,
            GameMode.doubleRun || GameMode.guandan => 27,
            _ => 13,
          };
          expect(v.hand, hasLength(count));
          expect(v.counts[seat], count);
          unique.addAll(v.hand);
          if (mode == GameMode.landlord) expect(v.phase, TablePhase.bidding);
          if (mode.isFast) expect(v.opening, isTrue);
          if (mode.isClimbing) expect(data!['stage'], isNotEmpty);
        }
      }
      if (unique.isNotEmpty) {
        expect(
          unique.length,
          members.fold<int>(0, (s, c) => s + c.view.hand.length),
        );
      }
      if (mode == GameMode.banzi) {
        expect(unique, {for (var card = 1; card < 52; card++) card});
      }
      if (mode.isMahjong && mode != GameMode.guangdong) {
        final dealt = [for (final c in members) c.view.hand];
        for (final c in members) {
          c.mahjong(MahjongAction.selectSuit, TileSuit.bamboo.index);
        }
        await _wait(
          'all players move from choosing a suit to the dealer turn',
          () => members.every(
            (c) => c.view.mahjong!.stage == MahjongStage.discard,
          ),
        );
        expect([for (final c in members) c.view.hand], dealt);
        for (final c in members) {
          expect(
            c.view.mahjong!.suits,
            List.filled(mode.seats, TileSuit.bamboo),
          );
          expect(
            c.view.mahjong!.actions.contains(MahjongAction.discard),
            c.view.myTurn,
          );
        }
      }
    });
  }

  test('自由房16张跑得快：首位清手即结算、按剩张计分，下一局由赢家任选首牌', () async {
    final (_, members) = await _open(3);
    final host = members.first;
    final id = await _invite(members, GameMode.fastThree, 3);
    await _start(members, id, 3);
    final deck = members.expand((c) => c.view.hand).toSet();
    expect(deck, {
      for (var i = 0; i < 52; i++)
        if (![44, 49, 50, 51].contains(i)) i,
    });
    expect(members[host.view.turn!].view.hand, contains(0));
    for (var i = 0; i < 200 && host.view.active; i++) {
      final v = host.view;
      final turn = v.turn!;
      final player = members[turn];
      await _wait(
        'current turn',
        () => player.view.turnVersion == v.turnVersion,
      );
      final cards = suggestFastPlay(
        player.view.hand,
        v.lastCombination,
        opening: v.opening,
        nextHasOne: v.counts[(turn + 1) % 3] == 1,
      );
      player.play(cards);
      await _wait('legal move $i', () => host.view.turnVersion > v.turnVersion);
    }
    await _wait(
      'settled',
      () => members.every((c) => c.view.phase == TablePhase.finished),
    );
    final v = host.view, winner = v.winner!;
    expect(v.finishOrder, [winner]);
    expect(v.counts.where((n) => n == 0), hasLength(1));
    expect(v.roundScores.reduce((a, b) => a + b), 0);
    for (var i = 0; i < 3; i++) {
      if (i != winner) {
        expect(v.roundScores[i], v.counts[i] == 16 ? -32 : -v.counts[i]);
      }
    }
    host.resetRound();
    await _wait(
      'renewed invitation',
      () => members.every(
        (c) => c.view.phase == TablePhase.lobby && c.view.proposal != id,
      ),
    );
    for (final c in members.skip(1)) {
      c.joinGame(host.view.proposal!);
    }
    await _wait('ready again', () => host.view.canStart);
    host.startRound();
    await _wait(
      'second round',
      () => members.every((c) => c.view.active && c.view.roundNumber == 2),
    );
    expect(host.view.turn, winner);
    expect(host.view.opening, isFalse);
    final freeCard = members[winner].view.hand.firstWhere((c) => c != 0);
    members[winner].play([freeCard]);
    await _wait(
      'free lead accepted',
      () => host.view.lastCards.contains(freeCard),
    );
  });
}
