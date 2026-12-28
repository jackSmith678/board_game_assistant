import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../infrastructure/game_package.dart';

class InstallLinkDialog extends StatefulWidget {
  const InstallLinkDialog({super.key, this.scan});
  final Future<String?> Function(BuildContext)? scan;
  @override
  State<InstallLinkDialog> createState() => _InstallLinkDialogState();
}

class _InstallLinkDialogState extends State<InstallLinkDialog> {
  final input = TextEditingController();
  String? error;

  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  Future<void> _scan() async {
    FocusScope.of(context).unfocus();
    final value =
        await (widget.scan?.call(context) ??
            Navigator.push<String>(
              context,
              MaterialPageRoute(builder: (_) => const _ScanPage()),
            ));
    if (!mounted || value == null) return;
    try {
      GamePackage.downloadUri(value);
      input.text = value.trim();
      setState(() => error = null);
    } on FormatException {
      setState(() => error = '二维码中没有有效的 HTTPS 游戏包链接');
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: const Text('通过链接安装'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        TextField(
          controller: input,
          keyboardType: TextInputType.url,
          autocorrect: false,
          enableSuggestions: false,
          onChanged: (_) {
            if (error != null) setState(() => error = null);
          },
          decoration: InputDecoration(
            labelText: 'HTTPS 游戏包直链',
            errorText: error,
            errorMaxLines: 2,
          ),
        ),
        TextButton.icon(
          onPressed: _scan,
          icon: const Icon(Icons.qr_code_scanner),
          label: const Text('扫描二维码'),
        ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('取消'),
      ),
      FilledButton(
        onPressed: error == null
            ? () => Navigator.pop(context, input.text.trim())
            : null,
        child: const Text('下载游戏包'),
      ),
    ],
  );
}

class _ScanPage extends StatefulWidget {
  const _ScanPage();
  @override
  State<_ScanPage> createState() => _ScanPageState();
}

class _ScanPageState extends State<_ScanPage> {
  bool done = false;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('扫描游戏包二维码')),
    body: MobileScanner(
      onDetect: (capture) {
        if (done || !mounted || ModalRoute.of(context)?.isCurrent != true) {
          return;
        }
        for (final code in capture.barcodes) {
          if (code.format == BarcodeFormat.qrCode && code.rawValue != null) {
            done = true;
            Navigator.pop(context, code.rawValue);
            return;
          }
        }
      },
      errorBuilder: (_, _) => const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text('无法使用相机。请在系统设置中允许相机权限，或返回粘贴 HTTPS 链接。'),
        ),
      ),
    ),
  );
}
