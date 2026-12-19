import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../game/mode.dart';

const _landlordRules =
    '三人轮流叫 1 至 3 分，也可以不叫。叫到 3 分直接成为地主，三人都不叫就重新发牌。\n\n'
    '地主先出。跟牌时牌型和张数相同，点数更大。炸弹可压普通牌，王炸最大。两家都不出后，上一手出牌者重新领出。\n\n'
    '支持单张、对子、三张、三带一、三带对、顺子、连对、飞机、四带二、炸弹和王炸。2 和大小王不能参加顺子、连对或飞机的主体。\n\n'
    '任一农民先出完，农民队获胜。炸弹、王炸、春天或反春翻倍。积分在这间房内累计。';

const _fastPlayRules =
    '黑桃 3 的持有者先出，首手必须带黑桃 3。有牌能压就必须出。支持单张、对子、至少五张的顺子、至少两对的连对、三带二、带翅膀的飞机和四张炸弹。'
    '2 不进顺子、连对或飞机主体。带牌可以是散牌或对子，最后一手允许少带或不带。';

const _mahjongPlayRules =
    '使用万、筒、条共 108 张牌。开局定缺，优先打完所缺花色。可碰、杠，不可吃。支持基本胡、碰碰胡、七对和清一色，'
    '底分分别为基本胡 1 分、碰碰胡 2 分、七对 4 分，清一色再乘 4。自摸每家多付 1 分。'
    '点杠由出牌者付 2 分，暗杠每家付 2 分，补杠每家付 1 分。';

String _rules(GameMode mode) => switch (mode) {
  GameMode.landlord => _landlordRules,
  GameMode.fastThree =>
    '每人 16 张。牌组去掉大小王、方块 A 和除黑桃外的三张 2。\n\n'
        '$_fastPlayRules\n\n'
        '两人出完后确定上游、中游、下游，本局分别记 +2、0、−2 分。出完的玩家跳过，若其末手没人接，由下一个还有牌的玩家领出。',
  GameMode.fastFour =>
    '每人 13 张，去掉大小王。对座为队友，1、3 座为甲队，2、4 座为乙队。\n\n'
        '$_fastPlayRules\n\n'
        '一队两人都出完即获胜。按败队两人剩牌总数结算，败队两人都剩牌算双关，分数乘 2。'
        '胜队每人加该分，败队每人扣同样分数。最后一手无人接时，未出完的队友优先接风。',
  GameMode.mahjongThree =>
    '$_mahjongPlayRules\n\n'
        '首位自摸者获胜。弃牌可碰、杠，胡牌只能靠自摸。牌摸完还无人自摸时流局，结算已经发生的杠分。',
  GameMode.mahjongFour =>
    '$_mahjongPlayRules\n\n'
        '可以自摸或点炮胡，支持一炮多响和抢补杠。胡牌者退场，余下玩家继续，直到三人胡牌或牌墙用尽。'
        '流局时花猪向非花猪各付 8 分，未听者按听牌者最高可胡底分赔付，花猪和未听者退还已收杠分。',
};

Future<void> showRules(BuildContext context, GameMode mode) => showDialog<void>(
  context: context,
  builder: (context) => AlertDialog(
    title: Text(mode.label),
    scrollable: true,
    content: Text(_rules(mode)),
    actions: [
      TextButton(
        onPressed: () => _showMusicCredits(context),
        child: const Text('音乐来源'),
      ),
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('关闭'),
      ),
    ],
  ),
);

Future<void> _showMusicCredits(BuildContext context) async {
  final credits = await rootBundle.loadString('assets/music/ATTRIBUTION.txt');
  if (!context.mounted) return;
  await showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('背景音乐授权'),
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
