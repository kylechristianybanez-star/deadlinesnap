import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/app_strings.dart';
import '../theme/app_colors.dart';

/// Restrained futuristic glassmorphic surface card with optional gradient,
/// neon border glow, and tactile press-scale feedback.
class GlassCard extends StatefulWidget {
  const GlassCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.margin,
    this.borderColor,
    this.gradient,
    this.glowColor,
    this.onTap,
    this.semanticLabel,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;
  final Color? borderColor;
  final Gradient? gradient;
  final Color? glowColor;
  final VoidCallback? onTap;
  final String? semanticLabel;

  @override
  State<GlassCard> createState() => _GlassCardState();
}

class _GlassCardState extends State<GlassCard> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final bg = isDark
        ? theme.colorScheme.surface.withValues(alpha: 0.90)
        : theme.colorScheme.surface;
    final border =
        widget.borderColor ??
        (isDark
            ? Colors.white.withValues(alpha: 0.11)
            : theme.colorScheme.outline);

    Widget content = AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      margin: widget.margin,
      decoration: BoxDecoration(
        color: widget.gradient == null ? bg : null,
        gradient: widget.gradient,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: _pressed && widget.onTap != null
              ? (widget.glowColor ?? theme.colorScheme.secondary).withValues(
                  alpha: 0.65,
                )
              : border,
        ),
        boxShadow: isDark
            ? [
                BoxShadow(
                  color: (widget.glowColor ?? Colors.black).withValues(
                    alpha: widget.glowColor != null ? 0.18 : 0.24,
                  ),
                  blurRadius: widget.glowColor != null ? 18 : 14,
                  offset: const Offset(0, 6),
                ),
              ]
            : [
                BoxShadow(
                  color: (widget.glowColor ?? Colors.black).withValues(
                    alpha: widget.glowColor != null ? 0.12 : 0.05,
                  ),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
      ),
      child: widget.onTap == null
          ? Padding(padding: widget.padding, child: widget.child)
          : Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(18),
                onHighlightChanged: (v) {
                  if (mounted) setState(() => _pressed = v);
                },
                onTap: widget.onTap,
                child: Padding(padding: widget.padding, child: widget.child),
              ),
            ),
    );

    if (widget.onTap != null) {
      content = AnimatedScale(
        scale: _pressed ? 0.985 : 1.0,
        duration: const Duration(milliseconds: 120),
        curve: Curves.easeOutCubic,
        child: content,
      );
    }

    if (widget.semanticLabel != null) {
      content = Semantics(
        button: widget.onTap != null,
        label: widget.semanticLabel,
        child: content,
      );
    }

    return content;
  }
}

/// Finite, test-safe staggered fade + slide-up entrance reveal animation.
class AnimatedReveal extends StatelessWidget {
  const AnimatedReveal({
    super.key,
    required this.child,
    this.index = 0,
    this.enabled = true,
  });

  final Widget child;
  final int index;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    if (!enabled) return child;
    final delayFraction = (index.clamp(0, 6) * 0.08);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.0, end: 1.0),
      duration: Duration(milliseconds: 240 + (index.clamp(0, 6) * 30)),
      curve: Curves.easeOutCubic,
      builder: (context, value, _) {
        final t = delayFraction >= 1.0
            ? value
            : ((value - delayFraction * 0.4) / (1.0 - delayFraction * 0.4))
                  .clamp(0.0, 1.0);
        return Opacity(
          opacity: t,
          child: Transform.translate(
            offset: Offset(0, (1.0 - t) * 10),
            child: child,
          ),
        );
      },
    );
  }
}

/// Rolling animated PHP currency label formatting exact centavos.
class AnimatedPhpText extends StatelessWidget {
  const AnimatedPhpText({
    super.key,
    required this.centavos,
    this.style,
    this.prefix = '',
  });

  final int centavos;
  final TextStyle? style;
  final String prefix;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: centavos.toDouble()),
      duration: const Duration(milliseconds: 380),
      curve: Curves.easeOutCubic,
      builder: (context, v, _) {
        return Text(
          '$prefix${AppStrings.formatPhpFromCentavos(v.round())}',
          style: style,
        );
      },
    );
  }
}

/// Neon-bordered futuristic gradient hero container.
class FuturisticHeroBanner extends StatelessWidget {
  const FuturisticHeroBanner({
    super.key,
    required this.child,
    this.colors,
    this.padding = const EdgeInsets.all(18),
  });

  final Widget child;
  final List<Color>? colors;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final palette =
        colors ?? const [Color(0xFF4C1D95), Color(0xFF1D4ED8), Color(0xFF0E7490)];
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: palette,
        ),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: AppColors.cyan.withValues(alpha: 0.38),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: palette.first.withValues(alpha: 0.30),
            blurRadius: 22,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: child,
    );
  }
}

