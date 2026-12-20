import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../tv_theme.dart';

/// The activate page as a QR code, or the IMAXX logo while there is no public page.
class TvQrCode extends StatelessWidget {
  const TvQrCode({super.key, required this.url, required this.caption});
  final String? url;
  final String caption;

  @override
  Widget build(BuildContext context) {
    final link = url;
    if (link == null) return Image.asset('assets/brand/logo.png', width: 360);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: QrImageView(
            data: link,
            size: 360,
            padding: const EdgeInsets.all(28),
            backgroundColor: Colors.white,
            semanticsLabel: caption,
          ),
        ),
        const SizedBox(height: 20),
        Text(caption, style: TvText.bodyStrong),
      ],
    );
  }
}
