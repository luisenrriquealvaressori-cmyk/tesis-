import 'dart:ui' as ui;
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../providers/sync_provider.dart';
import '../providers/auth_provider.dart';
import '../providers/ui_provider.dart';
import '../theme/ios_theme.dart';
import 'notification_service.dart';

class CustomAppBar extends StatelessWidget implements PreferredSizeWidget {
  final String title;

  const CustomAppBar({
    super.key,
    this.title = 'Ganadería NIC',
  });

  void _showQuickSyncDialog(BuildContext context, SyncProvider syncProvider) {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    HapticFeedback.mediumImpact();
    showCupertinoModalPopup<void>(
      context: context,
      builder: (BuildContext ctx) => CupertinoActionSheet(
        title: Text(
          'Estado de Sincronización',
          style: IosTheme.title3.copyWith(fontWeight: FontWeight.w800),
        ),
        message: Text(
          syncProvider.pendingCount > 0
              ? 'Tienes ${syncProvider.pendingCount} registro(s) locales pendientes de respaldo en la nube.'
              : 'Todos tus registros están al día con la nube.',
        ),
        actions: <CupertinoActionSheetAction>[
          if (syncProvider.pendingCount > 0 &&
              syncProvider.isServerOnline &&
              auth.usuarioId != null &&
              auth.token != null)
            CupertinoActionSheetAction(
              onPressed: () async {
                Navigator.pop(ctx);
                if (auth.token!.startsWith('local_token')) {
                  final okAuth = await auth.ensureServerAuthenticated();
                  if (!okAuth ||
                      auth.usuarioId == null ||
                      auth.token == null ||
                      auth.token!.startsWith('local_token')) {
                    if (context.mounted) {
                      AppNotificationService.error(
                        context,
                        'Cuenta pendiente de validación',
                        subtitle: auth.lastError ??
                            'No se pudo validar tu cuenta en el servidor.',
                      );
                    }
                    return;
                  }
                }
                final ok = await syncProvider.syncFullBidirectional(
                    auth.usuarioId!, auth.token!);
                if (context.mounted) {
                  if (ok) {
                    AppNotificationService.success(
                      context,
                      'Sincronización completada',
                      subtitle: 'Tus registros están respaldados en la nube.',
                    );
                  } else {
                    AppNotificationService.error(
                      context,
                      'Error de sincronización',
                      subtitle: syncProvider.lastError ??
                          'Error al sincronizar con el servidor.',
                    );
                  }
                }
              },
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(CupertinoIcons.arrow_2_circlepath, color: IosTheme.systemGreen),
                  SizedBox(width: 8),
                  Text('Sincronizar Ahora Mismo', style: TextStyle(fontWeight: FontWeight.bold)),
                ],
              ),
            ),
          CupertinoActionSheetAction(
            onPressed: () {
              Navigator.pop(ctx);
              context.push('/sync');
            },
            child: const Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(CupertinoIcons.cloud_upload_fill, color: IosTheme.systemBlue),
                SizedBox(width: 8),
                Text('Abrir Centro de Sincronización'),
              ],
            ),
          ),
        ],
        cancelButton: CupertinoActionSheetAction(
          isDefaultAction: true,
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Cerrar'),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    bool highContrast = false;
    UiProvider? uiProvider;
    try {
      uiProvider = Provider.of<UiProvider>(context);
      highContrast = uiProvider.highContrast;
    } catch (_) {}

    final appBarContent = Container(
      decoration: BoxDecoration(
        color: highContrast ? Colors.white : Colors.white.withValues(alpha: 0.85),
        border: Border(
          bottom: BorderSide(
            color: highContrast
                ? Colors.black.withValues(alpha: 0.25)
                : Colors.black.withValues(alpha: 0.06),
            width: highContrast ? 1.5 : 1.0,
          ),
        ),
      ),
      child: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.asset(
                'assets/images/logo.png',
                width: 28,
                height: 28,
                fit: BoxFit.contain,
                errorBuilder: (_, __, ___) => Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    color: IosTheme.primaryEmerald,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(CupertinoIcons.leaf_arrow_circlepath,
                      color: Colors.white, size: 16),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                title,
                overflow: TextOverflow.ellipsis,
                style: IosTheme.title3.copyWith(
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.4,
                  color: highContrast ? Colors.black : IosTheme.labelPrimary,
                ),
              ),
            ),
          ],
        ),
        actions: [
          if (uiProvider != null)
            IconButton(
              tooltip: 'Modo Sol (Alto Contraste)',
              onPressed: () {
                HapticFeedback.selectionClick();
                uiProvider!.toggleHighContrast();
              },
              icon: Icon(
                highContrast ? CupertinoIcons.sun_max_fill : CupertinoIcons.sun_max,
                color: highContrast ? IosTheme.systemOrange : IosTheme.labelSecondary,
                size: 20,
              ),
            ),
          // ── Chip Interactivo de Sync ──────────────────────────────
          Consumer<SyncProvider>(
            builder: (context, syncProvider, child) {
              final isOnline = syncProvider.isServerOnline;
              final count = syncProvider.pendingCount;

              Color pillBg;
              Color pillBorder;
              Color iconColor;
              IconData icon;

              if (!isOnline) {
                pillBg = Colors.grey.shade100;
                pillBorder = Colors.grey.shade300;
                iconColor = IosTheme.labelSecondary;
                icon = Icons.cloud_off;
              } else if (count > 0) {
                pillBg = Colors.orange.shade50;
                pillBorder = Colors.orange.shade200;
                iconColor = IosTheme.systemOrange;
                icon = CupertinoIcons.cloud_upload_fill;
              } else {
                pillBg = const Color(0xFFEFF6F2);
                pillBorder = const Color(0xFFC3DFD0);
                iconColor = IosTheme.systemGreen;
                icon = CupertinoIcons.checkmark_seal_fill;
              }

              return Semantics(
                button: true,
                label: !isOnline
                    ? 'Sin conexión. Abrir sincronización'
                    : (count > 0
                        ? '$count registros por enviar. Abrir sincronización'
                        : 'Todo sincronizado. Abrir sincronización'),
                excludeSemantics: true,
                child: GestureDetector(
                  onTap: () => _showQuickSyncDialog(context, syncProvider),
                  behavior: HitTestBehavior.opaque,
                  child: Container(
                    margin: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
                    constraints: const BoxConstraints(minHeight: 44, minWidth: 44),
                    alignment: Alignment.center,
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: pillBg,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: pillBorder, width: 1.2),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(icon, color: iconColor, size: 16),
                        if (count > 0) ...[
                          const SizedBox(width: 4),
                          Text(
                            '+$count',
                            style: TextStyle(
                              color: iconColor,
                              fontSize: 12,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              );
            },
          ),

          // ── Avatar del usuario con menú contextual iOS ──────────────
          Consumer<AuthProvider>(
            builder: (context, auth, child) {
              final nombre = auth.nombre ?? 'Usuario';
              final initials = nombre
                  .split(' ')
                  .where((w) => w.isNotEmpty)
                  .map((w) => w[0].toUpperCase())
                  .take(2)
                  .join();

              return Padding(
                padding: const EdgeInsets.only(right: 12, left: 4),
                child: PopupMenuButton<String>(
                  offset: const Offset(0, 48),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                    side: BorderSide(
                        color: Colors.black.withValues(alpha: 0.08), width: 1),
                  ),
                  color: Colors.white.withValues(alpha: 0.98),
                  elevation: 12,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                    child: Center(
                      child: Container(
                        padding: const EdgeInsets.all(2),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: IosTheme.systemGreen.withValues(alpha: 0.4),
                            width: 1.5,
                          ),
                        ),
                        child: CircleAvatar(
                          radius: 16,
                          backgroundColor: IosTheme.systemGreen.withValues(alpha: 0.15),
                          child: Text(
                            initials,
                            style: const TextStyle(
                              color: IosTheme.primaryEmerald,
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  itemBuilder: (context) => [
                    PopupMenuItem(
                      enabled: false,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            nombre,
                            style: IosTheme.callout
                                .copyWith(fontWeight: FontWeight.bold),
                          ),
                          Text(
                            'Sesión activa',
                            style: IosTheme.footnote,
                          ),
                        ],
                      ),
                    ),
                    const PopupMenuDivider(),
                    PopupMenuItem<String>(
                      value: 'edit_finca',
                      child: Row(
                        children: [
                          const Icon(CupertinoIcons.building_2_fill,
                              color: IosTheme.primaryEmerald, size: 20),
                          const SizedBox(width: 12),
                          Text('Editar Datos de Finca', style: IosTheme.callout),
                        ],
                      ),
                    ),
                    if (uiProvider != null)
                      PopupMenuItem<String>(
                        value: 'high_contrast',
                        child: Row(
                          children: [
                            Icon(
                              highContrast
                                  ? CupertinoIcons.sun_max_fill
                                  : CupertinoIcons.sun_max,
                              color: IosTheme.systemOrange,
                              size: 20,
                            ),
                            const SizedBox(width: 12),
                            Text(
                              highContrast
                                  ? 'Desactivar Modo Sol'
                                  : 'Activar Modo Sol',
                              style: IosTheme.callout,
                            ),
                          ],
                        ),
                      ),
                    PopupMenuItem<String>(
                      value: 'sync',
                      child: Row(
                        children: [
                          const Icon(CupertinoIcons.cloud_upload,
                              color: IosTheme.systemGreen, size: 20),
                          const SizedBox(width: 12),
                          Text('Centro de Sincronización',
                              style: IosTheme.callout),
                        ],
                      ),
                    ),
                    PopupMenuItem<String>(
                      value: 'logout',
                      child: Row(
                        children: [
                          const Icon(CupertinoIcons.square_arrow_left,
                              color: IosTheme.systemRed, size: 20),
                          const SizedBox(width: 12),
                          Text(
                            'Cerrar Sesión',
                            style: IosTheme.callout
                                .copyWith(color: IosTheme.systemRed),
                          ),
                        ],
                      ),
                    ),
                  ],
                  onSelected: (value) async {
                    if (value == 'edit_finca') {
                      context.push('/setup', extra: {'editMode': true});
                    } else if (value == 'high_contrast') {
                      await uiProvider?.toggleHighContrast();
                    } else if (value == 'sync') {
                      context.push('/sync');
                    } else if (value == 'logout') {
                      final sync =
                          Provider.of<SyncProvider>(context, listen: false);
                      final pending = sync.pendingCount;
                      final choice = await showCupertinoDialog<String>(
                        context: context,
                        builder: (ctx) => CupertinoAlertDialog(
                          title: Text(
                            pending > 0
                                ? '¡Tienes registros sin sincronizar!'
                                : '¿Cerrar sesión?',
                          ),
                          content: Text(
                            pending > 0
                                ? 'Tienes $pending registro(s) sin enviar a la nube. Si cierras sesión ahora, esos registros se eliminarán del teléfono.'
                                : 'Todos tus registros ya están respaldados en la nube. Al cerrar sesión se limpiará la caché local de este teléfono.',
                          ),
                          actions: [
                            if (pending > 0)
                              CupertinoDialogAction(
                                isDefaultAction: true,
                                onPressed: () => Navigator.pop(ctx, 'sync'),
                                child: const Text('Ir a Sincronizar'),
                              ),
                            CupertinoDialogAction(
                              onPressed: () => Navigator.pop(ctx, 'cancel'),
                              child: const Text('Cancelar'),
                            ),
                            CupertinoDialogAction(
                              isDestructiveAction: true,
                              onPressed: () => Navigator.pop(ctx, 'logout'),
                              child: Text(
                                pending > 0
                                    ? 'Cerrar y borrar'
                                    : 'Cerrar Sesión',
                              ),
                            ),
                          ],
                        ),
                      );
                      if (choice == 'sync' && context.mounted) {
                        context.push('/sync');
                      } else if (choice == 'logout' && context.mounted) {
                        await auth.logout();
                        await sync.refreshPendingCount();
                        if (context.mounted) context.go('/login');
                      }
                    }
                  },
                ),
              );
            },
          ),
        ],
      ),
    );

    return ClipRect(
      child: highContrast
          ? appBarContent
          : BackdropFilter(
              filter: ui.ImageFilter.blur(sigmaX: 18, sigmaY: 18),
              child: appBarContent,
            ),
    );
  }

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);
}
