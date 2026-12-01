import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:what_did_you_press/core/app_theme.dart';
import 'package:what_did_you_press/core/room_code.dart';

/// Reads the partner's room QR code and pops with the six-digit code.
class ScanRoomPage extends StatefulWidget {
  const ScanRoomPage({super.key});

  @override
  State<ScanRoomPage> createState() => _ScanRoomPageState();
}

class _ScanRoomPageState extends State<ScanRoomPage> {
  bool _done = false;

  void _onDetect(BarcodeCapture capture) {
    if (_done || !mounted) return;
    for (final barcode in capture.barcodes) {
      final code = parseRoomQr(barcode.rawValue);
      if (code == null) continue;
      // The camera keeps reporting while the page closes.
      _done = true;
      Navigator.of(context).pop(code);
      return;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        foregroundColor: AppColors.neonBlue,
        title: const Text('LER QR CODE'),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: MobileScanner(
                onDetect: _onDetect,
                errorBuilder: (context, error) => Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      error.errorCode == MobileScannerErrorCode.permissionDenied
                          ? 'Sem acesso à câmara. Podes escrever o código.'
                          : 'A câmara não está disponível. Podes escrever o '
                                'código.',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: AppColors.danger),
                    ),
                  ),
                ),
              ),
            ),
            const Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'Aponta para o QR code no telemóvel do anfitrião.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.textSecondary),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
