import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lantool/game/cards.dart';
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
    'three real clients play, reconnect, score, restart and close a room',
    () async {
      final server = await RoomServer.open('阿杰');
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
      final server = await RoomServer.open('房主');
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
          'v': 1,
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
      final server = await RoomServer.open('房主');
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
          'v': 1,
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
}
