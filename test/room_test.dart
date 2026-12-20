import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lantool/game/cards.dart';
import 'package:lantool/game/fast.dart';
import 'package:lantool/game/mahjong_view.dart';
import 'package:lantool/game/mode.dart';
import 'package:lantool/room/client.dart';
import 'package:lantool/room/invite.dart';
import 'package:lantool/room/server.dart';
import 'package:lantool/room/view.dart';

Future<void> until(bool Function() condition) async {
  final deadline = DateTime.now().add(const Duration(seconds: 5));
  while (!condition()) {
    if (DateTime.now().isAfter(deadline)) {
      fail('Timed out waiting for room update');
    }
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
}

void main() {
  test('invites round-trip and reject unrelated or malformed addresses', () {
    final manual = RoomInvite.parse(' 192.168.1.8:49160 ');
    expect(manual.address, '192.168.1.8:49160');
    final qr = RoomInvite(ip: manual.ip, port: manual.port, roomId: 'Abc12345');
    expect(RoomInvite.parse(qr.shareLink).roomId, 'Abc12345');
    for (final invalid in [
      'https://192.168.1.8:49160',
      '192.168.1.8',
      '192.168.1.8:0',
      '256.1.1.1:2345',
      'localhost:42',
      '192.168.1.8:80000',
      'lantool://192.168.1.8:80/path/extra',
      'lantool://192.168.1.8:80/Abc12345?x=1',
    ]) {
      expect(() => RoomInvite.parse(invalid), throwsFormatException);
    }
  });

  test(
    'protocol v3 clients receive an upgrade notice before joining',
    () async {
      final server = await RoomServer.open('房主');
      addTearDown(server.close);
      final socket = await WebSocket.connect(
        server.loopback.socketUri.toString(),
      );
      addTearDown(socket.close);
      final reply = socket.first.timeout(const Duration(seconds: 5));
      socket.add(
        jsonEncode({
          'type': 'hello',
          'v': 3,
          'roomId': server.roomId,
          'nickname': '旧版玩家',
        }),
      );
      expect(jsonDecode(await reply as String), {
        'type': 'error',
        'message': '房间版本不兼容，请使用相同版本的 LANtool。',
        'fatal': true,
      });
    },
  );

  test(
    'three real clients play, reconnect, score, restart and close a room',
    () async {
      final server = await RoomServer.open('阿杰', mode: GameMode.landlord);
      addTearDown(server.close);
      final host = await RoomClient.connect(
        invite: server.loopback,
        nickname: '阿杰',
        seatToken: server.hostToken,
      );
      addTearDown(host.close);
      final bob = await RoomClient.connect(
        invite: server.loopback,
        nickname: '小林',
      );
      addTearDown(bob.close);
      final chen = await RoomClient.connect(
        invite: server.loopback,
        nickname: '小陈',
      );
      addTearDown(chen.close);
      final players = [host, bob, chen];
      const expectedNames = ['阿杰', '小林', '小陈'];
      await until(
        () => players.every(
          (client) => client.view.seats.every((seat) => seat != null),
        ),
      );
      expect(host.view.seats.map((seat) => seat!.nickname), expectedNames);
      expect(host.view.canStart, isFalse);
      bob.setReady(true);
      chen.setReady(true);
      await until(() => host.view.canStart);
      host.startRound();
      await until(
        () =>
            players.every((client) => client.view.phase == TablePhase.bidding),
      );
      final initialHands = players.map((client) => client.view.hand).toList();
      expect(initialHands.expand((hand) => hand).toSet(), hasLength(51));
      expect(players.map((client) => client.view.bottom.length), [0, 0, 0]);
      expect(
        host.view.toJson().keys.where(
          (key) => key.toLowerCase().contains('hand'),
        ),
        ['hand'],
      );

      final version = host.view.turnVersion;
      bob.bid(3);
      await until(() => bob.takeNotice() != null);
      expect(host.view.turnVersion, version);
      host.bid(3);
      await until(
        () =>
            players.every((client) => client.view.phase == TablePhase.playing),
      );
      expect(host.view.hand, hasLength(20));
      expect(chen.view.bottom, hasLength(3));

      server.setHostPaused(true);
      await until(() => players.every((client) => client.view.hostPaused));
      host.play([host.view.hand.first]);
      await until(() => host.takeNotice() != null);
      expect(host.view.hand, hasLength(20));
      server.setHostPaused(false);
      await until(() => !host.view.paused);

      final seat = bob.view.localSeat;
      bob.setForeground(false);
      await until(() => host.view.seats[seat]?.connected == false);
      expect(host.view.paused, isTrue);
      bob.setForeground(true);
      await until(() => bob.connected && !host.view.paused);
      expect(bob.view.localSeat, seat);
      expect(bob.view.hand, initialHands[seat]);

      final versionBeforePlay = host.view.turnVersion;
      host.play([chen.view.hand.first]);
      await until(() => host.takeNotice() != null);
      expect(host.view.turnVersion, versionBeforePlay);
      for (
        var turn = 0;
        turn < 160 && host.view.phase != TablePhase.finished;
        turn++
      ) {
        final client = players[host.view.turn!];
        final currentVersion = host.view.turnVersion;
        await until(() => client.view.turnVersion == currentVersion);
        client.play(suggestPlay(client.view.hand, client.view.lastCombination));
        await until(() => host.view.turnVersion > currentVersion);
      }
      await until(
        () =>
            players.every((client) => client.view.phase == TablePhase.finished),
      );
      expect(host.view.winner, isNotNull);
      expect(bob.view.seats.map((seat) => seat!.score), host.view.roundScores);
      expect(host.view.roundScores.reduce((a, b) => a + b), 0);
      host.resetRound();
      await until(
        () => players.every((client) => client.view.phase == TablePhase.lobby),
      );
      expect(
        host.view.seats.map((seat) => seat!.score).toList(),
        isNot([0, 0, 0]),
      );
      expect(host.view.canStart, isFalse);
      await server.close();
      await until(() => players.every((client) => client.endReason != null));
    },
  );

  test(
    'a disconnected guest who never confirms welcome does not take the last seat',
    () async {
      final server = await RoomServer.open('房主', mode: GameMode.landlord);
      addTearDown(server.close);
      final host = await RoomClient.connect(
        invite: server.loopback,
        nickname: '房主',
        seatToken: server.hostToken,
      );
      addTearDown(host.close);
      final guest = await RoomClient.connect(
        invite: server.loopback,
        nickname: '访客',
      );
      addTearDown(guest.close);
      final raw = await WebSocket.connect(server.loopback.socketUri.toString());
      addTearDown(() => raw.close());
      raw.listen((_) {});
      raw.add(
        jsonEncode({
          'type': 'hello',
          'v': roomProtocolVersion,
          'roomId': server.loopback.roomId,
          'nickname': '来客',
        }),
      );
      await until(() => host.view.seats[2]?.connected == true);
      await raw.close();
      await until(() => host.view.seats[2]?.connected != true);
      final another = await RoomClient.connect(
        invite: server.loopback,
        nickname: '下一位',
      );
      addTearDown(another.close);
      expect(another.view.localSeat, 2);
    },
  );

  test(
    'a stale command cannot play in a later turn and abandoned seats can be freed',
    () async {
      final server = await RoomServer.open('房主', mode: GameMode.landlord);
      addTearDown(server.close);
      final host = await RoomClient.connect(
        invite: server.loopback,
        nickname: '房主',
        seatToken: server.hostToken,
      );
      addTearDown(host.close);
      final guest = await RoomClient.connect(
        invite: server.loopback,
        nickname: '访客',
      );
      addTearDown(guest.close);
      final raw = await WebSocket.connect(server.loopback.socketUri.toString());
      addTearDown(() => raw.close());
      final inbox = <Map<String, dynamic>>[];
      final subscription = raw.listen(
        (event) =>
            inbox.add(jsonDecode(event as String) as Map<String, dynamic>),
      );
      addTearDown(subscription.cancel);
      raw.add(
        jsonEncode({
          'type': 'hello',
          'v': roomProtocolVersion,
          'roomId': server.loopback.roomId,
          'nickname': '来客',
        }),
      );
      await until(() => inbox.any((message) => message['type'] == 'welcome'));
      raw.add(jsonEncode({'type': 'confirm'}));
      raw.add(jsonEncode({'type': 'ready', 'seq': 1, 'value': true}));
      guest.setReady(true);
      await until(() => host.view.canStart);
      host.startRound();
      await until(() => host.view.phase == TablePhase.bidding);
      final staleVersion = host.view.turnVersion;
      host.bid(0);
      await until(() => guest.view.turn == 1);
      guest.bid(0);
      await until(() => host.view.turn == 2);
      raw.add(
        jsonEncode({
          'type': 'bid',
          'seq': 2,
          'turnVersion': staleVersion,
          'value': 3,
        }),
      );
      await until(() => inbox.any((message) => message['type'] == 'error'));
      expect(host.view.phase, TablePhase.bidding);
      expect(host.view.turn, 2);
      await raw.close();
      await until(() => host.view.paused);
      host.resetRound();
      await until(() => host.view.phase == TablePhase.lobby);
      expect(host.view.seats[2], isNull);
      expect(host.view.roundScores, [0, 0, 0]);
    },
  );
  for (final mode in [GameMode.fastThree, GameMode.fastFour]) {
    test(
      '${mode.name} plays to settlement and preserves every seat on reset',
      () async {
        final (server, clients) = await _openPlayers(mode);
        final host = clients.first;
        await expectLater(
          RoomClient.connect(invite: server.loopback, nickname: '额外来客'),
          throwsA(isA<RoomException>()),
        );
        host.startRound();
        await until(
          () => clients.every((c) => c.view.phase == TablePhase.playing),
        );
        expect(
          clients.expand((client) => client.view.hand).toSet(),
          hasLength(mode.seats == 3 ? 48 : 52),
        );
        expect(clients.every((client) => client.view.opening), isTrue);
        final guest = clients.last;
        final hand = guest.view.hand;
        guest.setForeground(false);
        await until(() => host.view.paused);
        guest.setForeground(true);
        await until(() => guest.connected && !host.view.paused);
        expect(guest.view.hand, hand);
        for (var move = 0; move < 190 && host.view.active; move++) {
          final client = clients[host.view.turn!];
          final version = host.view.turnVersion;
          await until(() => client.view.turnVersion == version);
          client.play(
            suggestFastPlay(
              client.view.hand,
              client.view.lastCombination,
              opening: client.view.opening,
            ),
          );
          await until(() => host.view.turnVersion > version);
        }
        await until(
          () => clients.every((c) => c.view.phase == TablePhase.finished),
        );
        expect(host.view.roundScores.reduce((sum, value) => sum + value), 0);
        expect(
          host.view.seats.map((seat) => seat!.score),
          host.view.roundScores,
        );
        expect(
          clients.every(
            (client) =>
                client.view.finishOrder.join() == host.view.finishOrder.join(),
          ),
          isTrue,
        );
        host.resetRound();
        await until(
          () => clients.every((c) => c.view.phase == TablePhase.lobby),
        );
        expect(host.view.seats.every((seat) => seat != null), isTrue);
        expect(host.view.canStart, isFalse);
      },
    );
  }

  for (final mode in [GameMode.mahjongThree, GameMode.mahjongFour]) {
    test(
      '${mode.name} accepts simultaneous choices and reconnects in the same hand',
      () async {
        final (_, clients) = await _openPlayers(mode);
        final host = clients.first;
        host.startRound();
        await until(
          () => clients.every(
            (c) => c.view.mahjong?.stage == MahjongStage.selectSuit,
          ),
        );
        expect(
          clients.expand((client) => client.view.hand).toSet(),
          hasLength(mode.seats * 13 + 1),
        );
        expect(clients.every((c) => c.view.mahjong!.drawnTile == null), isTrue);
        final dealer = clients[host.view.turn!];
        expect(dealer.view.hand, hasLength(14));
        for (final client in clients) {
          final suits = TileSuit.values.toList()
            ..sort(
              (a, b) => client.view.hand
                  .where((tile) => tileSuit(tile) == a)
                  .length
                  .compareTo(
                    client.view.hand
                        .where((tile) => tileSuit(tile) == b)
                        .length,
                  ),
            );
          client.mahjong(MahjongAction.selectSuit, suits.first.index);
        }
        await until(
          () => clients.every(
            (c) => c.view.mahjong?.stage == MahjongStage.discard,
          ),
        );
        expect(
          clients.every(
            (client) =>
                client.view.mahjong!.suits.every((suit) => suit != null),
          ),
          isTrue,
        );
        for (final c in clients) {
          expect(c.view.mahjong!.drawnTile != null, c == dealer);
        }
        final hand = dealer.view.hand;
        final missing = dealer.view.mahjong!.suits[dealer.view.localSeat];
        final legal = hand.firstWhere(
          (tile) => tileSuit(tile) == missing,
          orElse: () => hand.first,
        );
        final before = dealer.view.turnVersion;
        dealer.mahjong(MahjongAction.discard, legal);
        await until(() => clients.every((c) => c.view.turnVersion > before));
        expect(dealer.view.hand, isNot(contains(legal)));
        final guest = clients.last;
        final guestHand = guest.view.hand;
        guest.setForeground(false);
        await until(() => host.view.paused);
        guest.setForeground(true);
        await until(() => guest.connected && !host.view.paused);
        expect(guest.view.hand, guestHand);
        expect(guest.view.mahjong!.claimTile, host.view.mahjong!.claimTile);
      },
    );
  }
}

Future<(RoomServer, List<RoomClient>)> _openPlayers(GameMode mode) async {
  final server = await RoomServer.open('房主', mode: mode);
  addTearDown(server.close);
  final clients = <RoomClient>[];
  for (var seat = 0; seat < mode.seats; seat++) {
    final client = await RoomClient.connect(
      invite: server.loopback,
      nickname: '玩家${seat + 1}',
      seatToken: seat == 0 ? server.hostToken : null,
    );
    addTearDown(client.close);
    expect(client.view.mode, mode);
    expect(client.view.seats, hasLength(mode.seats));
    expect(client.view.localSeat, seat);
    clients.add(client);
    if (seat > 0) client.setReady(true);
  }
  await until(() => clients.first.view.canStart);
  return (server, clients);
}
