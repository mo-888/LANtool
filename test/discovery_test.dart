import 'package:bonsoir/bonsoir.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lantool/game/mode.dart';
import 'package:lantool/room/discovery.dart';
import 'package:lantool/room/invite.dart';

void main() {
  test(
    'discovery can open an IPv4 room even when Avahi resolves IPv6 first',
    () {
      final service = BonsoirService(
        name: 'LANtool-ABCDEFGH',
        type: roomServiceType,
        port: 41234,
        hostAddresses: const ['fe80::42'],
        attributes: {
          'v': '$roomProtocolVersion',
          'game': 'mahjongFour',
          'id': 'ABCDEFGH',
          'host': '小林',
          'ip4': '192.168.1.8',
        },
      );
      final room = NearbyRoom.fromService(service);
      expect(room?.host, '小林');
      expect(room?.mode, GameMode.mahjongFour);
      expect(room?.invite.shareLink, 'lantool://192.168.1.8:41234/ABCDEFGH');
      final resolved = service.copyWith(
        hostAddresses: ['fe80::42', '192.168.1.22'],
      );
      expect(NearbyRoom.fromService(resolved)?.invite.ip, '192.168.1.22');
      expect(NearbyRoom.fromService(service.copyWith(port: 0)), isNull);
      expect(
        NearbyRoom.fromService(service.copyWith(attributes: {'v': '1'})),
        isNull,
      );
    },
  );
}
