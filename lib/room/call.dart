import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

import 'client.dart';
import 'message.dart';

class RoomCall extends ChangeNotifier {
  RoomCall(this.client) {
    _room = client.changes.listen((_) => _enqueue(_sync));
    _signals = client.signals.listen(
      (signal) => _enqueue(() => _receive(signal.$1, signal.$2)),
    );
  }

  final RoomClient client;
  late final StreamSubscription<void> _room;
  late final StreamSubscription<(int, Map<String, dynamic>)> _signals;
  final _peers = <int, _Peer>{};
  MediaStream? _media;
  RTCVideoRenderer? localVideo;
  String? _session;
  Timer? _admission;
  Future<void> _pending = Future<void>.value();
  bool _confirmed = false;
  bool _closed = false;
  bool busy = false;
  bool muted = false;
  bool camera = false;
  String? error;

  bool get joined => _media != null;
  int get connectedPeers =>
      _peers.values.where((peer) => peer.connected).length;
  RTCVideoRenderer? videoFor(int id) => _peers[id]?.video;
  bool connectedTo(int id) => _peers[id]?.connected == true;

  Future<void> _enqueue(Future<void> Function() work) {
    _pending = _pending.then((_) async {
      if (_closed) return;
      try {
        await work();
      } on Object catch (issue) {
        debugPrint('房间通话：$issue');
        error = '无法建立通话，请检查设备权限和局域网连接。';
        _changed();
      }
    });
    return _pending;
  }

  Future<void> join({required bool video}) => _enqueue(() async {
    if (!client.connected || (_media != null && camera == video)) return;
    final members = client.view.members;
    if (!joined && members.where((member) => member.inCall).length >= 6) {
      error = '通话人数已达 6 人。';
      _changed();
      return;
    }
    error = null;
    busy = true;
    _changed();
    MediaStream? candidate;
    RTCVideoRenderer? renderer;
    try {
      candidate = await navigator.mediaDevices.getUserMedia({
        'audio': true,
        'video': video
            ? {
                'facingMode': 'user',
                'width': {'ideal': 640},
                'height': {'ideal': 360},
                'frameRate': {'ideal': 18},
              }
            : false,
      });
      if (_closed || !client.connected) return;
      if (candidate.getAudioTracks().isEmpty ||
          (video && candidate.getVideoTracks().isEmpty)) {
        throw StateError('设备未提供请求的媒体轨道');
      }
      if (video) {
        renderer = RTCVideoRenderer();
        await renderer.initialize();
        renderer.srcObject = candidate;
      }
      for (final track in candidate.getAudioTracks()) {
        track.enabled = !muted;
      }
      await _clear();
      if (_closed || !client.connected) return;
      _media = candidate;
      localVideo = renderer;
      candidate = null;
      renderer = null;
      camera = video;
      final random = Random.secure();
      _session = List.generate(
        24,
        (_) => random.nextInt(36).toRadixString(36),
      ).join();
      _confirmed = false;
      client.setCall(joined: true, camera: camera, session: _session);
      _admission = Timer(const Duration(seconds: 5), () {
        unawaited(
          _enqueue(() async {
            if (!_confirmed && joined) {
              await _clear();
              client.setCall(joined: false);
              error = '房间通话暂时无法加入。';
              _changed();
            }
          }),
        );
      });
      if (Platform.isAndroid || Platform.isIOS) {
        try {
          await Helper.setSpeakerphoneOnButPreferBluetooth();
        } on Object {
          // The platform can select its own audio output.
        }
      }
    } on Object catch (issue) {
      debugPrint('通话设备：$issue');
      error = video ? '无法打开摄像头或麦克风。' : '无法打开麦克风。';
    } finally {
      await renderer?.dispose();
      if (candidate != null) await _disposeMedia(candidate);
      busy = false;
      _changed();
    }
  });

  void toggleMute() {
    if (!joined || busy) return;
    muted = !muted;
    for (final track in _media!.getAudioTracks()) {
      track.enabled = !muted;
    }
    _changed();
  }

  Future<void> leave() => _enqueue(() async {
    if (!joined) return;
    if (client.connected) client.setCall(joined: false);
    await _clear();
    muted = false;
    error = null;
    _changed();
  });

  Future<void> _sync() async {
    if (!joined) {
      _changed();
      return;
    }
    if (!client.connected) {
      await _clear();
      _changed();
      return;
    }
    final localId = client.view.localMember;
    final local = client.view.members.firstWhere(
      (member) => member.id == localId,
    );
    if (local.session != _session) {
      if (_confirmed) {
        await _clear();
        _changed();
      }
      return;
    }
    _confirmed = true;
    _admission?.cancel();
    final available = {
      for (final member in client.view.members)
        if (member.id != localId &&
            member.online &&
            member.inCall &&
            member.session != null)
          member.id: member,
    };
    _earlyIce.removeWhere((key, _) => available[key.$1]?.session != key.$2);
    for (final entry in _peers.entries.toList()) {
      if (available[entry.key]?.session != entry.value.session) {
        _peers.remove(entry.key);
        await entry.value.dispose();
      }
    }
    for (final entry in available.entries) {
      if (localId < entry.key && !_peers.containsKey(entry.key)) {
        final peer = await _createPeer(entry.value);
        try {
          await _addTracks(peer.connection);
          if (!camera && entry.value.camera) {
            await peer.connection.addTransceiver(
              kind: RTCRtpMediaType.RTCRtpMediaTypeVideo,
              init: RTCRtpTransceiverInit(
                direction: TransceiverDirection.RecvOnly,
              ),
            );
          }
          final description = await peer.connection.createOffer();
          await peer.connection.setLocalDescription(description);
          _send(entry.key, peer.session, {
            'kind': 'offer',
            'sdp': description.sdp,
          });
        } on Object {
          _peers.remove(entry.key);
          await peer.dispose();
          rethrow;
        }
      }
    }
    _changed();
  }

