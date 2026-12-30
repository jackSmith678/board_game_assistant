import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

class RoomQr extends StatelessWidget {
  const RoomQr({super.key, required this.link});

  final String link;

  @override
  Widget build(BuildContext context) => Center(
    child: ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: QrImageView(
        data: link,
        size: 184,
        padding: const EdgeInsets.all(13),
        backgroundColor: Colors.white,
        semanticsLabel: '扫码打开当前房间',
      ),
    ),
  );
}
