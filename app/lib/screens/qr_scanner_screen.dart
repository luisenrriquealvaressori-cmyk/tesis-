import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

class QRScannerScreen extends StatefulWidget {
  const QRScannerScreen({super.key});

  /// Extrae el arete o id legible desde un QR (`AGRO-NIC:<id>:<arete>`), URL del Pasaporte Web o texto plano.
  static String extractTagOrId(String raw) {
    final trimmed = raw.trim();
    if (trimmed.toUpperCase().startsWith('AGRO-NIC:')) {
      final parts = trimmed.split(':');
      if (parts.length >= 3 && parts[2].trim().isNotEmpty) {
        return parts.sublist(2).join(':').trim();
      }
      if (parts.length >= 2 && parts[1].trim().isNotEmpty) {
        return parts[1].trim();
      }
    }
    final uri = Uri.tryParse(trimmed);
    if (uri != null && (uri.hasScheme || trimmed.contains('Traceability/Details'))) {
      final idParam = uri.queryParameters['id']?.trim() ?? '';
      final areteParam = uri.queryParameters['arete']?.trim() ?? '';
      if (areteParam.isNotEmpty) return areteParam;
      if (idParam.isNotEmpty) return idParam;
    }
    return trimmed;
  }

  /// Comprueba si el código escaneado corresponde al [animal] por ID, arete, URL web o formato AGRO-NIC.
  static bool matchesAnimal(Map<String, dynamic> animal, String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return false;
    final animalId = (animal['id'] as String? ?? '').trim().toLowerCase();
    final arete = (animal['identificacion'] as String? ?? '').trim().toLowerCase();
    final lower = trimmed.toLowerCase();

    if (lower == animalId || lower == arete) return true;

    if (trimmed.toUpperCase().startsWith('AGRO-NIC:')) {
      final parts = trimmed.split(':');
      final qrId = parts.length >= 2 ? parts[1].trim().toLowerCase() : '';
      final qrArete =
          parts.length >= 3 ? parts.sublist(2).join(':').trim().toLowerCase() : '';
      if (qrId.isNotEmpty && qrId == animalId) return true;
      if (qrArete.isNotEmpty && qrArete == arete) return true;
    }

    final uri = Uri.tryParse(trimmed);
    if (uri != null && (uri.hasScheme || trimmed.contains('Traceability/Details'))) {
      final idParam = (uri.queryParameters['id'] ?? '').trim().toLowerCase();
      final areteParam = (uri.queryParameters['arete'] ?? '').trim().toLowerCase();
      if (idParam.isNotEmpty && idParam == animalId) return true;
      if (areteParam.isNotEmpty && areteParam == arete) return true;
    }
    return false;
  }

  @override
  State<QRScannerScreen> createState() => _QRScannerScreenState();
}

class _QRScannerScreenState extends State<QRScannerScreen> {
  final MobileScannerController controller = MobileScannerController();
  bool _hasPopped = false;
  bool _torchOn = false;

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  void _onDetect(BarcodeCapture capture) {
    if (_hasPopped) return;
    final List<Barcode> barcodes = capture.barcodes;
    if (barcodes.isNotEmpty) {
      final String? code = barcodes.first.rawValue;
      if (code != null && code.trim().isNotEmpty) {
        _hasPopped = true;
        HapticFeedback.mediumImpact();
        if (mounted && context.canPop()) {
          context.pop(code.trim());
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go('/dashboard');
            }
          },
        ),
        title: const Text('Escanear QR / Arete'),
        backgroundColor: Colors.white,
        foregroundColor: const Color(0xFF065F46),
        actions: [
          IconButton(
            tooltip: _torchOn ? 'Apagar linterna' : 'Encender linterna',
            icon: Icon(
              _torchOn ? CupertinoIcons.bolt_fill : CupertinoIcons.bolt,
              color: _torchOn ? const Color(0xFFD97706) : const Color(0xFF065F46),
            ),
            onPressed: () async {
              await controller.toggleTorch();
              if (mounted) {
                setState(() => _torchOn = !_torchOn);
              }
            },
          ),
          IconButton(
            tooltip: 'Cambiar cámara',
            icon: const Icon(CupertinoIcons.camera_rotate),
            onPressed: () => controller.switchCamera(),
          ),
        ],
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          MobileScanner(
            controller: controller,
            onDetect: _onDetect,
          ),
          // Marco visual de enfoque
          IgnorePointer(
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 240,
                    height: 240,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(
                        color: const Color(0xFF34D399),
                        width: 3,
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.68),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Text(
                      'Apunta al código QR o etiqueta del arete',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
