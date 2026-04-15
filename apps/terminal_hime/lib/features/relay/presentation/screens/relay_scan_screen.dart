import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../../../core/theme/app_tokens.dart';
import '../../providers/relay_provider.dart';
import 'relay_sessions_screen.dart';

class RelayScanScreen extends ConsumerStatefulWidget {
  const RelayScanScreen({super.key});

  @override
  ConsumerState<RelayScanScreen> createState() => _RelayScanScreenState();
}

class _RelayScanScreenState extends ConsumerState<RelayScanScreen> {
  final _controller = MobileScannerController();
  bool _processing = false;
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _onDetect(BarcodeCapture capture) async {
    if (_processing) return;
    final barcode = capture.barcodes.firstOrNull;
    if (barcode?.rawValue == null) return;

    setState(() { _processing = true; _error = null; });

    try {
      final notifier = ref.read(relaySessionNotifierProvider.notifier);
      final qr = notifier.parseQr(barcode!.rawValue!);
      await notifier.startPairing(
        qrJson: barcode.rawValue!,
        agentToken: qr.authToken,
        channelId: qr.channelId,
      );
      if (mounted) {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (_) => const RelaySessionsScreen()),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() { _processing = false; _error = e.toString(); });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Scan QR Code')),
      body: Column(
        children: [
          Expanded(
            child: _processing
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const CircularProgressIndicator(),
                        const SizedBox(height: AppTokens.spaceL),
                        Text('Pairing...', style: TextStyle(
                          fontSize: AppTokens.bodyL,
                          color: Theme.of(context).colorScheme.onSurface,
                        )),
                      ],
                    ),
                  )
                : MobileScanner(controller: _controller, onDetect: _onDetect),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.all(AppTokens.spaceL),
              child: Column(
                children: [
                  Text(_error!, style: const TextStyle(color: AppTokens.danger, fontSize: AppTokens.bodyM), textAlign: TextAlign.center),
                  const SizedBox(height: AppTokens.spaceS),
                  TextButton(
                    onPressed: () => setState(() { _processing = false; _error = null; }),
                    child: const Text('Try Again'),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
