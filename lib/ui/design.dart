import 'dart:math' as math;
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
    final value = card;
    final red = value != null && cardIsRed(value);
    final joker = value != null && value >= smallJoker;
    final mark = value == null
        ? ''
        : joker
        ? (value == bigJoker ? '★' : '✦')
        : cardSuit(value);
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(width * .15),
      side: BorderSide(
        width: selected ? 2 : 1,
        color: selected
            ? gold
            : value == null
            ? const Color(0xFF598472)
            : const Color(0xFFCFC7A9),
      ),
    );
    final color = red ? const Color(0xFF9F372B) : const Color(0xFF18342A);
    final face = SizedBox(
      width: width,
      height: width * 1.37,
      child: Material(
        color: value == null
            ? const Color(0xFF254A3B)
            : const Color(0xFFFFF8E6),
        shape: shape,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (value == null) ...[
                Positioned.fill(child: CustomPaint(painter: const _CardBack())),
                Center(
                  child: Icon(
                    Icons.hub_rounded,
                    size: width * .42,
                    color: lime,
                  ),
                ),
              ] else ...[
                Positioned(
                  top: width * .075,
                  left: width * .10,
                  child: Text(
                    edgeIndex && joker
                        ? (value == bigJoker ? '大' : '小')
                        : cardRankLabel(value),
                    style: TextStyle(
                      color: color,
                      fontSize:
                          width *
                          (edgeIndex
                              ? .29
                              : joker
                              ? .27
                              : .34),
                      fontWeight: FontWeight.w800,
                      height: 1.15,
                    ),
                  ),
                ),
                if (edgeIndex)
                  Positioned(
                    left: width * .10,
                    top: width * .41,
                    child: Text(
                      mark,
                      style: TextStyle(
                        color: color,
                        fontSize: width * .29,
                        height: 1,
                      ),
                    ),
                  ),
                Align(
                  alignment: Alignment(0, edgeIndex ? .67 : .34),
                  child: Text(
                    mark,
                    style: TextStyle(
                      color: color,
                      fontSize: width * .62,
                      height: 1,
                    ),
                  ),
                ),
              ],
            ],
          ),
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

class _CardBack extends CustomPainter {
  const _CardBack();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFF54806D)
      ..strokeWidth = .7;
    for (var offset = -size.height; offset < size.width; offset += 8) {
      canvas.drawLine(
        Offset(offset, 0),
        Offset(offset + size.height, size.height),
        paint,
      );
    }
    final rect =
        Offset(size.width * .09, size.width * .09) &
        Size(size.width * .82, size.height - size.width * .18);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        rect,
        Radius.circular(math.max(3, size.width * .09)),
      ),
      paint..style = PaintingStyle.stroke,
    );
  }

  @override
  bool shouldRepaint(covariant _CardBack oldDelegate) => false;
}
