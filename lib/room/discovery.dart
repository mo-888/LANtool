import 'dart:async';

import 'package:bonsoir/bonsoir.dart';

import '../game/mode.dart';
import 'invite.dart';

class NearbyRoom {
  const NearbyRoom({
    required this.host,
    required this.invite,
    required this.mode,
  });
  final String host;
  final RoomInvite invite;
  final GameMode mode;

  static NearbyRoom? fromService(BonsoirService service) {
    final attributes = service.attributes;
    final id = attributes['id'];
    final host = attributes['host'];
    final mode = GameMode.parse(attributes['game']);
    if (attributes['v'] != '$roomProtocolVersion' ||
        id == null ||
        host == null ||
        mode == null) {
      return null;
    }
    final ip =
        service.hostAddresses.where(isIpv4).firstOrNull ?? attributes['ip4'];
    if (ip == null) return null;
    try {
      return NearbyRoom(
        host: cleanNickname(host),
        mode: mode,
        invite: RoomInvite.parse('lantool://$ip:${service.port}/$id'),
      );
    } on FormatException {
      return null;
    }
  }
}

class RoomDiscovery {
  final _rooms = <String, NearbyRoom>{};
  final _changes = StreamController<void>.broadcast();
  BonsoirDiscovery? _browser;
  StreamSubscription<BonsoirDiscoveryEvent>? _events;
  BonsoirBroadcast? _advertisement;
  Future<void> _publishing = Future<void>.value();
  String? _wantedId;
  String? _publishedId;
  Timer? _scanTimer;
  bool _closed = false;
  bool searching = false;
  bool unavailable = false;

  Stream<void> get changes => _changes.stream;
  List<NearbyRoom> get rooms =>
      _rooms.values.toList()..sort((a, b) => a.host.compareTo(b.host));

  Future<void> refresh() async {
    if (_closed || searching) return;
    searching = true;
    unavailable = false;
    _rooms.clear();
    _notify();
    final old = _browser;
    _browser = null;
    await _events?.cancel();
    await _stopBrowsing(old);
    if (_closed) return;
    final browser = _browser = BonsoirDiscovery(
      type: roomServiceType,
      printLogs: false,
    );
    try {
      await browser.initialize().timeout(const Duration(seconds: 4));
      if (_browser != browser || _closed) return;
      _events = browser.eventStream!.listen(
        (event) => _onEvent(browser, event),
        onError: (Object error) {
          if (_browser == browser) _scanFailed();
        },
        onDone: () {
          if (_browser == browser) _scanFailed();
        },
      );
      await browser.start().timeout(const Duration(seconds: 4));
      if (_browser != browser || _closed || unavailable) return;
      _scanTimer = Timer(const Duration(seconds: 3), () {
        searching = false;
        _notify();
      });
    } on Object {
      if (_browser == browser && !_closed) _scanFailed();
    }
  }

  void _scanFailed() {
    _scanTimer?.cancel();
    searching = false;
    unavailable = true;
    _notify();
  }

  void _onEvent(BonsoirDiscovery browser, BonsoirDiscoveryEvent event) {
    if (_closed || browser != _browser) return;
    switch (event) {
      case BonsoirDiscoveryServiceFoundEvent(:final service):
        _record(service);
        if (service.hostAddresses.isEmpty) {
          unawaited(_resolve(browser, service));
        }
      case BonsoirDiscoveryServiceResolvedEvent(:final service) ||
          BonsoirDiscoveryServiceUpdatedEvent(:final service):
        _record(service);
      case BonsoirDiscoveryServiceLostEvent(:final service):
        _rooms.remove(service.name);
        _notify();
      case BonsoirDiscoveryStoppedEvent():
        _scanFailed();
      default:
        break;
    }
  }

  Future<void> _resolve(
    BonsoirDiscovery browser,
    BonsoirService service,
  ) async {
    try {
      await service.resolve(browser.serviceResolver);
    } on Object {
      // A room can go away between discovery and address resolution.
    }
  }

  void _record(BonsoirService service) {
    final room = NearbyRoom.fromService(service);
    if (room == null || room.invite.roomId == _wantedId) return;
    _rooms[service.name] = room;
    _notify();
  }

  void advertise({
    String? roomId,
    int? port,
    String? nickname,
    GameMode mode = GameMode.landlord,
  }) {
    if (_closed || _wantedId == roomId) return;
    _wantedId = roomId;
    _publishing = _publishing.then((_) async {
      if (_wantedId != roomId || (roomId != null && _publishedId == roomId)) {
        return;
      }
      final previous = _advertisement;
      _advertisement = null;
      _publishedId = null;
      await _stopAdvertising(previous);
      if (_closed || roomId == null || _wantedId != roomId) return;
      final ip = (await localIpv4Addresses()).firstOrNull;
      if (_closed || _wantedId != roomId) return;
      final service = BonsoirService(
        name: 'LANtool-$roomId',
        type: roomServiceType,
        port: port!,
        attributes: {
          'v': '$roomProtocolVersion',
          'id': roomId,
          'host': nickname!,
          'game': mode.name,
          'ip4': ?ip,
        },
      );
      final next = BonsoirBroadcast(service: service, printLogs: false);
      _advertisement = next;
      try {
        await next.initialize().timeout(const Duration(seconds: 4));
        if (_closed || _wantedId != roomId) return;
        await next.start().timeout(const Duration(seconds: 4));
        _publishedId = roomId;
      } on Object {
        await _stopAdvertising(next);
        _advertisement = null;
        if (_wantedId == roomId) _wantedId = null;
      }
    });
  }

  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    _scanTimer?.cancel();
    final browser = _browser;
    _browser = null;
    await _events?.cancel();
    await _stopBrowsing(browser);
    await _publishing;
    await _stopAdvertising(_advertisement);
    await _changes.close();
  }

  Future<void> _stopBrowsing(BonsoirDiscovery? browser) async {
    if (browser == null) return;
    try {
      await browser.stop().timeout(const Duration(seconds: 3));
    } on Object {
      // The OS discovery service can be unavailable independently of direct joins.
    }
  }

  Future<void> _stopAdvertising(BonsoirBroadcast? broadcast) async {
    if (broadcast == null) return;
    try {
      await broadcast.stop().timeout(const Duration(seconds: 3));
    } on Object {
      // The room socket has a separate lifecycle from its advertisement.
    }
  }

  void _notify() {
    if (!_closed) _changes.add(null);
  }
}
