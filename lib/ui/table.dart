import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../game/cards.dart';
import '../game/mahjong_view.dart';
import '../game/mode.dart';
import '../room/view.dart';
import 'board_table.dart';
import 'card_table.dart';
import 'comparison_table.dart';
import 'design.dart';
import 'mahjong_table.dart';
import 'rules.dart';
import 'sanguosha_table.dart';
import 'table_effects.dart';

typedef SendMahjongAction = void Function(MahjongAction action, [int? value]);

class TablePage extends StatefulWidget {
  const TablePage({
    super.key,
    required this.view,
    required this.connected,
    required this.onBid,
    required this.onPlay,
    required this.onReset,
    this.onMahjong,
    this.onExchange,
    this.onAction,
    this.onChat,
    this.onCall,
    this.inCall = false,
    this.unread = false,
    this.onLeave,
    this.onToggleFullscreen,
    this.onToggleMusic,
    this.fullscreen = false,
    this.musicOn = true,
  });

  final RoomView view;
  final bool connected;
  final ValueChanged<int> onBid;
  final ValueChanged<List<int>> onPlay;
  final VoidCallback onReset;
  final SendMahjongAction? onMahjong;
  final ValueChanged<List<int>>? onExchange;
  final void Function(String, Map<String, dynamic>)? onAction;
  final VoidCallback? onChat;
  final VoidCallback? onCall;
  final bool inCall;
  final bool unread;
  final VoidCallback? onLeave;
  final VoidCallback? onToggleFullscreen;
  final VoidCallback? onToggleMusic;
  final bool fullscreen;
  final bool musicOn;

  @override
  State<TablePage> createState() => _TablePageState();
}

class _TablePageState extends State<TablePage> {
  final _cards = <int>{};
  int? _tile;
  final _exchange = <int>{};
  int? _dealingVersion;

  bool get _hasDedicatedTable =>
      view.mode.isBoard ||
      view.mode.isComparison ||
      view.mode == GameMode.sanguosha;
  String? get _climbingStage => view.gameData?['stage'] as String?;

  @override
  void initState() {
    super.initState();
    if (view.effect == 'deal') _dealingVersion = view.turnVersion;
  }

  RoomView get view => widget.view;
  MahjongView get _mahjong => view.mahjong!;
  bool get _canAct => widget.connected && view.active && !view.paused;

