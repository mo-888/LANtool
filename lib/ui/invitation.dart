import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../room/invite.dart';
import 'design.dart';

class InvitationDialog extends StatefulWidget {
  const InvitationDialog({super.key, required this.invites});
  final List<RoomInvite> invites;

  @override
  State<InvitationDialog> createState() => _InvitationDialogState();
}

class _InvitationDialogState extends State<InvitationDialog> {
  int _selected = 0;
  bool _copied = false;

  @override
  Widget build(BuildContext context) {
    final invites = widget.invites;
    final invite = invites.isEmpty ? null : invites[_selected];
    return AlertDialog(
      title: const Text('邀请好友'),
      scrollable: true,
      content: SizedBox(
        width: 360,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (invite == null)
              const Text('找不到本机的局域网地址。连上 Wi-Fi 或网线后，再打开邀请。')
            else ...[
              const Text(
                '朋友连上同一个网络后，可用 LANtool 扫描二维码或输入下方地址。',
                style: TextStyle(color: muted, height: 1.5),
              ),
              const SizedBox(height: 15),
              Center(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: QrImageView(
                    data: invite.shareLink,
                    size: 170,
                    padding: const EdgeInsets.all(13),
                    semanticsLabel: '房间邀请二维码',
                  ),
                ),
              ),
              const SizedBox(height: 14),
              if (invites.length > 1)
                DropdownButton<int>(
                  isExpanded: true,
                  value: _selected,
                  items: [
                    for (var i = 0; i < invites.length; i++)
                      DropdownMenuItem(
                        value: i,
                        child: Text(invites[i].address),
                      ),
                  ],
                  onChanged: (i) {
                    if (i != null) {
                      setState(() {
                        _selected = i;
                        _copied = false;
                      });
                    }
                  },
                )
              else
                SelectableText(
                  invite.address,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: invite.address));
                  if (mounted) setState(() => _copied = true);
                },
                icon: Icon(
                  _copied ? Icons.check_rounded : Icons.copy_rounded,
                  size: 17,
                ),
                label: Text(_copied ? '已复制地址' : '复制地址'),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('关闭'),
        ),
      ],
    );
  }
}

class ScanPage extends StatefulWidget {
  const ScanPage({super.key});

  @override
  State<ScanPage> createState() => _ScanPageState();
}

class _ScanPageState extends State<ScanPage> {
  final _controller = MobileScannerController(
    formats: const [BarcodeFormat.qrCode],
    detectionSpeed: DetectionSpeed.noDuplicates,
  );
  bool _returned = false;
  bool _invalid = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _detect(BarcodeCapture capture) {
    if (_returned || !mounted) return;
    for (final code in capture.barcodes) {
      final value = code.rawValue;
      if (value == null || !value.startsWith('lantool://')) continue;
      try {
        final invite = RoomInvite.parse(value);
        _returned = true;
        Navigator.of(context).pop(invite);
        return;
      } on FormatException {
        continue;
      }
    }
    if (!_invalid) setState(() => _invalid = true);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('扫描房间二维码')),
    body: SafeArea(
      child: Column(
        children: [
          Expanded(
            child: MobileScanner(
              controller: _controller,
              onDetect: _detect,
              errorBuilder: (context, error) => Center(
                child: Padding(
                  padding: const EdgeInsets.all(22),
                  child: Text(
                    error.errorCode == MobileScannerErrorCode.permissionDenied
                        ? '请在系统设置里允许相机权限，或返回输入房间地址。'
                        : '暂时无法打开相机，请返回输入房间地址。',
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(18),
            child: Text(_invalid ? '请扫描 LANtool 的房间邀请二维码。' : '将朋友的房间二维码对准相机。'),
          ),
        ],
      ),
    ),
  );
}
