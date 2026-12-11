import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import '../theme/ios_theme.dart';

class BottomNavBar extends StatelessWidget {
  final int currentIndex;
  final Function(int) onTap;

  const BottomNavBar({
    super.key,
    required this.currentIndex,
    required this.onTap,
  });

  static void handleTabTap(BuildContext context, int index, int currentIndex) {
    if (index == currentIndex) return;
    switch (index) {
      case 0:
        context.go('/dashboard');
        break;
      case 1:
        context.go('/ganado');
        break;
      case 2:
        context.go('/milking');
        break;
      case 3:
        context.go('/health_record');
        break;
    }
  }

  void _showQuickActionsSheet(BuildContext context) {
    HapticFeedback.mediumImpact();
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (BuildContext ctx) => Container(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.15),
              blurRadius: 20,
              offset: const Offset(0, -4),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Handle bar
            Center(
              child: Container(
                width: 44,
                height: 5,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEFF6F2),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(CupertinoIcons.plus_circle_fill, color: IosTheme.primaryEmerald, size: 22),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Registro Rápido de Campo',
                        style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17, color: Colors.black87),
                      ),
                      Text(
                        'Selecciona la operación zootécnica a registrar:',
                        style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            _buildActionItem(
              ctx,
              title: 'Registrar ordeño',
              subtitle: 'Litros de la jornada AM/PM por vaca',
              icon: CupertinoIcons.drop_fill,
              accentColor: IosTheme.systemTeal,
              route: '/milking',
            ),
            _buildActionItem(
              ctx,
              title: 'Reproducción y celos',
              subtitle: 'Inseminación, monta, preñez y partos',
              icon: CupertinoIcons.heart_fill,
              accentColor: IosTheme.systemIndigo,
              route: '/reproductive_record',
            ),
            _buildActionItem(
              ctx,
              title: 'Salud y tratamientos',
              subtitle: 'Diagnósticos, medicamentos y días de retiro',
              icon: CupertinoIcons.bandage_fill,
              accentColor: IosTheme.systemRed,
              route: '/health_record',
            ),
            _buildActionItem(
              ctx,
              title: 'Pesaje (GMD)',
              subtitle: 'Báscula o cinta torácica',
              icon: Icons.scale,
              accentColor: IosTheme.systemOrange,
              route: '/weight_record',
            ),
            _buildActionItem(
              ctx,
              title: 'Registrar animal',
              subtitle: 'Ficha individual, raza y propósito',
              icon: Icons.agriculture_rounded,
              accentColor: IosTheme.primaryEmerald,
              route: '/register_animal',
            ),
            _buildActionItem(
              ctx,
              title: 'Lotes y Logística',
              subtitle: 'Desglose productivo, gestantes, enfermos y terneros',
              icon: CupertinoIcons.square_stack_3d_up_fill,
              accentColor: IosTheme.systemBlue,
              route: '/logistics',
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              style: TextButton.styleFrom(
                foregroundColor: Colors.grey.shade600,
                padding: const EdgeInsets.symmetric(vertical: 10),
              ),
              child: const Text(
                'Cerrar',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildActionItem(
    BuildContext ctx, {
    required String title,
    required String subtitle,
    required IconData icon,
    required Color accentColor,
    required String route,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () {
            Navigator.pop(ctx);
            ctx.push(route);
          },
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            decoration: BoxDecoration(
              color: Colors.grey.shade50,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.grey.shade200),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: accentColor.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(icon, color: accentColor, size: 20),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                          color: Colors.black87,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.grey.shade700,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(CupertinoIcons.chevron_right, size: 16, color: Colors.grey.shade400),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.transparent,
      child: SafeArea(
        top: false,
        child: Container(
          margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
          height: 72,
          padding: const EdgeInsets.symmetric(horizontal: 6),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.98),
            borderRadius: BorderRadius.circular(36),
            border: Border.all(
              color: Colors.black.withValues(alpha: 0.06),
              width: 1,
            ),
            boxShadow: IosTheme.floatingShadow,
          ),
          child: Row(
            children: [
              Expanded(
                child: _buildNavItem(
                  index: 0,
                  label: 'Inicio',
                  icon: CupertinoIcons.square_grid_2x2,
                  selectedIcon: CupertinoIcons.square_grid_2x2_fill,
                ),
              ),
              Expanded(
                child: _buildNavItem(
                  index: 1,
                  label: 'Mi Hato',
                  icon: Icons.agriculture_outlined,
                  selectedIcon: Icons.agriculture_rounded,
                ),
              ),

              // ── Botón Central de Registro Rápido (Action Center) ──
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Semantics(
                  button: true,
                  label: 'Registro rápido',
                  excludeSemantics: true,
                  child: GestureDetector(
                    onTap: () => _showQuickActionsSheet(context),
                    behavior: HitTestBehavior.opaque,
                    child: Container(
                      width: 50,
                      height: 50,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [IosTheme.primaryEmerald, IosTheme.systemGreen],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: IosTheme.systemGreen.withValues(alpha: 0.35),
                            blurRadius: 10,
                            offset: const Offset(0, 3),
                          ),
                        ],
                      ),
                      child: const Icon(
                        CupertinoIcons.plus,
                        color: Colors.white,
                        size: 26,
                      ),
                    ),
                  ),
                ),
              ),

              Expanded(
                child: _buildNavItem(
                  index: 2,
                  label: 'Ordeño',
                  icon: CupertinoIcons.drop,
                  selectedIcon: CupertinoIcons.drop_fill,
                ),
              ),
              Expanded(
                child: _buildNavItem(
                  index: 3,
                  label: 'Salud',
                  icon: CupertinoIcons.bandage,
                  selectedIcon: CupertinoIcons.bandage_fill,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildNavItem({
    required int index,
    required String label,
    required IconData icon,
    required IconData selectedIcon,
  }) {
    final isSelected = currentIndex == index;
    final color =
        isSelected ? IosTheme.primaryEmerald : IosTheme.labelSecondary;

    return Semantics(
      button: true,
      selected: isSelected,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap(index);
        },
        behavior: HitTestBehavior.opaque,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          constraints: const BoxConstraints(minHeight: 54, minWidth: 52),
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
          decoration: BoxDecoration(
            color: isSelected
                ? IosTheme.primaryEmerald.withValues(alpha: 0.12)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(22),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(isSelected ? selectedIcon : icon, size: 22, color: color),
              const SizedBox(height: 2),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: IosTheme.callout.copyWith(
                  color: color,
                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
