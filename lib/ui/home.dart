import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../room/discovery.dart';
import 'design.dart';

class HomePage extends StatelessWidget {
  const HomePage({
    super.key,
    required this.nickname,
    required this.address,
    required this.rooms,
    required this.searching,
    required this.searchUnavailable,
    required this.joining,
    required this.canScan,
    required this.onCreate,
    required this.onJoin,
    required this.onScan,
    required this.onRefresh,
    required this.onNearby,
  });

  final TextEditingController nickname;
  final TextEditingController address;
  final List<NearbyRoom> rooms;
  final bool searching;
  final bool searchUnavailable;
  final bool joining;
  final bool canScan;
  final VoidCallback onCreate;
  final VoidCallback onJoin;
  final VoidCallback onScan;
  final VoidCallback onRefresh;
  final ValueChanged<NearbyRoom> onNearby;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      final wide = bounds.maxWidth >= 850;
      return SingleChildScrollView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: EdgeInsets.fromLTRB(
          wide ? 22 : 16,
          wide ? 28 : 17,
          wide ? 22 : 16,
          26,
        ),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1108),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _Hero(onCreate: joining ? null : onCreate),
                const SizedBox(height: 18),
                if (wide)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(flex: 6, child: _nearby()),
                      const SizedBox(width: 17),
                      Expanded(flex: 5, child: _join()),
                    ],
                  )
                else ...[
                  _join(),
                  const SizedBox(height: 15),
                  _nearby(),
                ],
              ],
            ),
          ),
        ),
      );
    },
  );

  Widget _nearby() => Panel(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PanelHeading(
          '附近房间',
          icon: Icons.radar_outlined,
          trailing: IconButton(
            tooltip: '刷新附近房间',
            onPressed: searching ? null : onRefresh,
            icon: searching
                ? const SizedBox.square(
                    dimension: 17,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.refresh_rounded, size: 21),
          ),
        ),
        const SizedBox(height: 10),
        if (rooms.isEmpty)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 23),
            decoration: BoxDecoration(
              color: backdrop,
              border: Border.all(color: line),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                const Icon(Icons.sensors_rounded, color: muted, size: 24),
                const SizedBox(width: 13),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        searching
                            ? '正在查找房间'
                            : searchUnavailable
                            ? '暂时无法发现房间'
                            : '暂未发现房间',
                        style: const TextStyle(
                          color: ink,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        searchUnavailable ? '你可以用房主提供的地址加入。' : '朋友开房后会出现在这里。',
                        style: const TextStyle(color: muted, fontSize: 13),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        for (final room in rooms)
          ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 8),
            leading: const Icon(Icons.style_outlined, color: lime),
            title: Text(
              '${room.host}的房间',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            subtitle: Text(
              room.invite.address,
              style: const TextStyle(color: muted, fontSize: 12),
            ),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: joining ? null : () => onNearby(room),
          ),
      ],
    ),
  );

  Widget _join() => Panel(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PanelHeading('加入房间', icon: Icons.login_rounded),
        const SizedBox(height: 15),
        TextField(
          controller: nickname,
          maxLength: 16,
          textInputAction: TextInputAction.next,
          decoration: const InputDecoration(
            labelText: '你的昵称',
            counterText: '',
            prefixIcon: Icon(Icons.person_outline_rounded, size: 19),
          ),
        ),
        const SizedBox(height: 11),
        TextField(
          controller: address,
          textInputAction: TextInputAction.go,
          autocorrect: false,
          inputFormatters: [LengthLimitingTextInputFormatter(64)],
          decoration: const InputDecoration(
            labelText: '房间地址',
            hintText: '192.168.1.8:49160',
          ),
          onSubmitted: joining ? null : (_) => onJoin(),
        ),
        const SizedBox(height: 13),
        Row(
          children: [
            Expanded(
              child: FilledButton.tonal(
                onPressed: joining ? null : onJoin,
                child: const Text('加入房间'),
              ),
            ),
            if (canScan) ...[
              const SizedBox(width: 9),
              OutlinedButton.icon(
                onPressed: joining ? null : onScan,
                icon: const Icon(Icons.qr_code_scanner_rounded, size: 17),
                label: const Text('扫码'),
              ),
            ],
          ],
        ),
      ],
    ),
  );
}

class _Hero extends StatelessWidget {
  const _Hero({this.onCreate});
  final VoidCallback? onCreate;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      final compact = bounds.maxWidth < 570;
      return Container(
        constraints: BoxConstraints(minHeight: compact ? 222 : 272),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF1B3027), Color(0xFF254838), Color(0xFF20382D)],
          ),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: const Color(0xFF3B5949)),
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          children: [
            const Positioned.fill(child: CustomPaint(painter: _TableLines())),
            Positioned(
              right: compact ? 12 : 63,
              top: compact ? 35 : 38,
              child: ExcludeSemantics(
                child: _CardFan(size: compact ? 64 : 116),
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(
                compact ? 18 : 34,
                compact ? 23 : 31,
                compact ? 16 : 32,
                compact ? 21 : 30,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const StatusPill(
                    label: '三人牌桌',
                    color: lime,
                    icon: Icons.groups_outlined,
                  ),
                  const SizedBox(height: 11),
                  Text(
                    '斗地主',
                    style: TextStyle(
                      fontSize: compact ? 36 : 56,
                      height: 1.13,
                      fontWeight: FontWeight.w800,
                      color: ink,
                      letterSpacing: -1.8,
                    ),
                  ),
                  const SizedBox(height: 9),
                  SizedBox(
                    width: compact ? (bounds.maxWidth < 320 ? 153 : 178) : null,
                    child: const Text(
                      '连上同一个 Wi-Fi，和朋友开一桌。',
                      style: TextStyle(
                        color: Color(0xFFD5E0D4),
                        fontSize: 14,
                        height: 1.5,
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  FilledButton.icon(
                    onPressed: onCreate,
                    label: const Text('创建房间'),
                    icon: const Icon(Icons.add_rounded, size: 20),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    },
  );
}

class _CardFan extends StatelessWidget {
  const _CardFan({required this.size});
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: size * 2.0,
    height: size * 1.57,
    child: Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned(
          left: size * .035,
          top: size * .15,
          child: Transform.rotate(
            angle: -.29,
            child: CardFace(card: 44, width: size),
          ),
        ),
        Positioned(
          left: size * .49,
          child: Transform.rotate(
            angle: .04,
            child: CardFace(card: 49, width: size),
          ),
        ),
        Positioned(
          left: size * .94,
          top: size * .14,
          child: Transform.rotate(
            angle: .32,
            child: CardFace(card: 53, width: size),
          ),
        ),
      ],
    ),
  );
}

class _TableLines extends CustomPainter {
  const _TableLines();
  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width * .9, size.height * .45);
    final paint = Paint()
      ..color = const Color(0x344C8969)
      ..style = PaintingStyle.stroke;
    for (var radius = 65.0; radius < size.width * .62; radius += 20) {
      canvas.drawOval(
        Rect.fromCenter(
          center: center,
          width: radius * 2.1,
          height: radius * 1.35,
        ),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _TableLines oldDelegate) => false;
}
