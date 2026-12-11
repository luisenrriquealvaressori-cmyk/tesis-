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

  /// Traduce errores técnicos a un mensaje comprensible para el usuario.
  static String _friendlyError(String raw) {
    final e = raw.toLowerCase();
    if (e.contains('socket') ||
        e.contains('host') ||
        e.contains('timeout') ||
        e.contains('timed out') ||
        e.contains('network') ||
        e.contains('connection')) {
      return 'No hay conexión con el servidor. Tus datos están seguros en el teléfono y se enviarán cuando haya señal.';
    }
    if (e.contains('409') ||
        e.contains('conflicto') ||
        e.contains('propiedad')) {
      return 'Conflicto de seguridad (409): uno o más registros pertenecen a otra cuenta o finca. Verifica tu sesión.';
    }
    if (e.contains('429')) {
      return 'Demasiados intentos seguidos. Espera un minuto y vuelve a intentar.';
    }
    if (e.contains('401') || e.contains('unauthorized')) {
      return 'Tu sesión expiró. Cierra sesión e inicia de nuevo para sincronizar.';
    }
    return 'No se pudo sincronizar. Intenta de nuevo en unos minutos.';
  }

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
              onPressed: () =>
                  context.canPop() ? context.pop() : context.go('/dashboard'),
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
        statusSubtitle = 'Sin conexión: tus registros se guardan en el teléfono y se enviarán cuando haya señal.';
        break;
      case SyncState.syncing:
        statusColor = IosTheme.systemBlue;
        statusIcon = CupertinoIcons.arrow_2_circlepath;
        statusTitle = 'Sincronizando...';
        statusSubtitle = sync.syncStepMessage.isNotEmpty
            ? sync.syncStepMessage
            : 'Enviando y recibiendo tus datos...';
        break;
      case SyncState.error:
        statusColor = IosTheme.systemRed;
        statusIcon = CupertinoIcons.exclamationmark_triangle_fill;
        statusTitle = 'Error de Sincronización';
        statusSubtitle = _friendlyError(sync.lastError ?? '');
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
                    ? CupertinoIcons.checkmark_circle_fill
                    : CupertinoIcons.exclamationmark_circle_fill,
                color: isServerUp ? IosTheme.systemGreen : IosTheme.systemRed,
                size: 18,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  isChecking
                      ? 'Comprobando conexión con el servidor...'
                      : (isServerUp
                          ? 'Servidor disponible'
                          : 'Servidor no disponible'),
                  style: IosTheme.footnote.copyWith(
                    fontWeight: FontWeight.bold,
                    color: isServerUp ? IosTheme.systemGreen : IosTheme.systemRed,
                  ),
                ),
              ),
              GestureDetector(
                onTap: isChecking ? null : () => sync.checkServerOnlineStatus(),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  decoration: BoxDecoration(
                    color: IosTheme.systemGreen.withValues(alpha: 0.12),
                    borderRadius: IosTheme.pillRadius,
                  ),
                  child: Text(
                    isChecking ? '...' : 'Reintentar',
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
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 2),
            child: Icon(CupertinoIcons.exclamationmark_circle_fill, color: IosTheme.systemRed, size: 20),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Aviso de Sincronización',
                  style: IosTheme.footnote.copyWith(
                    fontWeight: FontWeight.bold,
                    color: IosTheme.systemRed,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  _friendlyError(error),
                  style: IosTheme.footnote.copyWith(color: IosTheme.labelPrimary),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildIosPendingCard(BuildContext context, SyncProvider sync) {
    return IosGroupedCard(
      margin: EdgeInsets.zero,
      headerTitle: 'Pendientes de enviar',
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
                      Text('Por enviar', style: IosTheme.callout),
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
                    : 'Sincronizar ahora',
                icon: CupertinoIcons.arrow_2_circlepath_circle_fill,
                isLoading: sync.currentState == SyncState.syncing,
                onPressed: () async {
                  final authProvider =
                      Provider.of<AuthProvider>(context, listen: false);

                  if (authProvider.usuarioId == null ||
                      authProvider.token == null ||
                      authProvider.token!.startsWith('local_token')) {
                    final upgraded =
                        await authProvider.ensureServerAuthenticated();
                    if (!upgraded ||
                        authProvider.usuarioId == null ||
                        authProvider.token == null ||
                        authProvider.token!.startsWith('local_token')) {
                      if (context.mounted) {
                        AppNotificationService.warning(
                          context,
                          'Sesión pendiente de validación',
                          subtitle: authProvider.lastError ??
                              'Verifica tu conexión a internet para activar tu cuenta en el servidor.',
                        );
                      }
                      return;
                    }
                  }

                  final userId = authProvider.usuarioId!;
                  final token = authProvider.token!;

                  final ok = await sync.syncFullBidirectional(userId, token);
                  if (context.mounted) {
                    if (ok) {
                      AppNotificationService.success(
                        context,
                        'Sincronización Exitosa',
                        subtitle: 'Tus datos están al día.',
                      );
                    } else {
                      AppNotificationService.error(
                        context,
                        'Error de Sincronización',
                        subtitle: _friendlyError(sync.lastError ?? ''),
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

  String _formatLastSync(DateTime? dt) {
    if (dt == null) return 'Sin sincronización previa';
    final local = dt.toLocal();
    final d = local.day.toString().padLeft(2, '0');
    final m = local.month.toString().padLeft(2, '0');
    final y = local.year.toString();
    final h = local.hour.toString().padLeft(2, '0');
    final min = local.minute.toString().padLeft(2, '0');
    return '$d/$m/$y $h:$min';
  }

  Widget _buildIosInfoCard(BuildContext context, SyncProvider sync) {
    return IosGroupedCard(
      margin: EdgeInsets.zero,
      headerTitle: 'Respaldo en la nube',
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      'Datos respaldados en la nube',
                      overflow: TextOverflow.ellipsis,
                      style: IosTheme.subheadline,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    sync.lastError != null
                        ? 'Atención'
                        : (sync.pendingCount == 0 ? 'Al día' : 'En cola'),
                    style: IosTheme.callout.copyWith(fontWeight: FontWeight.bold),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      'Última sincronización',
                      overflow: TextOverflow.ellipsis,
                      style: IosTheme.subheadline,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    _formatLastSync(sync.lastSyncAt),
                    style: IosTheme.footnote.copyWith(
                      fontWeight: FontWeight.w700,
                      color: IosTheme.labelPrimary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                'El sistema de Ganadería NIC mantiene tus registros seguros en el dispositivo y los respalda automáticamente en la nube cuando hay conexión disponible.',
                style: IosTheme.footnote,
              ),
            ],
          ),
        ),
      ],
    );
  }
}