  Future<void> _addTracks(RTCPeerConnection connection) async {
    final local = _media!;
    for (final track in local.getTracks()) {
      await connection.addTrack(track, local);
    }
  }

  Future<_Peer> _createPeer(RoomMember remote) async {
    final connection = await createPeerConnection({
      'iceServers': <Map<String, dynamic>>[],
      'sdpSemantics': 'unified-plan',
    });
    final peer = _Peer(connection, remote.session!);
    _peers[remote.id] = peer;
    connection.onIceCandidate = (candidate) {
      if (identical(_peers[remote.id], peer) &&
          (candidate.candidate?.isNotEmpty ?? false)) {
        _send(remote.id, peer.session, {
          'kind': 'candidate',
          'candidate': candidate.candidate,
          'mid': candidate.sdpMid,
          'line': candidate.sdpMLineIndex,
        });
      }
    };
    connection.onConnectionState = (state) {
      if (!identical(_peers[remote.id], peer)) return;
      peer.connected =
          state == RTCPeerConnectionState.RTCPeerConnectionStateConnected;
      if (state == RTCPeerConnectionState.RTCPeerConnectionStateFailed) {
        error = '有成员的媒体连接未建立，可退出后重新加入通话。';
      }
      _changed();
    };
    connection.onTrack = (event) {
      if (event.track.kind != 'video' || event.streams.isEmpty) return;
      unawaited(
        _enqueue(() async {
          if (!identical(_peers[remote.id], peer)) return;
          var renderer = peer.video;
          if (renderer == null) {
            renderer = RTCVideoRenderer();
            try {
              await renderer.initialize();
              peer.video = renderer;
            } on Object {
              await renderer.dispose();
              rethrow;
            }
          }
          renderer.srcObject = event.streams.first;
          _changed();
        }),
      );
    };
    return peer;
  }

  final _earlyIce = <(int, String), List<RTCIceCandidate>>{};

  Future<void> _receive(int id, Map<String, dynamic> signal) async {
    if (!joined || signal['remote'] != _session || !client.connected) return;
    final target = client.view.members
        .where(
          (member) =>
              member.id == id &&
              member.inCall &&
              member.session == signal['session'],
        )
        .firstOrNull;
    if (target == null) return;
    final kind = signal['kind'];
    var peer = _peers[id];
    if (kind == 'candidate') {
      final text = signal['candidate'];
      final mid = signal['mid'];
      final line = signal['line'];
      if (text is! String ||
          (mid != null && mid is! String) ||
          (line != null && (line is! int || line < 0))) {
        return;
      }
      final candidate = RTCIceCandidate(text, mid as String?, line as int?);
      if (peer?.remoteReady == true && peer?.session == target.session) {
        await peer!.connection.addCandidate(candidate);
      } else {
        final pending = _earlyIce.putIfAbsent((id, target.session!), () => []);
        if (pending.length < 64) pending.add(candidate);
      }
      return;
    }
    final sdp = signal['sdp'];
    if (sdp is! String) return;
    if (kind == 'offer' && id < client.view.localMember) {
      if (peer != null) {
        _peers.remove(id);
        await peer.dispose();
      }
      peer = await _createPeer(target);
      await _setRemote(id, peer, RTCSessionDescription(sdp, 'offer'));
      await _addTracks(peer.connection);
      final answer = await peer.connection.createAnswer();
      await peer.connection.setLocalDescription(answer);
      _send(id, peer.session, {'kind': 'answer', 'sdp': answer.sdp});
    } else if (kind == 'answer' &&
        peer != null &&
        peer.session == target.session &&
        id > client.view.localMember) {
      await _setRemote(id, peer, RTCSessionDescription(sdp, 'answer'));
    }
  }

  Future<void> _setRemote(int id, _Peer peer, RTCSessionDescription sdp) async {
    await peer.connection.setRemoteDescription(sdp);
    peer.remoteReady = true;
    for (final candidate
        in _earlyIce.remove((id, peer.session)) ?? const <RTCIceCandidate>[]) {
      await peer.connection.addCandidate(candidate);
    }
  }

  void _send(int id, String remote, Map<String, dynamic> data) {
    final session = _session;
    if (session == null || !client.connected || _closed) return;
    client.signal(id, {'session': session, 'remote': remote, ...data});
  }

  Future<void> _disposeMedia(MediaStream stream) async {
    for (final track in stream.getTracks()) {
      await track.stop();
    }
    await stream.dispose();
  }

  Future<void> _clear() async {
    _admission?.cancel();
    final stream = _media;
    final renderer = localVideo;
    final peers = _peers.values.toList();
    _session = null;
    _media = null;
    localVideo = null;
    camera = false;
    _confirmed = false;
    _peers.clear();
    _earlyIce.clear();
    _changed();
    await Future.wait(peers.map((peer) => peer.dispose()));
    await renderer?.dispose();
    if (stream != null) await _disposeMedia(stream);
  }

  void _changed() {
    if (!_closed) notifyListeners();
  }

  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    await _room.cancel();
    await _signals.cancel();
    if (client.connected && joined) client.setCall(joined: false);
    await _pending;
    await _clear();
    super.dispose();
  }
}

class _Peer {
  _Peer(this.connection, this.session);
  final RTCPeerConnection connection;
  final String session;
  RTCVideoRenderer? video;
  bool remoteReady = false;
  bool connected = false;

  Future<void> dispose() async {
    try {
      await connection.close();
      await connection.dispose();
    } finally {
      await video?.dispose();
    }
  }
}