  @override
  void didUpdateWidget(TablePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    final old = oldWidget.view;
    if (view.turnVersion != old.turnVersion) {
      _dealingVersion = view.effect == 'deal' ? view.turnVersion : null;
    }
    if (old.dealNumber != view.dealNumber ||
        old.roundNumber != view.roundNumber ||
        old.turnVersion != view.turnVersion) {
      _cards.clear();
      _tile = null;
      _exchange.clear();
    }
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      final compact = bounds.maxHeight < 435;
      final title = bounds.maxWidth < 380 ? view.mode.title : view.mode.label;
      return Center(
        child: Container(
          constraints: const BoxConstraints(maxWidth: 1280),
          padding: EdgeInsets.fromLTRB(
            compact ? 9 : 15,
            compact ? 1 : 6,
            compact ? 9 : 15,
            compact ? 5 : 12,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '$title  ·  第 ${view.roundNumber} 局',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: compact ? 15 : 19,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  if (widget.onToggleMusic != null)
                    IconButton(
                      tooltip: widget.musicOn ? '关闭音乐' : '开启音乐',
                      onPressed: widget.onToggleMusic,
                      icon: Icon(
                        widget.musicOn
                            ? Icons.music_note_rounded
                            : Icons.music_off_rounded,
                      ),
                    ),
                  if (widget.onChat != null)
                    IconButton(
                      tooltip: '房间聊天',
                      onPressed: widget.onChat,
                      icon: Badge(
                        isLabelVisible: widget.unread,
                        child: const Icon(Icons.chat_bubble_outline_rounded),
                      ),
                    ),
                  if (widget.onCall != null)
                    IconButton(
                      tooltip: '语音和视频通话',
                      onPressed: widget.onCall,
                      color: widget.inCall ? lime : null,
                      icon: const Icon(Icons.call_outlined),
                    ),
                  if (view.isHost &&
                      widget.connected &&
                      _hasDedicatedTable &&
                      (view.phase == TablePhase.finished ||
                          view.missingRequiredPlayer))
                    IconButton(
                      tooltip: '返回房间',
                      onPressed: view.active ? _confirmReset : widget.onReset,
                      icon: const Icon(Icons.replay_rounded),
                    ),
                  IconButton(
                    tooltip: '游戏规则',
                    onPressed: () => showRules(context, view.mode),
                    icon: const Icon(Icons.help_outline_rounded),
                  ),
                  if (widget.onToggleFullscreen != null)
                    IconButton(
                      tooltip: widget.fullscreen ? '退出全屏' : '全屏',
                      onPressed: widget.onToggleFullscreen,
                      icon: Icon(
                        widget.fullscreen
                            ? Icons.fullscreen_exit_rounded
                            : Icons.fullscreen_rounded,
                      ),
                    ),
                  if (widget.onLeave != null)
                    IconButton(
                      tooltip: '离开房间',
                      onPressed: widget.onLeave,
                      icon: const Icon(Icons.logout_rounded),
                    ),
                ],
              ),
              if (_hasDedicatedTable)
                Expanded(child: _dedicatedTable())
              else if (view.phase == TablePhase.finished)
                Expanded(child: _results(compact))
              else ...[
                Row(
                  children: [
                    for (var offset = 1; offset <= view.seats.length; offset++)
                      Expanded(
                        child: Padding(
                          padding: EdgeInsets.only(left: offset == 1 ? 0 : 4),
                          child: _Player(
                            view: view,
                            seat: (view.localSeat + offset) % view.seats.length,
                            compact: compact,
                          ),
                        ),
                      ),
                  ],
                ),
                SizedBox(height: compact ? 4 : 8),
                Expanded(
                  child: Container(
                    decoration: BoxDecoration(
                      gradient: const RadialGradient(
                        radius: 1.2,
                        colors: [Color(0xFF315B46), Color(0xFF203A30)],
                      ),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: const Color(0xFF486B55)),
                    ),
                    child: Column(
                      children: [
                        Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: compact ? 3 : 6,
                          ),
                          child: Text(
                            _status,
                            textAlign: TextAlign.center,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: !_canAct ? gold : lime,
                              fontWeight: FontWeight.w700,
                              fontSize: compact ? 13 : 15,
                            ),
                          ),
                        ),
                        Expanded(
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              if (view.mode.isMahjong)
                                MahjongCenter(view: view)
                              else
                                CardCenter(view: view),
                              if (_dealingVersion != null)
                                DealAnimation(
                                  key: ValueKey(_dealingVersion),
                                  mahjong: view.mode.isMahjong,
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 3),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: SizedBox(height: 44, child: _actions()),
                ),
                SizedBox(
                  height: compact
                      ? (bounds.maxHeight * .26).clamp(45.0, 93.0)
                      : math.min(172, bounds.maxHeight * .27),
                  child: view.mode.isMahjong
                      ? MahjongHand(
                          view: view,
                          compact: compact,
                          selected: _tile,
                          exchanging: _exchange,
                          onTile:
                              _canAct &&
                                  (_mahjong.actions.contains(
                                        MahjongAction.discard,
                                      ) ||
                                      _mahjong.actions.contains(
                                        MahjongAction.exchange,
                                      ))
                              ? _chooseTile
                              : null,
                        )
                      : CardHand(
                          cards: view.hand,
                          selected: _cards,
                          compact: compact,
                          onCard:
                              _canAct &&
                                  view.myTurn &&
                                  view.phase == TablePhase.playing
                              ? (card) => setState(() {
                                  if (!_cards.add(card)) _cards.remove(card);
                                })
                              : null,
                        ),
                ),
              ],
            ],
          ),
        ),
      );
    },
  );

  Widget _dedicatedTable() {
    void act(String action, Map<String, dynamic> data) {
      if (_canAct) widget.onAction?.call(action, data);
    }

    final table = switch (view.mode) {
      _ when view.mode.isBoard => BoardTable(view: view, onAction: act),
      GameMode.sanguosha => SanguoshaTable(view: view, onAction: act),
      _ => ComparisonTable(view: view, onAction: act),
    };
    return Column(
      children: [
        if (!widget.connected || view.paused)
          Text(_status, style: const TextStyle(color: gold, fontSize: 13)),
        Expanded(
          child: IgnorePointer(
            ignoring: !widget.connected,
            child: Stack(
              fit: StackFit.expand,
              children: [
                table,
                if (_dealingVersion != null)
                  DealAnimation(key: ValueKey(_dealingVersion), mahjong: false),
              ],
            ),
          ),
        ),
      ],
    );
  }

  void _chooseTile(int tile) {
    setState(() {
      if (_mahjong.stage != MahjongStage.exchange) {
        _tile = _tile == tile ? null : tile;
        return;
      }
      if (_exchange.remove(tile)) return;
      if (_exchange.length < 3 &&
          (_exchange.isEmpty || tileSuit(_exchange.first) == tileSuit(tile))) {
        _exchange.add(tile);
      }
    });
  }

  Widget _climbingActions(bool canPlay) {
    final stage = _climbingStage;
    if (stage == 'bid' || stage == 'counter') {
      return _buttons([
        OutlinedButton(
          onPressed: canPlay
              ? () => widget.onAction?.call(stage!, {'yes': false})
              : null,
          child: Text(stage == 'bid' ? '不包' : '不反包'),
        ),
        FilledButton(
          onPressed: canPlay
              ? () => widget.onAction?.call(stage!, {'yes': true})
              : null,
          child: Text(stage == 'bid' ? '包牌' : '反包'),
        ),
      ]);
    }
    if (stage != 'playing') {
      final label = switch (stage) {
        'partner' => '叫搭档牌',
        'tribute' => '选择进贡牌',
        'return' => '选择还贡牌',
        'chooseTribute' => '选择贡牌',
        _ => '等待其他玩家',
      };
      final choices =
          (view.gameData?['choices'] as List?)?.cast<int>() ?? const [];
      return _buttons([
        FilledButton(
          onPressed: canPlay && choices.isNotEmpty
              ? () => _chooseClimbingCard(stage!, label, choices)
              : null,
          child: Text(label),
        ),
      ]);
    }
    return _buttons([
      OutlinedButton(
        onPressed: canPlay && view.lastCombination != null
            ? () => widget.onPlay([])
            : null,
        child: const Text('不出'),
      ),
      FilledButton(
        onPressed: canPlay && _cards.isNotEmpty ? _playClimbing : null,
        child: const Text('出牌'),
      ),
    ]);
  }

  Future<void> _chooseClimbingCard(
    String action,
    String title,
    List<int> cards,
  ) async {
    final version = view.turnVersion;
    final result = await showDialog<int>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        scrollable: true,
        content: SizedBox(
          width: 440,
          child: Wrap(
            spacing: 7,
            runSpacing: 7,
            children: [
              for (final card in cards)
                CardFace(
                  card: card,
                  width: 46,
                  onPressed: () => Navigator.pop(context, card),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('取消'),
          ),
        ],
      ),
    );
    if (mounted && result != null && view.turnVersion == version && _canAct) {
      widget.onAction?.call(action, {'card': result});
    }
  }

  Future<void> _playClimbing() async {
    final cards = _cards.toList()..sort();
    final wild = ((view.gameData?['wildcards'] as List?)?.cast<int>() ?? [])
        .where(_cards.contains)
        .toList();
    if (wild.isEmpty) {
      widget.onPlay(cards);
      return;
    }
    final version = view.turnVersion;
    final meanings = {for (final card in wild) card: card % 54};
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          scrollable: true,
          title: const Text('声明逢人配'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final (index, card) in wild.indexed)
                Row(
                  children: [
                    Text('第 ${index + 1} 张  '),
                    DropdownButton<int>(
                      value: meanings[card]! ~/ 4,
                      items: [
                        for (var rank = 0; rank < 13; rank++)
                          DropdownMenuItem(
                            value: rank,
                            child: Text(cardRankLabel(rank * 4)),
                          ),
                      ],
                      onChanged: (rank) => update(
                        () => meanings[card] = rank! * 4 + meanings[card]! % 4,
                      ),
                    ),
                    const SizedBox(width: 12),
                    DropdownButton<int>(
                      value: meanings[card]! % 4,
                      items: [
                        for (var suit = 0; suit < 4; suit++)
                          DropdownMenuItem(
                            value: suit,
                            child: Text(cardSuit(suit)),
                          ),
                      ],
                      onChanged: (suit) => update(
                        () => meanings[card] = meanings[card]! ~/ 4 * 4 + suit!,
                      ),
                    ),
                  ],
                ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('出牌'),
            ),
          ],
        ),
      ),
    );
    if (mounted &&
        confirmed == true &&
        _canAct &&
        view.turnVersion == version) {
      widget.onAction?.call('play', {
        'cards': cards,
        'wildcards': {
          for (final entry in meanings.entries) '${entry.key}': entry.value,
        },
      });
    }
  }

  String get _status {
    if (!widget.connected) return '正在重新连接房主';
    if (view.hostPaused) return '房主切到了后台，牌局暂停';
    if (view.paused) return '有玩家掉线，牌局暂停';
    if (view.mode.isClimbing) {
      final other = view.seats[view.turn!]?.nickname;
      final stage = switch (_climbingStage) {
        'bid' => '包牌',
        'counter' => '反包',
        'partner' => '叫搭档',
        'tribute' => '进贡',
        'return' => '还贡',
        'chooseTribute' => '选贡牌',
        _ => null,
      };
      if (stage != null) return view.myTurn ? '轮到你$stage' : '等待 $other $stage';
      if (view.mode == GameMode.guandan) {
        final level = view.gameData?['level'] as int? ?? 2;
        return '打 ${_rankName(level)} · ${cardTableStatus(view)}';
      }
    }
    return view.mode.isMahjong
        ? mahjongTableStatus(view)
        : cardTableStatus(view);
  }

  Widget _actions() {
    if (widget.connected && view.isHost && view.missingRequiredPlayer) {
      return _buttons([
        OutlinedButton(
          onPressed: _confirmReset,
          child: const Text('结束本局并返回准备大厅'),
        ),
      ]);
    }
    if (view.mode.isMahjong) return _mahjongActions();
    final canPlay = _canAct && view.myTurn;
    if (view.mode.isClimbing) {
      return _climbingActions(canPlay);
    }
    if (view.phase == TablePhase.bidding) {
      return _buttons([
        OutlinedButton(
          onPressed: canPlay ? () => widget.onBid(0) : null,
          child: const Text('不叫'),
        ),
        for (var bid = 1; bid <= 3; bid++)
          FilledButton.tonal(
            onPressed: canPlay && view.highBid < bid
                ? () => widget.onBid(bid)
                : null,
            child: Text('$bid 分'),
          ),
      ]);
    }
    final canPass =
        canPlay &&
        view.lastCombination != null &&
        (!view.mode.isFast || tableCardHint(view).isEmpty);
    return _buttons([
      OutlinedButton(
        onPressed: canPass ? () => widget.onPlay([]) : null,
        child: const Text('不出'),
      ),
      OutlinedButton(
        onPressed: canPlay ? _suggest : null,
        child: const Text('提示'),
      ),
      FilledButton(
        onPressed: canPlay && _cards.isNotEmpty
            ? () => widget.onPlay(_cards.toList())
            : null,
        child: const Text('出牌'),
      ),
    ]);
  }

  Widget _mahjongActions() {
    final actions = _mahjong.actions;
    void send(MahjongAction action, [int? value]) =>
        widget.onMahjong?.call(action, value);
    bool can(MahjongAction action) => _canAct && actions.contains(action);
    return switch (_mahjong.stage) {
      MahjongStage.exchange => _buttons([
        FilledButton.tonal(
          onPressed: can(MahjongAction.exchange) && _exchange.length == 3
              ? () => widget.onExchange?.call(_exchange.toList())
              : null,
          child: Text(
            actions.contains(MahjongAction.exchange)
                ? '交换三张（${_exchange.length}/3）'
                : '等待其他玩家换牌',
          ),
        ),
      ]),
      MahjongStage.selectSuit => _buttons([
        for (final suit in TileSuit.values)
          FilledButton.tonal(
            onPressed: can(MahjongAction.selectSuit)
                ? () => send(MahjongAction.selectSuit, suit.index)
                : null,
            child: Text('缺${suit.label}'),
          ),
      ]),
      MahjongStage.claim => _buttons([
        OutlinedButton(
          onPressed: can(MahjongAction.pass)
              ? () => send(MahjongAction.pass)
              : null,
          child: const Text('过'),
        ),
        if (actions.contains(MahjongAction.peng))
          FilledButton.tonal(
            onPressed: can(MahjongAction.peng)
                ? () => send(MahjongAction.peng)
                : null,
            child: const Text('碰'),
          ),
        if (actions.contains(MahjongAction.gang))
          FilledButton.tonal(
            onPressed: can(MahjongAction.gang)
                ? () => send(MahjongAction.gang)
                : null,
            child: const Text('杠'),
          ),
        if (actions.contains(MahjongAction.hu))
          FilledButton(
            onPressed: can(MahjongAction.hu)
                ? () => send(MahjongAction.hu)
                : null,
            child: Text(_mahjong.robbingGang ? '抢杠胡' : '胡'),
          ),
      ]),
      MahjongStage.discard => _buttons([
        if (actions.contains(MahjongAction.gang))
          FilledButton.tonal(
            onPressed: can(MahjongAction.gang) ? _pickGang : null,
            child: const Text('杠'),
          ),
        if (actions.contains(MahjongAction.hu))
          FilledButton(
            onPressed: can(MahjongAction.hu)
                ? () => send(MahjongAction.hu)
                : null,
            child: const Text('自摸'),
          ),
        FilledButton.tonal(
          onPressed: can(MahjongAction.discard) && _tile != null
              ? () => send(MahjongAction.discard, _tile)
              : null,
          child: const Text('打出'),
        ),
      ]),
    };
  }

  Widget _buttons(List<Widget> children) => Center(
    child: FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) const SizedBox(width: 6),
            children[i],
          ],
        ],
      ),
    ),
  );

  void _suggest() {
    final hint = tableCardHint(view);
    if (hint.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('没有能压过的牌，可以选择不出。')));
    }
    setState(
      () => _cards
        ..clear()
        ..addAll(hint),
    );
  }

  Future<void> _pickGang() async {
    final tiles = _mahjong.gangTiles;
    final version = view.turnVersion;
    final kind = tiles.length == 1
        ? tiles.single
        : await showDialog<int>(
            context: context,
            builder: (context) => SimpleDialog(
              title: const Text('选择要杠的牌'),
              children: [
                for (final kind in tiles)
                  SimpleDialogOption(
                    onPressed: () => Navigator.pop(context, kind),
                    child: Text(TileSuit.labelFor(kind)),
                  ),
              ],
            ),
          );
    if (mounted && kind != null && _canAct && view.turnVersion == version) {
      widget.onMahjong?.call(MahjongAction.gang, kind);
    }
  }

  Future<void> _confirmReset() async {
    final accepted = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('结束本局？'),
        content: const Text('本局不计分，在线玩家会回到准备大厅。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('继续等待'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('结束本局'),
          ),
        ],
      ),
    );
    if (mounted && accepted == true) widget.onReset();
  }

  String get _resultTitle => switch (view.mode) {
    GameMode.landlord => view.winner == view.landlord ? '地主获胜' : '农民获胜',
    GameMode.fastRanking => '上游 · ${view.seats[view.winner!]?.nickname}',
    GameMode.fastFour => '${view.winningTeam == 0 ? '甲队' : '乙队'}获胜',
    GameMode.mahjongFirst || GameMode.guangdong =>
      view.winner == null ? '流局' : '${view.seats[view.winner!]?.nickname}获胜',
    GameMode.mahjongThree ||
    GameMode.mahjongFour => _mahjong.wins.isEmpty ? '流局' : '血战结算',
    _ =>
      view.winner == null ? '本局结算' : '${view.seats[view.winner!]?.nickname}获胜',
  };

  String get _resultDetail => switch (view.mode) {
    GameMode.landlord =>
      '底分 ${view.highBid} × ${view.multiplier}${view.spring ? (view.winner == view.landlord ? ' · 春天' : ' · 反春') : ''}',
    GameMode.fastThree => '按剩牌张数计分',
    GameMode.fastRanking => '按出完顺序排名',
    GameMode.fastFour =>
      '败队剩 ${view.counts.fold(0, (sum, count) => sum + count)} 张${view.doubleShutout ? ' · 双关 ×2' : ''}',
    _ when view.mode.isMahjong => '余牌 ${_mahjong.wallCount} 张',
    _ => (view.gameData?['contract'] as String?) ?? view.mode.variant,
  };

  Widget _results(bool compact) => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 780),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              _resultTitle,
              style: TextStyle(
                color: lime,
                fontSize: compact ? 22 : 32,
                fontWeight: FontWeight.w800,
              ),
            ),
            Text(_resultDetail, style: const TextStyle(color: muted)),
            SizedBox(height: compact ? 6 : 12),
            for (var seat = 0; seat < view.seats.length; seat++)
              SizedBox(
                width: 302,
                height: compact ? 28 : 42,
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${view.seats[seat]!.nickname}${seat == view.localSeat ? '（你）' : ''}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Text(
                      '${_resultRole(seat)} · 累计 ${_score(view.seats[seat]!.score)}',
                      style: const TextStyle(color: muted, fontSize: 12),
                    ),
                    SizedBox(
                      width: 48,
                      child: Text(
                        _score(view.roundScores[seat]),
                        textAlign: TextAlign.right,
                        style: TextStyle(
                          color: view.roundScores[seat] < 0 ? danger : lime,
                          fontWeight: FontWeight.w800,
                          fontSize: 16,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            SizedBox(height: compact ? 5 : 12),
            if (view.isHost)
              FilledButton(
                onPressed: widget.connected ? widget.onReset : null,
                child: const Text('再来一局'),
              )
            else
              const Text('等待房主开启下一局', style: TextStyle(color: muted)),
          ],
        ),
      ),
    ),
  );

  String _resultRole(int seat) {
    switch (view.mode) {
      case GameMode.landlord:
        return seat == view.landlord ? '地主' : '农民';
      case GameMode.fastThree:
        return seat == view.winner ? '先出完' : '余 ${view.counts[seat]} 张';
      case GameMode.fastRanking:
        final rank = view.finishOrder.indexOf(seat);
        return rank < 0 ? '待排名' : ['上游', '中游', '下游'][rank];
      case GameMode.fastFour:
        return '${fastTeamName(seat)} · 余 ${view.counts[seat]}';
      case _ when view.mode.isMahjong:
        final win = _mahjong.wins.where((win) => win.seat == seat).firstOrNull;
        return win == null ? '未胡' : (win.from == null ? '自摸' : '胡牌');
      default:
        final rank = view.finishOrder.indexOf(seat);
        return rank < 0 ? '余 ${view.counts[seat]} 张' : '第 ${rank + 1} 名';
    }
  }
}

