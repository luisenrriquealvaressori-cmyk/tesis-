import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../theme/ios_theme.dart';
import 'notification_service.dart';

/// Hoja modal para mostrar y copiar el código QR individual del animal.
class AnimalQrSheet {
  static Future<void> show(
    BuildContext context, {
    required Map<String, dynamic> animal,
    String? fincaNombre,
  }) async {
    final animalId = (animal['id'] as String? ?? '').trim();
    final arete = (animal['identificacion'] as String? ?? 'Sin arete').trim();
    final raza = (animal['raza_nombre'] as String? ?? 'Mestizo').trim();
    final sexo = (animal['sexo'] as int? ?? 1) == 2 ? 'Macho' : 'Hembra';
    final qrPayload = 'AGRO-NIC:$animalId:$arete';

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 44,
                height: 5,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEFF6F2),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      CupertinoIcons.qrcode,
                      color: IosTheme.primaryEmerald,
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Identificación QR • Arete #$arete',
                          style: IosTheme.title3.copyWith(fontWeight: FontWeight.w800),
                        ),
                        Text(
                          '$sexo • $raza${fincaNombre != null ? ' • $fincaNombre' : ''}',
                          style: IosTheme.footnote,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(CupertinoIcons.xmark_circle_fill,
                        color: IosTheme.labelSecondary),
                    onPressed: () => Navigator.of(ctx).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: const Color(0xFF065F46), width: 2),
                ),
                child: QrImageView(
                  data: qrPayload,
                  version: QrVersions.auto,
                  size: 220,
                  backgroundColor: Colors.white,
                  eyeStyle: const QrEyeStyle(
                    eyeShape: QrEyeShape.square,
                    color: Colors.black,
                  ),
                  dataModuleStyle: const QrDataModuleStyle(
                    dataModuleShape: QrDataModuleShape.square,
                    color: Colors.black,
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  qrPayload,
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF1E293B),
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 44),
                      ),
                      icon: const Icon(CupertinoIcons.doc_on_clipboard, size: 18),
                      label: const Text('Copiar Arete'),
                      onPressed: () async {
                        await Clipboard.setData(ClipboardData(text: arete));
                        HapticFeedback.selectionClick();
                        if (ctx.mounted) {
                          AppNotificationService.success(
                            ctx,
                            'Arete #$arete copiado al portapapeles',
                          );
                        }
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        minimumSize: const Size(0, 44),
                      ),
                      icon: const Icon(CupertinoIcons.qrcode, size: 18),
                      label: const Text('Copiar Código QR'),
                      onPressed: () async {
                        await Clipboard.setData(ClipboardData(text: qrPayload));
                        HapticFeedback.selectionClick();
                        if (ctx.mounted) {
                          AppNotificationService.success(
                            ctx,
                            'Código QR copiado al portapapeles',
                          );
                        }
                      },
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
