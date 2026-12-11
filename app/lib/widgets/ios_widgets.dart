import 'dart:ui' as ui;
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../providers/ui_provider.dart';
import '../theme/ios_theme.dart';

/// 1. ── Contenedor Glassmorphic (Efecto Cristal Traslúcido iOS) ───────────
class IosGlassContainer extends StatelessWidget {
  final Widget child;
  final double borderRadius;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry margin;
  final Color? backgroundColor;
  final Color? borderColor;
  final double blurSigma;
  final List<BoxShadow>? boxShadow;
  final VoidCallback? onTap;
  /// Si es false se dibuja una tarjeta sólida (sin BackdropFilter): más fluido.
  final bool blur;

  const IosGlassContainer({
    super.key,
    required this.child,
    this.borderRadius = 20.0,
    this.padding = const EdgeInsets.all(16.0),
    this.margin = EdgeInsets.zero,
    this.backgroundColor,
    this.borderColor,
    this.blurSigma = 16.0,
    this.boxShadow,
    this.onTap,
    this.blur = false,
  });

  @override
  Widget build(BuildContext context) {
    bool highContrast = false;
    try {
      highContrast = Provider.of<UiProvider>(context).highContrast;
    } catch (_) {}

    final effectiveBlur = blur && !highContrast;
    final effectiveBg = highContrast
        ? (backgroundColor ?? Colors.white)
        : (backgroundColor ?? (effectiveBlur ? IosTheme.glassBackground : Colors.white));
    final effectiveBorder = highContrast
        ? Colors.black.withValues(alpha: 0.35)
        : (borderColor ??
            (effectiveBlur
                ? Colors.white.withValues(alpha: 0.4)
                : Colors.black.withValues(alpha: 0.06)));
    final effectiveBorderWidth = highContrast ? 1.6 : 1.2;

    final inner = Container(
      padding: padding,
      decoration: BoxDecoration(
        color: effectiveBg,
        borderRadius: BorderRadius.circular(borderRadius),
        border: Border.all(color: effectiveBorder, width: effectiveBorderWidth),
      ),
      child: child,
    );

    Widget content = Container(
      margin: margin,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(borderRadius),
        boxShadow: boxShadow ?? IosTheme.cardShadow,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(borderRadius),
        child: effectiveBlur
            ? BackdropFilter(
                filter: ui.ImageFilter.blur(sigmaX: blurSigma, sigmaY: blurSigma),
                child: inner,
              )
            : inner,
      ),
    );

    if (onTap != null) {
      return BouncingButton(onTap: onTap!, child: content);
    }
    return content;
  }
}

/// 2. ── Tarjeta Agrupada estilo iOS Inset Grouped List ──────────────────
class IosGroupedCard extends StatelessWidget {
  final List<Widget> children;
  final String? headerTitle;
  final String? footerText;
  final EdgeInsetsGeometry margin;
  final Color? backgroundColor;

  const IosGroupedCard({
    super.key,
    required this.children,
    this.headerTitle,
    this.footerText,
    this.margin = const EdgeInsets.symmetric(vertical: 8.0, horizontal: 16.0),
    this.backgroundColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: margin,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (headerTitle != null)
            Padding(
              padding: const EdgeInsets.only(left: 12, bottom: 6),
              child: Text(
                headerTitle!.toUpperCase(),
                style: IosTheme.captionUpper,
              ),
            ),
          Container(
            decoration: BoxDecoration(
              color: backgroundColor ?? IosTheme.secondarySystemGroupedBackground,
              borderRadius: IosTheme.cardRadius,
              border: IosTheme.cardBorder,
              boxShadow: IosTheme.cardShadow,
            ),
            child: ClipRRect(
              borderRadius: IosTheme.cardRadius,
              child: Column(
                children: _buildSeparatedChildren(),
              ),
            ),
          ),
          if (footerText != null)
            Padding(
              padding: const EdgeInsets.only(left: 12, top: 6),
              child: Text(
                footerText!,
                style: IosTheme.footnote,
              ),
            ),
        ],
      ),
    );
  }

  List<Widget> _buildSeparatedChildren() {
    if (children.isEmpty) return [];
    List<Widget> list = [];
    for (int i = 0; i < children.length; i++) {
      list.add(children[i]);
      if (i < children.length - 1) {
        list.add(
          Divider(
            height: 1,
            thickness: 0.8,
            indent: 16,
            endIndent: 16,
            color: Colors.black.withValues(alpha: 0.06),
          ),
        );
      }
    }
    return list;
  }
}

