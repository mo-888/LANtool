import 'package:flutter/material.dart';

import '../game/mode.dart';
import 'design.dart';
import 'rules.dart';

IconData gameCategoryIcon(GameCategory category) => switch (category) {
  GameCategory.cards => Icons.style_outlined,
  GameCategory.mahjong => Icons.grid_view_rounded,
  GameCategory.board => Icons.apps_rounded,
  GameCategory.tabletop => Icons.groups_outlined,
};

Future<(GameMode, int)?> pickGame(BuildContext context, int online) =>
    showDialog<(GameMode, int)>(
      context: context,
      builder: (_) => _GamePicker(online: online),
    );

class _GamePicker extends StatefulWidget {
  const _GamePicker({required this.online});
  final int online;

  @override
  State<_GamePicker> createState() => _GamePickerState();
}

class _GamePickerState extends State<_GamePicker> {
  GameCategory _category = GameCategory.cards;
  String? _title;
  GameMode? _mode;
  int? _players;

  @override
  Widget build(BuildContext context) {
    final categoryModes = GameMode.values.where(
      (mode) => mode.category == _category,
    );
    final titles = categoryModes.map((mode) => mode.title).toSet();
    final variants = categoryModes.where((mode) => mode.title == _title);
    final mode = _mode;
    final players = _players;
    return AlertDialog(
      title: const Text('选择游戏'),
      scrollable: true,
      content: SizedBox(
        width: 540,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '房间当前 ${widget.online} 人在线',
              style: const TextStyle(color: muted),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 7,
              runSpacing: 5,
              children: [
                for (final category in GameCategory.values)
                  ChoiceChip(
                    label: Text(category.label),
                    avatar: Icon(gameCategoryIcon(category), size: 16),
                    selected: _category == category,
                    onSelected: (_) => setState(() {
                      _category = category;
                      _title = null;
                      _mode = null;
                      _players = null;
                    }),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 7,
              runSpacing: 5,
              children: [
                for (final title in titles)
                  ChoiceChip(
                    label: Text(title),
                    selected: _title == title,
                    onSelected: (_) => setState(() {
                      _title = title;
                      final options = categoryModes.where(
                        (mode) => mode.title == title,
                      );
                      _select(
                        options.firstWhere(
                          (mode) => mode.supports(widget.online),
                          orElse: () => options.first,
                        ),
                      );
                    }),
                  ),
              ],
            ),
            if (mode != null) ...[
              const Divider(height: 26),
              for (final option in variants)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text(option.variant),
                  subtitle: Text(option.playerLabel),
                  leading: Icon(
                    option == mode
                        ? Icons.radio_button_checked
                        : Icons.radio_button_off,
                    size: 19,
                    color: option == mode ? lime : muted,
                  ),
                  trailing: IconButton(
                    tooltip: '查看${option.variant}规则',
                    onPressed: () => showRules(context, option),
                    icon: const Icon(Icons.help_outline, size: 20),
                  ),
                  onTap: () => setState(() => _select(option)),
                ),
              if (mode.minSeats < mode.seats)
                Wrap(
                  spacing: 6,
                  children: [
                    for (
                      var count = mode.minSeats;
                      count <= mode.seats;
                      count++
                    )
                      ChoiceChip(
                        label: Text('$count 人'),
                        selected: count == players,
                        onSelected: count > widget.online
                            ? null
                            : (_) => setState(() => _players = count),
                      ),
                  ],
                ),
              if (players != null && widget.online < players)
                Text(
                  '还需 ${players - widget.online} 位成员进入房间。',
                  style: const TextStyle(color: gold),
                ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: mode != null && players != null && players <= widget.online
              ? () => Navigator.pop(context, (mode, players))
              : null,
          child: const Text('发送游戏邀请'),
        ),
      ],
    );
  }

  void _select(GameMode mode) {
    _mode = mode;
    _players = widget.online.clamp(mode.minSeats, mode.seats);
  }
}