/// Futuristic metric stat box with glowing icon badge and accent border.
class FuturisticStatBox extends StatelessWidget {
  const FuturisticStatBox({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    required this.accent,
    this.subtitle,
    this.onTap,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color accent;
  final String? subtitle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 135;
        final iconBadge = Container(
          padding: EdgeInsets.all(compact ? 6 : 8),
          decoration: BoxDecoration(
            color: accent.withValues(alpha: 0.18),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: accent.withValues(alpha: 0.35)),
          ),
          child: Icon(icon, color: accent, size: compact ? 16 : 18),
        );
        final labelText = Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.labelMedium,
        );
        final valueBox = FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            value,
            maxLines: 1,
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
              color: accent,
              fontWeight: FontWeight.w700,
            ),
          ),
        );

        return GlassCard(
          onTap: onTap,
          borderColor: accent.withValues(alpha: 0.38),
          glowColor: accent,
          padding: EdgeInsets.all(compact ? 10 : 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (compact) ...[
                iconBadge,
                const SizedBox(height: 6),
                labelText,
              ] else
                Row(
                  children: [
                    iconBadge,
                    const SizedBox(width: 8),
                    Expanded(child: labelText),
                  ],
                ),
              SizedBox(height: compact ? 6 : 10),
              valueBox,
              if (subtitle != null) ...[
                const SizedBox(height: 2),
                Text(
                  subtitle!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

/// Dark IDE-styled monospace code block with line numbers and copy button.
class CodeSnippetBox extends StatelessWidget {
  const CodeSnippetBox({
    super.key,
    required this.code,
    this.language = 'CODE',
  });

  final String code;
  final String language;

  @override
  Widget build(BuildContext context) {
    final lines = code.trimRight().split('\n');
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFF0B1120),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.cyan.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.04),
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(13),
              ),
              border: Border(
                bottom: BorderSide(
                  color: Colors.white.withValues(alpha: 0.08),
                ),
              ),
            ),
            child: Row(
              children: [
                const _Dot(color: Color(0xFFFB7185)),
                const SizedBox(width: 5),
                const _Dot(color: Color(0xFFFBBF24)),
                const SizedBox(width: 5),
                const _Dot(color: Color(0xFF34D399)),
                const SizedBox(width: 10),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.cyan.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    language.toUpperCase(),
                    style: const TextStyle(
                      color: AppColors.cyan,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.5,
                    ),
                  ),
                ),
                const Spacer(),
                IconButton(
                  tooltip: 'Copy Code',
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 32,
                    minHeight: 32,
                  ),
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: code));
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Code copied to clipboard.')),
                    );
                  },
                  icon: const Icon(
                    Icons.copy_rounded,
                    size: 16,
                    color: AppColors.slateMuted,
                  ),
                ),
              ],
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (int i = 0; i < lines.length; i++)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: 26,
                        child: Text(
                          '${i + 1}',
                          style: TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 12,
                            color: Colors.white.withValues(alpha: 0.35),
                          ),
                        ),
                      ),
                      SelectableText(
                        lines[i],
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 13,
                          height: 1.45,
                          color: Color(0xFFE2E8F0),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Dot extends StatelessWidget {
  const _Dot({required this.color});
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 9,
      height: 9,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );
  }
}

/// Futuristic glowing dialog/modal header banner with icon badge.
class FuturisticDialogHeader extends StatelessWidget {
  const FuturisticDialogHeader({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.accent = AppColors.cyan,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            accent.withValues(alpha: 0.20),
            AppColors.violet.withValues(alpha: 0.14),
          ],
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: accent.withValues(alpha: 0.38)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.22),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: accent, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: Theme.of(context).textTheme.titleMedium),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(subtitle!, style: Theme.of(context).textTheme.bodySmall),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Futuristic grouped form box with neon left/outer accent border.
class FuturisticFormSection extends StatelessWidget {
  const FuturisticFormSection({
    super.key,
    required this.label,
    required this.child,
    this.accent = AppColors.cyan,
  });

  final String label;
  final Widget child;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Theme.of(
          context,
        ).colorScheme.surfaceContainerHighest.withValues(alpha: 0.30),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: accent.withValues(alpha: 0.28)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
              color: accent,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          child,
        ],
      ),
    );
  }
}

/// Reusable futuristic confirmation dialog for destructive deletes/clears.
Future<bool> showConfirmDeleteDialog(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = 'Delete',
  Color accent = AppColors.coral,
}) async {
  final res = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      titlePadding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
      title: FuturisticDialogHeader(
        icon: Icons.warning_amber_rounded,
        title: title,
        accent: accent,
      ),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton.icon(
          style: FilledButton.styleFrom(backgroundColor: accent),
          icon: const Icon(Icons.delete_outline_rounded),
          onPressed: () => Navigator.of(ctx).pop(true),
          label: Text(confirmLabel),
        ),
      ],
    ),
  );
  return res == true;
}
