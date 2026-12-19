import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/material.dart';

import '../game/cards.dart';

const backdrop = Color(0xFF101916);
const surface = Color(0xFF18241F);
const surfaceRaised = Color(0xFF20312A);
const line = Color(0xFF304239);
const ink = Color(0xFFF5F6EB);
const muted = Color(0xFFAFBDB2);
const lime = Color(0xFFD9EEA1);
const gold = Color(0xFFF7CE84);
const danger = Color(0xFFF1A499);

ThemeData appTheme() {
  final rounded = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(13),
  );
  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    fontFamily: 'Geist',
    fontFamilyFallback: const [
      'Noto Sans CJK SC',
      'PingFang SC',
      'Microsoft YaHei UI',
    ],
    scaffoldBackgroundColor: backdrop,
    colorScheme: const ColorScheme.dark(
      primary: lime,
      onPrimary: backdrop,
      secondary: gold,
      surface: surface,
      onSurface: ink,
      onSurfaceVariant: muted,
      outline: line,
      error: danger,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(48, 46),
        padding: const EdgeInsets.symmetric(horizontal: 19, vertical: 12),
        shape: rounded,
        textStyle: const TextStyle(fontWeight: FontWeight.w700),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(48, 46),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        foregroundColor: ink,
        shape: rounded,
        side: const BorderSide(color: line),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: backdrop,
      hintStyle: const TextStyle(color: muted),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(11),
        borderSide: const BorderSide(color: line),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(11),
        borderSide: const BorderSide(color: lime),
      ),
    ),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
  );
}

class LanToolScrollBehavior extends MaterialScrollBehavior {
  const LanToolScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => {
    ...super.dragDevices,
    PointerDeviceKind.mouse,
  };
}

class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.size = 39});
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: lime,
      borderRadius: BorderRadius.circular(size * .30),
    ),
    child: Icon(Icons.hub_outlined, color: backdrop, size: size * .57),
  );
}

class AppHeader extends StatelessWidget {
  const AppHeader({super.key, this.connected, this.onLeave});
  final bool? connected;
  final VoidCallback? onLeave;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      border: Border(bottom: BorderSide(color: line)),
    ),
    child: Center(
      heightFactor: 1,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1152),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 16),
          child: Row(
            children: [
              const BrandMark(),
              const SizedBox(width: 11),
              const Expanded(
                child: Text(
                  'LANtool',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -.8,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              StatusPill(
                label: switch (connected) {
                  true => '房间已连接',
                  false => '连接中断',
                  null => '局域网联机',
                },
                color: connected == false ? gold : lime,
                icon: Icons.wifi_rounded,
              ),
              if (onLeave != null) ...[
                const SizedBox(width: 4),
                IconButton(
                  tooltip: '离开房间',
                  onPressed: onLeave,
                  icon: const Icon(Icons.logout_rounded, size: 20),
                ),
              ],
            ],
          ),
        ),
      ),
    ),
  );
}

class StatusPill extends StatelessWidget {
  const StatusPill({
    super.key,
    required this.label,
    this.color = muted,
    this.icon,
  });
  final String label;
  final Color color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    decoration: BoxDecoration(
      color: color.withValues(alpha: .09),
      borderRadius: BorderRadius.circular(30),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon case final icon?) ...[
          Icon(icon, color: color, size: 14),
          const SizedBox(width: 5),
        ],
        Text(
          label,
          style: TextStyle(
            color: color,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    ),
  );
}

class Panel extends StatelessWidget {
  const Panel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(21),
  });
  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => Container(
    padding: padding,
    decoration: BoxDecoration(
      color: surface,
      border: Border.all(color: line),
      borderRadius: BorderRadius.circular(19),
    ),
    child: child,
  );
}

class PanelHeading extends StatelessWidget {
  const PanelHeading(this.title, {super.key, this.icon, this.trailing});
  final String title;
  final IconData? icon;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      if (icon case final icon?) ...[
        Icon(icon, color: lime, size: 20),
        const SizedBox(width: 9),
      ],
      Expanded(
        child: Text(
          title,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
        ),
      ),
      ?trailing,
    ],
  );
}

class CardFace extends StatelessWidget {
  const CardFace({
    super.key,
    this.card,
    required this.width,
    this.selected = false,
    this.edgeIndex = false,
    this.onPressed,
  });

  final int? card;
  final double width;
  final bool selected;
  final bool edgeIndex;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final value = card == null ? null : card! % 54;
    final mark = value == null ? '' : cardSuit(value);
    final color = value != null && cardIsRed(value)
        ? const Color(0xFFAF2927)
        : const Color(0xFF262623);
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(width * .12),
      side: BorderSide(
        width: selected ? 2 : .8,
        color: selected ? gold : const Color(0xFFC7BFA9),
      ),
    );
    final face = SizedBox(
      width: width,
      height: width * 1.37,
      child: Material(
        color: const Color(0xFFFDFBF3),
        shape: shape,
        clipBehavior: Clip.antiAlias,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Image.asset(
              value == null
                  ? 'assets/cards/back.png'
                  : 'assets/cards/$value.png',
              fit: BoxFit.fill,
              excludeFromSemantics: true,
              filterQuality: FilterQuality.medium,
            ),
            if (value != null && edgeIndex)
              Positioned(
                left: width * .042,
                top: width * .043,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: const Color(0xFFFDFBF3),
                    borderRadius: BorderRadius.circular(width * .035),
                  ),
                  child: SizedBox(
                    width: width * .33,
                    height: width * .63,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        value == smallJoker
                            ? '小'
                            : value == bigJoker
                            ? '大'
                            : '${cardRankLabel(value)}\n$mark',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: color,
                          fontSize: width * .28,
                          fontWeight: FontWeight.w800,
                          height: 1.04,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            Material(
              type: MaterialType.transparency,
              child: InkWell(onTap: onPressed),
            ),
          ],
        ),
      ),
    );
    return Semantics(
      label: value == null ? '牌背' : '${cardRankLabel(value)}$mark',
      selected: onPressed == null ? null : selected,
      button: onPressed == null ? null : true,
      excludeSemantics: onPressed == null,
      child: face,
    );
  }
}
