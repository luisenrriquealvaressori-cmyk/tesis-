import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../providers/sync_provider.dart';
import '../providers/auth_provider.dart';
import '../widgets/notification_service.dart';
import '../theme/ios_theme.dart';
import '../widgets/ios_widgets.dart';

class SyncCenterScreen extends StatelessWidget {
  const SyncCenterScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Consumer<SyncProvider>(
      builder: (context, sync, _) {
        return Scaffold(
          backgroundColor: IosTheme.systemGroupedBackground,
          appBar: AppBar(
            backgroundColor: Colors.transparent,
            elevation: 0,
            leading: IconButton(
              icon: const Icon(CupertinoIcons.back, color: IosTheme.labelPrimary),
              onPressed: () => context.pop(),
            ),
            title: Text(
              'Centro de Sincronización',
              style: IosTheme.title3.copyWith(fontWeight: FontWeight.bold),
            ),
            centerTitle: true,
            actions: [
              IconButton(
                icon: const Icon(CupertinoIcons.refresh, color: IosTheme.systemGreen),
                onPressed: () => sync.refreshPendingCount(),
              ),
            ],
          ),
          body: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 12),
            child: Column(
              children: [
                // ── Tarjeta de Estado de Conexión estilo iOS Glass ────────
                _buildIosStatusCard(context, sync),
                const SizedBox(height: 16),

                // ── Tarjeta de Error Sanitizada ───────────────────────────
                if (sync.lastError != null) ...[
                  _buildIosErrorCard(context, sync.lastError!),
                  const SizedBox(height: 16),
                ],

                // ── Tarjeta de Pendientes Inset ────────────────────────────
                _buildIosPendingCard(context, sync),
                const SizedBox(height: 16),

                // ── Progreso de Almacenamiento Nube vs Local ───────────────
                _buildIosInfoCard(context, sync),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildIosStatusCard(BuildContext context, SyncProvider sync) {
    Color statusColor;
    IconData statusIcon;
    String statusTitle;
    String statusSubtitle;

    switch (sync.currentState) {
      case SyncState.synced:
        statusColor = IosTheme.systemGreen;
        statusIcon = CupertinoIcons.checkmark_seal_fill;
        statusTitle = 'Sincronizado';
        statusSubtitle = 'Todos los datos están respaldados en la nube.';
        break;
      case SyncState.pending:
        statusColor = IosTheme.systemOrange;
        statusIcon = CupertinoIcons.cloud_upload_fill;
        statusTitle = 'Cambios Pendientes';
        statusSubtitle = '${sync.pendingCount} registro(s) listos para subir.';
        break;
      case SyncState.offline:
        statusColor = IosTheme.labelSecondary;
        statusIcon = Icons.cloud_off;
        statusTitle = 'Modo Offline';
        statusSubtitle = 'Los cambios se guardan localmente en SQLite.';
        break;
      case SyncState.syncing:
        statusColor = IosTheme.systemBlue;
        statusIcon = CupertinoIcons.arrow_2_circlepath;
        statusTitle = 'Sincronizando...';
        statusSubtitle = 'Transmitiendo datos con la API REST .NET 9.';
        break;
    }

    final isServerUp = sync.isServerOnline;
    final isChecking = sync.isCheckingServer;

    return IosGlassContainer(
      backgroundColor: statusColor.withValues(alpha: 0.08),
      borderColor: statusColor.withValues(alpha: 0.3),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: statusColor,
                  shape: BoxShape.circle,
                ),
                child: sync.currentState == SyncState.syncing
                    ? const CupertinoActivityIndicator(color: Colors.white)
                    : Icon(statusIcon, color: Colors.white, size: 24),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      statusTitle,
                      style: IosTheme.callout.copyWith(
                        fontWeight: FontWeight.bold,
                        color: statusColor,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      statusSubtitle,
                      style: IosTheme.subheadline,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const Divider(height: 24, thickness: 0.8),
          Row(
            children: [
              Icon(
                isServerUp
                    ? CupertinoIcons.line_horizontal_3_decrease_circle_fill
                    : CupertinoIcons.exclamationmark_circle_fill,
                color: isServerUp ? IosTheme.systemGreen : IosTheme.systemRed,
                size: 18,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  isChecking
                      ? 'Verificando estado de la API Backend...'
                      : (isServerUp
                          ? 'Servidor Backend: EN LÍNEA'
                          : 'Servidor Backend: DESCONECTADO'),
                  style: IosTheme.footnote.copyWith(
                    fontWeight: FontWeight.bold,
                    color: isServerUp ? IosTheme.systemGreen : IosTheme.systemRed,
                  ),
                ),
              ),
              GestureDetector(
                onTap: isChecking ? null : () => sync.checkServerOnlineStatus(),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: IosTheme.systemGreen.withValues(alpha: 0.12),
                    borderRadius: IosTheme.pillRadius,
                  ),
                  child: Text(
                    isChecking ? '...' : 'Probar API',
                    style: IosTheme.footnote.copyWith(
                      color: IosTheme.systemGreen,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildIosErrorCard(BuildContext context, String error) {
    return IosGlassContainer(
      backgroundColor: IosTheme.systemRed.withValues(alpha: 0.08),
      borderColor: IosTheme.systemRed.withValues(alpha: 0.3),
      child: Row(
        children: [
          const Icon(CupertinoIcons.xmark_circle_fill, color: IosTheme.systemRed),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              error,
              style: IosTheme.footnote.copyWith(color: IosTheme.systemRed),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildIosPendingCard(BuildContext context, SyncProvider sync) {
    return IosGroupedCard(
      margin: EdgeInsets.zero,
      headerTitle: 'REGISTROS PENDIENTES EN DISPOSITIVO',
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      const Icon(CupertinoIcons.cloud_upload,
                          color: IosTheme.systemOrange),
                      const SizedBox(width: 8),
                      Text('Sincronización Pendiente', style: IosTheme.callout),
                    ],
                  ),
                  IosBadge(
                    label: '${sync.pendingCount} cambios',
                    color: sync.pendingCount > 0
                        ? IosTheme.systemOrange
                        : IosTheme.systemGreen,
                  ),
                ],
              ),
              const SizedBox(height: 16),
              if (sync.pendingCount == 0)
                Center(
                  child: Padding(
                    padding: const EdgeInsets.all(8.0),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(CupertinoIcons.checkmark_circle_fill,
                            color: IosTheme.systemGreen, size: 20),
                        const SizedBox(width: 6),
                        Text(
                          'Todo Sincronizado',
                          style: IosTheme.callout.copyWith(
                            color: IosTheme.systemGreen,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              else
                Text(
                  '${sync.pendingCount} registro(s) de ganado o producción esperan ser enviados a la nube.',
                  style: IosTheme.subheadline,
                ),
              const SizedBox(height: 20),
              IosPrimaryButton(
                text: sync.currentState == SyncState.syncing
                    ? 'Sincronizando...'
                    : 'Sincronizar Ahora (Móvil ↔ Web)',
                icon: CupertinoIcons.arrow_2_circlepath_circle_fill,
                isLoading: sync.currentState == SyncState.syncing,
                onPressed: () async {
                  final authProvider =
                      Provider.of<AuthProvider>(context, listen: false);
                  final userId = authProvider.usuarioId;
                  final token = authProvider.token;

                  if (userId == null || token == null || token.startsWith('local_token')) {
                    AppNotificationService.warning(
                      context,
                      'Sesión no sincronizada',
                      subtitle:
                          'Debes iniciar sesión con una cuenta registrada en el servidor para sincronizar datos.',
                    );
                    return;
                  }

                  final ok = await sync.syncFullBidirectional(userId, token);
                  if (context.mounted) {
                    if (ok) {
                      AppNotificationService.success(
                        context,
                        'Sincronización Exitosa',
                        subtitle: 'Datos sincronizados bidireccionalmente.',
                      );
                    } else {
                      AppNotificationService.error(
                        context,
                        'Error de Sincronización',
                        subtitle: sync.lastError ?? 'Intenta más tarde.',
                      );
                    }
                  }
                },
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildIosInfoCard(BuildContext context, SyncProvider sync) {
    return IosGroupedCard(
      margin: EdgeInsets.zero,
      headerTitle: 'ESTADO DE PERSISTENCIA Y COBERTURA',
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Datos respaldados en la nube', style: IosTheme.subheadline),
                  Text(
                    sync.pendingCount == 0 ? '100%' : 'En cola',
                    style: IosTheme.callout.copyWith(fontWeight: FontWeight.bold),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: sync.pendingCount == 0 ? 1.0 : 0.4,
                  backgroundColor: IosTheme.systemFill,
                  color: IosTheme.systemGreen,
                  minHeight: 8,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'La arquitectura Offline-First de AgroStats garantiza que tus operaciones en campo nunca se detengan, respaldando datos automáticamente.',
                style: IosTheme.footnote,
              ),
            ],
          ),
        ),
      ],
    );
  }
}
