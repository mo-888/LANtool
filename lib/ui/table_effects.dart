import 'dart:async';
import 'dart:math' as math;

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';

import '../room/view.dart';
import 'design.dart';

class TableSounds {
  final _files = <String, AudioPlayer>{};
  Timer? _deal;
  bool _disposed = false;
  bool _audible = false;

  void update(RoomView? previous, RoomView current, {required bool audible}) {
    _audible = audible && current.inTable;
    if (!_audible) {
      _deal?.cancel();
      return;
    }
    if (previous?.turnVersion == current.turnVersion) return;
    final effect = current.effect;
    if (effect == 'deal') {
      _deal?.cancel();
      unawaited(_play('shuffle'));
      _deal = Timer(
        const Duration(milliseconds: 390),
        () => unawaited(_play('deal')),
      );
    } else {
      final name = switch (effect) {
        'discard' => 'tile',
        'shuffle' ||
        'play' ||
        'peng' ||
        'gang' ||
        'hu' ||
        'move' ||
        'capture' => effect,
        'damage' => 'capture',
        _ => null,
      };
      if (name != null) unawaited(_play(name));
      if (current.phase == TablePhase.finished &&
          previous?.active == true &&
          name != 'hu') {
        unawaited(_play('win'));
      }
    }
  }

  void silence() {
    _audible = false;
    _deal?.cancel();
    for (final player in _files.values) {
      unawaited(_stop(player));
    }
  }

  Future<void> _stop(AudioPlayer player) async {
    try {
      await player.stop();
    } on Object catch (error) {
      debugPrint('音效停止失败：$error');
    }
  }

  Future<void> _play(String name) async {
    if (_disposed || !_audible) return;
    try {
      final player = _files.putIfAbsent(name, AudioPlayer.new);
      await player.stop();
      if (!_disposed && _audible) {
        await player.play(AssetSource('effects/$name.wav'), volume: .55);
      }
    } on Object catch (error) {
      debugPrint('音效播放失败：$error');
    }
  }

  Future<void> dispose() async {
    _disposed = true;
    _deal?.cancel();
    await Future.wait(_files.values.map((player) => player.dispose()));
  }
}

class DealAnimation extends StatelessWidget {
  const DealAnimation({super.key, required this.mahjong});
  final bool mahjong;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 860),
      builder: (context, value, _) {
        if (value >= 1) return const SizedBox.shrink();
        final shuffle = value < .45 ? math.sin(math.pi * value / .45) : 0.0;
        final spread = Curves.easeOutCubic.transform(
          ((value - .45) / .47).clamp(0.0, 1.0),
        );
        final opacity = ((1 - value) / .2).clamp(0.0, 1.0);
        return Center(
          child: Opacity(
            opacity: opacity,
            child: SizedBox(
              width: 162,
              height: 86,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  for (var index = 0; index < 5; index++)
                    Transform.translate(
                      offset: Offset(
                        (index - 2) * (7 + spread * 20) +
                            (index.isEven ? -1 : 1) * shuffle * 19,
                        9 + (index.isEven ? -1 : 1) * shuffle * 10,
                      ),
                      child: Transform.rotate(
                        angle: (index - 2) * (.16 - spread * .12),
                        child: mahjong
                            ? Image.asset('assets/tiles/back.png', width: 32)
                            : const CardFace(width: 31),
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    ),
  );
}

Widget pieceEntrance(
  Widget child, {
  required Key key,
  bool fromAbove = false,
}) => TweenAnimationBuilder<double>(
  key: key,
  tween: Tween(begin: 0, end: 1),
  duration: const Duration(milliseconds: 230),
  curve: Curves.easeOutCubic,
  child: child,
  builder: (context, value, child) => Opacity(
    opacity: value,
    child: Transform.translate(
      offset: Offset(0, (fromAbove ? -16 : 12) * (1 - value)),
      child: child,
    ),
  ),
);
