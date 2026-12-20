import 'dart:io';

const roomProtocolVersion = 4;
const roomServiceType = '_lantool._tcp';
final _ipv4 = RegExp(r'^[0-9]{1,3}(\.[0-9]{1,3}){3}$');
final _roomCode = RegExp(r'^[a-zA-Z0-9]{8}$');

class RoomInvite {
  const RoomInvite({
    required this.ip,
    required this.port,
    this.roomId,
    this.game,
  });

  final String ip;
  final int port;
  final String? roomId;
  final int? game;

  String get address => '$ip:$port';
  String get shareLink =>
      'lantool://$address${roomId == null ? '' : '/$roomId'}${game == null ? '' : '?game=$game'}';
  Uri get socketUri => Uri(scheme: 'ws', host: ip, port: port, path: '/room');

  static RoomInvite parse(String input) {
    final text = input.trim();
    final manual = RegExp(r'^([0-9.]+):([0-9]+)$').firstMatch(text);
    final link = RegExp(
      r'^lantool://([0-9.]+):([0-9]+)(?:/([a-zA-Z0-9]+))?(?:\?game=([0-9]+))?$',
    ).firstMatch(text);
    final match = manual ?? link;
    final ip = match?.group(1);
    final port = int.tryParse(match?.group(2) ?? '');
    final roomId = link?.group(3);
    final gameText = link?.group(4);
    final game = int.tryParse(gameText ?? '');
    if (ip == null ||
        !isIpv4(ip) ||
        port == null ||
        port < 1 ||
        port > 65535 ||
        (roomId != null && !_roomCode.hasMatch(roomId)) ||
        (gameText != null && (roomId == null || game == null || game < 1))) {
      throw const FormatException('请输入房主显示的地址，例如 192.168.1.8:49160。');
    }
    return RoomInvite(ip: ip, port: port, roomId: roomId, game: game);
  }
}

bool isIpv4(String ip) =>
    _ipv4.hasMatch(ip) &&
    InternetAddress.tryParse(ip)?.type == InternetAddressType.IPv4;

String cleanNickname(String input) {
  final nickname = input.trim();
  if (nickname.isEmpty ||
      nickname.runes.length > 16 ||
      RegExp(r'[\x00-\x1f\x7f]').hasMatch(nickname)) {
    throw const FormatException('请输入 1–16 个字符的昵称。');
  }
  return nickname;
}

Future<List<String>> localIpv4Addresses() async {
  try {
    final interfaces = await NetworkInterface.list(
      type: InternetAddressType.IPv4,
      includeLinkLocal: true,
    );
    int priority(NetworkInterface interface) {
      final name = interface.name.toLowerCase();
      if (RegExp(
        r'tun|tap|veth|docker|tailscale|utun|vmware|virtual|vbox|bridge|^br-',
      ).hasMatch(name)) {
        return 2;
      }
      if (RegExp(
        r'^(wl|wifi|wi-fi|en|eth)|wlan|ethernet|无线|以太',
      ).hasMatch(name)) {
        return 0;
      }
      return 1;
    }

    interfaces.sort((a, b) => priority(a).compareTo(priority(b)));
    return <String>{
      for (final interface in interfaces)
        ...interface.addresses.map((address) => address.address),
    }.toList();
  } on SocketException {
    return [];
  }
}

class RoomException implements Exception {
  const RoomException(this.message);
  final String message;
  @override
  String toString() => message;
}