/// 3. ── Elemento de Lista estilo iOS (List Tile) ────────────────────────
class IosListTile extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget? leading;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool showChevron;
  final Color? titleColor;

  const IosListTile({
    super.key,
    required this.title,
    this.subtitle,
    this.leading,
    this.trailing,
    this.onTap,
    this.showChevron = false,
    this.titleColor,
  });

  @override
  Widget build(BuildContext context) {
    final tile = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          if (leading != null) ...[
            leading!,
            const SizedBox(width: 14),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  style: IosTheme.callout.copyWith(
                    fontWeight: FontWeight.w600,
                    color: titleColor ?? IosTheme.labelPrimary,
                  ),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(subtitle!, style: IosTheme.subheadline),
                ],
              ],
            ),
          ),
          if (trailing != null) ...[
            const SizedBox(width: 8),
            trailing!,
          ],
          if (showChevron && trailing == null) ...[
            const SizedBox(width: 8),
            const Icon(
              CupertinoIcons.chevron_right,
              size: 18,
              color: IosTheme.labelSecondary,
            ),
          ],
        ],
      ),
    );

    if (onTap != null) {
      return InkWell(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap!();
        },
        splashColor: IosTheme.systemGreen.withValues(alpha: 0.08),
        highlightColor: Colors.black.withValues(alpha: 0.04),
        child: tile,
      );
    }
    return tile;
  }
}

/// 4. ── Selector Deslizante iOS (Segmented Control) ──────────────────────
class IosSegmentedControl<T extends Object> extends StatelessWidget {
  final T groupValue;
  final Map<T, Widget> children;
  final ValueChanged<T?> onValueChanged;

  const IosSegmentedControl({
    super.key,
    required this.groupValue,
    required this.children,
    required this.onValueChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: IosTheme.systemFill,
        borderRadius: BorderRadius.circular(12),
      ),
      child: CupertinoSlidingSegmentedControl<T>(
        groupValue: groupValue,
        children: children,
        onValueChanged: (val) {
          HapticFeedback.selectionClick();
          onValueChanged(val);
        },
        backgroundColor: Colors.transparent,
        thumbColor: Colors.white,
      ),
    );
  }
}

/// 5. ── Interruptor Toggle estilo Apple iOS ─────────────────────────────
class IosSwitch extends StatelessWidget {
  final bool value;
  final ValueChanged<bool> onChanged;
  final Color activeColor;

  const IosSwitch({
    super.key,
    required this.value,
    required this.onChanged,
    this.activeColor = IosTheme.systemGreen,
  });

  @override
  Widget build(BuildContext context) {
    return CupertinoSwitch(
      value: value,
      activeTrackColor: activeColor,
      onChanged: (val) {
        HapticFeedback.lightImpact();
        onChanged(val);
      },
    );
  }
}

/// 6. ── Modal Desplegable traslúcido iOS (Bottom Sheet) ─────────────────
class IosBottomSheet extends StatelessWidget {
  final String title;
  final Widget child;
  final List<Widget>? actions;

  const IosBottomSheet({
    super.key,
    required this.title,
    required this.child,
    this.actions,
  });

  static Future<T?> show<T>({
    required BuildContext context,
    required String title,
    required Widget child,
    List<Widget>? actions,
  }) {
    HapticFeedback.mediumImpact();
    return showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => IosBottomSheet(title: title, actions: actions, child: child),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(top: 60),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.92),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        boxShadow: IosTheme.floatingShadow,
      ),
      child: ClipRRect(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 20, sigmaY: 20),
          child: SafeArea(
            top: false,
            child: Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(context).viewInsets.bottom,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(height: 10),
                  // Indicador Grabber handle iOS
                  Container(
                    width: 38,
                    height: 5,
                    decoration: BoxDecoration(
                      color: IosTheme.labelSecondary.withValues(alpha: 0.4),
                      borderRadius: BorderRadius.circular(2.5),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          title,
                          style: IosTheme.title3,
                        ),
                        GestureDetector(
                          onTap: () => Navigator.pop(context),
                          child: Container(
                            padding: const EdgeInsets.all(6),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.06),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              CupertinoIcons.xmark,
                              size: 16,
                              color: IosTheme.labelSecondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 24, thickness: 0.8),
                  Flexible(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                      child: child,
                    ),
                  ),
                  if (actions != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                      child: Row(
                        children: actions!,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 7. ── Botón Tactil con animación de Rebote (Spring Press) ──────────────
class BouncingButton extends StatefulWidget {
  final Widget child;
  final VoidCallback onTap;

  const BouncingButton({super.key, required this.child, required this.onTap});

  @override
  State<BouncingButton> createState() => _BouncingButtonState();
}

class _BouncingButtonState extends State<BouncingButton>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 100),
      lowerBound: 0.0,
      upperBound: 1.0,
    );
    _scale = Tween<double>(begin: 1.0, end: 0.96).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) => _controller.forward(),
      onTapUp: (_) {
        _controller.reverse();
        HapticFeedback.lightImpact();
        widget.onTap();
      },
      onTapCancel: () => _controller.reverse(),
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, child) {
          return Transform.scale(
            scale: _scale.value,
            child: widget.child,
          );
        },
      ),
    );
  }
}

/// 8. ── Botón Primario Estilo Apple iOS ──────────────────────────────────
class IosPrimaryButton extends StatelessWidget {
  final String text;
  final VoidCallback onPressed;
  final IconData? icon;
  final Color? backgroundColor;
  final Color? textColor;
  final bool isLoading;

  const IosPrimaryButton({
    super.key,
    required this.text,
    required this.onPressed,
    this.icon,
    this.backgroundColor,
    this.textColor,
    this.isLoading = false,
  });

