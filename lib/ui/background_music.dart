import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';

import '../game/mode.dart';

class BackgroundMusic {
  AudioPlayer? _player;
  String? _target;
  String? _playing;
  Future<void> _pending = Future<void>.value();
  bool _disposed = false;

  void update(GameMode? mode) {
    if (_disposed) return;
    final track = switch (mode) {
      null => null,
      GameMode.landlord => 'landlord',
      GameMode.fastThree || GameMode.fastRanking || GameMode.fastFour => 'fast',
      GameMode.guandan => 'guandan',
      GameMode.blackjack => 'blackjack',
      GameMode.sanguosha => 'strategy',
      _ when mode.isMahjong => 'mahjong',
      _ when mode.isBoard => 'board',
      _ when mode.isComparison => 'casino',
      _ => 'climb',
    };
    final target = track == null ? null : 'music/$track.mp3';
    if (target == _target) return;
    _target = target;
    _pending = _pending.then((_) async {
      if (_disposed || target != _target || _playing == target) return;
      try {
        if (target == null) {
          await _player?.stop();
        } else {
          final player = _player ??= AudioPlayer();
          await player.setReleaseMode(ReleaseMode.loop);
          await player.play(AssetSource(target), volume: .26);
        }
        _playing = target;
      } on Exception catch (error) {
        _playing = null;
        debugPrint('背景音乐播放失败：$error');
      }
    });
  }

  Future<void> dispose() async {
    _disposed = true;
    await _pending;
    await _player?.dispose();
  }
}
