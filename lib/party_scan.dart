import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import 'party_protocol.dart';

class PartyScanPage extends StatefulWidget {
  const PartyScanPage({super.key});

  @override
  State<PartyScanPage> createState() => _PartyScanPageState();
}

class _PartyScanPageState extends State<PartyScanPage> {
  bool _handled = false;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Scan room QR')),
      body: Stack(
        fit: StackFit.expand,
        children: [
          MobileScanner(
            onDetect: (capture) {
              if (_handled) return;
              for (final barcode in capture.barcodes) {
                final raw = barcode.rawValue;
                if (raw == null) continue;
                final code = normalizePartyCode(raw);
                if (!isPartyCode(code)) continue;
                _handled = true;
                Navigator.of(context).pop(code);
                return;
              }
            },
          ),
          const Align(
            alignment: Alignment.bottomCenter,
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'Point the camera at the host QR code',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