String _rankName(int rank) => rank == 2 ? '2' : cardRankLabel((rank - 3) * 4);

String _score(int score) => score > 0 ? '+$score' : '$score';

class _Player extends StatelessWidget {
  const _Player({
    required this.view,
    required this.seat,
    required this.compact,
  });
  final RoomView view;
  final int seat;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final player = view.seats[seat]!;
    final local = view.localSeat == seat;
    final isMahjongTurn = view.mahjong?.stage == MahjongStage.discard;
    final active =
        view.active &&
        !view.paused &&
        seat == view.turn &&
        (!view.mode.isMahjong || isMahjongTurn);
    final color = active ? lime : muted;
    final role = switch (view.mode) {
      GameMode.landlord =>
        view.landlord == null
            ? ''
            : seat == view.landlord
            ? '地主 · '
            : '农民 · ',
      GameMode.fastFour => '${fastTeamName(seat)} · ',
      _ when view.mode.isMahjong => switch (view.mahjong!.suits[seat]) {
        final suit? => '缺${suit.label} · ',
        _ => '',
      },
      _ => '',
    };
    final bid = view.bids[seat];
    final state = !player.connected
        ? '离线'
        : view.retired(seat)
        ? (view.mode.isMahjong ? '已胡' : '已出完')
        : view.trickPasses.contains(seat)
        ? '不出'
        : view.phase == TablePhase.bidding && bid != null
        ? (bid == 0 ? '不叫' : '$bid 分')
        : '$role${view.counts[seat]} 张';
    return Tooltip(
      message: '${player.nickname} · 累计 ${_score(player.score)}',
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: 6, vertical: compact ? 3 : 7),
        decoration: BoxDecoration(
          color: surfaceRaised,
          border: Border.all(color: active ? lime : line),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${player.nickname}${local ? '（你）' : ''}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
            ),
            Text(
              '$state  ·  ${_score(player.score)}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11, color: color),
            ),
          ],
        ),
      ),
    );
  }
}
