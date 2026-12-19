import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../game/mode.dart';

String? _variation(GameMode mode) => switch (mode) {
  GameMode.fastRanking =>
    '每人 16 张。两人出完后按顺序确定上、中、下游，分别记 +2、0、−2 分。'
        '每局持黑桃 3 者先出，出完的玩家跳过。',
  GameMode.fastFour =>
    '去掉大小王，每人 13 张。对座为队友。每局首手带黑桃 3。'
        '一队两人都出完即结束，按败队剩牌总数计分，败队两人都剩牌时翻倍。'
        '最后一手没人接时，未出完的队友优先领出。',
  GameMode.mahjongFirst => '三人换三张、定缺，只有自摸可胡。首位自摸者获胜，本局立即结算。',
  GameMode.banzi =>
    '三人每人 13 张，余下不发。首局随机首出，续局由上一局下游首出。'
        '上、中、下游的基础分为 +1、0、−1，豆、滚筒和天牌另计。',
  _ => null,
};

Future<void> showRules(BuildContext context, GameMode mode) async {
  final details = await rootBundle.loadString(
    'docs/game-rules/${mode.ruleFile}.md',
  );
  if (!context.mounted) return;
  final variation = _variation(mode);
  await showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(mode.label),
      scrollable: true,
      content: SizedBox(
        width: 680,
        child: SelectableText(
          variation == null ? details : '$variation\n\n$details',
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => _showMusicCredits(context),
          child: const Text('素材来源'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('关闭'),
        ),
      ],
    ),
  );
}

Future<void> _showMusicCredits(BuildContext context) async {
  final credits = await rootBundle.loadString('assets/music/ATTRIBUTION.txt');
  if (!context.mounted) return;
  await showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('牌面与音频素材来源'),
      scrollable: true,
      content: SelectableText(credits),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('关闭'),
        ),
      ],
    ),
  );
}
