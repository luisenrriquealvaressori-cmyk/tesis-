import 'dart:ui' as ui;
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../providers/sync_provider.dart';
import '../providers/auth_provider.dart';
import '../theme/ios_theme.dart';

class CustomAppBar extends StatelessWidget implements PreferredSizeWidget {
  final String title;

  const CustomAppBar({
    super.key,
    this.title = 'AgroStats',
  });

  @override
  Widget build(BuildContext context) {
    return ClipRect(
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: 18, sigmaY: 18),
        child: Container(
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.80),
            border: Border(
              bottom: BorderSide(
                color: Colors.black.withValues(alpha: 0.06),
                width: 1.0,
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
                Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [IosTheme.primaryEmerald, IosTheme.systemGreen],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(9),
                    boxShadow: [
                      BoxShadow(
                        color: IosTheme.systemGreen.withValues(alpha: 0.3),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: const Icon(CupertinoIcons.leaf_arrow_circlepath,
                      color: Colors.white, size: 18),
                ),
                const SizedBox(width: 8),
                Text(
                  title,
                  style: IosTheme.title3.copyWith(
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.4,
                  ),
                ),
              ],
            ),
            actions: [
              // ── Indicador de Sync ─────────────────────────────────────
              Consumer<SyncProvider>(
                builder: (context, syncProvider, child) {
                  IconData cloudIcon;
                  Color iconColor;

                  if (syncProvider.isServerOnline) {
                    cloudIcon = syncProvider.pendingCount > 0
                        ? CupertinoIcons.cloud_upload_fill
                        : CupertinoIcons.cloud_fill;
                    iconColor = syncProvider.pendingCount > 0
                        ? IosTheme.systemOrange
                        : IosTheme.systemGreen;
                  } else {
                    cloudIcon = Icons.cloud_off;
                    iconColor = IosTheme.labelSecondary;
                  }

                  return Stack(
                    alignment: Alignment.center,
                    children: [
                      IconButton(
                        icon: Icon(cloudIcon, color: iconColor, size: 22),
                        tooltip: syncProvider.pendingCount > 0
                            ? '${syncProvider.pendingCount} cambios pendientes'
                            : 'Sincronización al día',
                        onPressed: () => context.push('/sync'),
                      ),
                      if (syncProvider.currentState == SyncState.pending &&
                          syncProvider.pendingCount > 0)
                        Positioned(
                          right: 8,
                          top: 8,
                          child: Container(
                            padding: const EdgeInsets.all(2),
                            decoration: const BoxDecoration(
                              color: IosTheme.systemRed,
                              shape: BoxShape.circle,
                            ),
                            constraints: const BoxConstraints(
                              minWidth: 16,
                              minHeight: 16,
                            ),
                            child: Text(
                              '${syncProvider.pendingCount}',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                              ),
                              textAlign: TextAlign.center,
                            ),
                          ),
                        ),
                    ],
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
                    padding: const EdgeInsets.only(right: 12),
                    child: PopupMenuButton<String>(
                      offset: const Offset(0, 48),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                        side: BorderSide(
                            color: Colors.black.withValues(alpha: 0.08), width: 1),
                      ),
                      color: Colors.white.withValues(alpha: 0.95),
                      elevation: 12,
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
                                'Ganadero Autenticado',
                                style: IosTheme.footnote,
                              ),
                            ],
                          ),
                        ),
                        const PopupMenuDivider(),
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
                        if (value == 'sync') {
                          context.push('/sync');
                        } else if (value == 'logout') {
                          final confirm = await showCupertinoDialog<bool>(
                            context: context,
                            builder: (ctx) => CupertinoAlertDialog(
                              title: const Text('¿Cerrar sesión?'),
                              content: const Text(
                                'Se cerrará tu sesión. Los datos locales se conservan en el dispositivo.',
                              ),
                              actions: [
                                CupertinoDialogAction(
                                  onPressed: () => Navigator.pop(ctx, false),
                                  child: const Text('Cancelar'),
                                ),
                                CupertinoDialogAction(
                                  isDestructiveAction: true,
                                  onPressed: () => Navigator.pop(ctx, true),
                                  child: const Text('Cerrar Sesión'),
                                ),
                              ],
                            ),
                          );
                          if (confirm == true && context.mounted) {
                            await auth.logout();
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
        ),
      ),
    );
  }

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);
}