  @override
  Widget build(BuildContext context) {
    final bg = backgroundColor ?? IosTheme.systemGreen;
    final fg = textColor ?? Colors.white;

    return Semantics(
      button: true,
      enabled: !isLoading,
      label: text,
      excludeSemantics: true,
      child: BouncingButton(
      onTap: isLoading ? () {} : onPressed,
      child: Container(
        width: double.infinity,
        constraints: const BoxConstraints(minHeight: 52),
        padding: const EdgeInsets.symmetric(vertical: 16),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: IosTheme.buttonRadius,
          boxShadow: [
            BoxShadow(
              color: bg.withValues(alpha: 0.3),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Center(
          child: isLoading
              ? const CupertinoActivityIndicator(color: Colors.white)
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (icon != null) ...[
                      Icon(icon, color: fg, size: 20),
                      const SizedBox(width: 8),
                    ],
                    Text(
                      text,
                      style: IosTheme.callout.copyWith(
                        color: fg,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
        ),
      ),
      ),
    );
  }
}

/// 9. ── Badge Píldora de Estado estilo iOS ──────────────────────────────
class IosBadge extends StatelessWidget {
  final String label;
  final Color color;
  final IconData? icon;

  const IosBadge({
    super.key,
    required this.label,
    required this.color,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: IosTheme.pillRadius,
        border: Border.all(color: color.withValues(alpha: 0.25), width: 0.8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 12, color: color),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: IosTheme.footnote.copyWith(
              color: color,
              fontWeight: FontWeight.w700,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }
}

/// 10. ── Campo de Texto Redondeado iOS ─────────────────────────────────
class IosTextField extends StatefulWidget {
  final TextEditingController controller;
  final String label;
  final String? placeholder;
  final IconData? prefixIcon;
  final bool obscureText;
  final TextInputType keyboardType;
  final String? Function(String?)? validator;
  final VoidCallback? onClear;
  final TextInputAction? textInputAction;
  final Iterable<String>? autofillHints;
  final ValueChanged<String>? onFieldSubmitted;

  const IosTextField({
    super.key,
    required this.controller,
    required this.label,
    this.placeholder,
    this.prefixIcon,
    this.obscureText = false,
    this.keyboardType = TextInputType.text,
    this.validator,
    this.onClear,
    this.textInputAction,
    this.autofillHints,
    this.onFieldSubmitted,
  });

  @override
  State<IosTextField> createState() => _IosTextFieldState();
}

class _IosTextFieldState extends State<IosTextField> {
  late bool _obscured;

  @override
  void initState() {
    super.initState();
    _obscured = widget.obscureText;
    widget.controller.addListener(_onTextChanged);
  }

  @override
  void didUpdateWidget(covariant IosTextField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onTextChanged);
      widget.controller.addListener(_onTextChanged);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onTextChanged);
    super.dispose();
  }

  void _onTextChanged() {
    // Refresca el botón de limpiar cuando cambia el texto.
    if (widget.onClear != null && mounted) setState(() {});
  }

  Widget? _buildSuffix() {
    if (widget.obscureText) {
      return IconButton(
        tooltip: _obscured ? 'Mostrar contraseña' : 'Ocultar contraseña',
        icon: Icon(
          _obscured ? CupertinoIcons.eye : CupertinoIcons.eye_slash,
          size: 22,
          color: IosTheme.labelSecondary,
        ),
        onPressed: () => setState(() => _obscured = !_obscured),
      );
    }
    if (widget.controller.text.isNotEmpty && widget.onClear != null) {
      return IconButton(
        tooltip: 'Borrar',
        icon: const Icon(CupertinoIcons.clear_thick_circled,
            size: 20, color: IosTheme.labelSecondary),
        onPressed: widget.onClear,
      );
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final borderColor = Colors.black.withValues(alpha: 0.28);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 6),
          child: Text(
            widget.label,
            style: IosTheme.footnote.copyWith(
              color: IosTheme.labelPrimary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        TextFormField(
          controller: widget.controller,
          obscureText: _obscured,
          keyboardType: widget.keyboardType,
          textInputAction: widget.textInputAction,
          autofillHints: widget.autofillHints,
          onFieldSubmitted: widget.onFieldSubmitted,
          validator: widget.validator,
          style: IosTheme.body,
          decoration: InputDecoration(
            hintText: widget.placeholder,
            hintStyle: IosTheme.subheadline.copyWith(color: IosTheme.labelTertiary),
            filled: true,
            fillColor: Colors.white,
            prefixIcon: widget.prefixIcon != null
                ? Icon(widget.prefixIcon, color: IosTheme.labelSecondary, size: 20)
                : null,
            suffixIcon: _buildSuffix(),
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(color: borderColor),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(color: borderColor),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(color: IosTheme.primaryEmerald, width: 2),
            ),
            errorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(color: IosTheme.systemRed),
            ),
            focusedErrorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(color: IosTheme.systemRed, width: 2),
            ),
          ),
        ),
      ],
    );
  }
}
