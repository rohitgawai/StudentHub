import 'package:flutter/material.dart';
import '../theme/admin_theme.dart';

/// Flat chroma-lifted surface card with 1px hairline border and zero drop shadows.
class AdminSurfaceCard extends StatefulWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? color;
  final Color? borderColor;
  final VoidCallback? onTap;
  final double radius;

  const AdminSurfaceCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.color,
    this.borderColor,
    this.onTap,
    this.radius = AdminTheme.radiusCard,
  });

  @override
  State<AdminSurfaceCard> createState() => _AdminSurfaceCardState();
}

class _AdminSurfaceCardState extends State<AdminSurfaceCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final interactive = widget.onTap != null;
    final bg = widget.color ?? AdminTheme.canvasCard;
    final border = _hovered && interactive
        ? AdminTheme.hairlineStrong
        : (widget.borderColor ?? AdminTheme.hairline);

    final card = AnimatedContainer(
      duration: const Duration(milliseconds: 140),
      curve: Curves.easeOut,
      padding: widget.padding,
      decoration: BoxDecoration(
        color: _hovered && interactive ? AdminTheme.canvasSoft : bg,
        borderRadius: BorderRadius.circular(widget.radius),
        border: Border.all(color: border, width: 1),
      ),
      child: widget.child,
    );

    if (!interactive) return card;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: card,
      ),
    );
  }
}

/// Square icon container (`#3d1f8a` default) from GitHub-Features `icon-badge`.
class AdminIconBadge extends StatelessWidget {
  final IconData icon;
  final Color? backgroundColor;
  final Color iconColor;
  final double size;
  final double iconSize;

  const AdminIconBadge({
    super.key,
    required this.icon,
    this.backgroundColor,
    this.iconColor = AdminTheme.ink,
    this.size = 40,
    this.iconSize = 20,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: backgroundColor ?? AdminTheme.purpleIconBg,
        borderRadius: BorderRadius.circular(AdminTheme.radiusCard),
      ),
      child: Icon(icon, color: iconColor, size: iconSize),
    );
  }
}

/// Compact pill label from GitHub-Features `badge-label`.
class AdminStatusBadge extends StatelessWidget {
  final String label;
  final Color color;
  final IconData? icon;
  final bool dot;

  const AdminStatusBadge({
    super.key,
    required this.label,
    this.color = AdminTheme.mute,
    this.icon,
    this.dot = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(9999),
        border: Border.all(color: color.withValues(alpha: 0.35), width: 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (dot) ...[
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
            const SizedBox(width: 6),
          ] else if (icon != null) ...[
            Icon(icon, size: 12, color: color),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: AdminTheme.sans(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: color,
              height: 1.2,
            ),
          ),
        ],
      ),
    );
  }
}

/// Consistent section eyebrow label (`caption-label`).
class AdminSectionLabel extends StatelessWidget {
  final String text;
  const AdminSectionLabel(this.text, {super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 10, top: 14, bottom: 6),
      child: Text(
        text.toUpperCase(),
        style: AdminTheme.sans(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: AdminTheme.mute,
          letterSpacing: 0.6,
        ),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }
}

/// Standard page header row used at the top of admin screens.
class AdminPageHeader extends StatelessWidget {
  final String title;
  final String subtitle;
  final Widget? trailing;

  const AdminPageHeader({
    super.key,
    required this.title,
    required this.subtitle,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final isNarrow = MediaQuery.of(context).size.width < 600;
    if (isNarrow && trailing != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: AdminTheme.sans(
              fontSize: 22,
              fontWeight: FontWeight.w600,
              color: AdminTheme.ink,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            style: AdminTheme.sans(fontSize: 13, color: AdminTheme.mute),
          ),
          const SizedBox(height: 12),
          trailing!,
        ],
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: AdminTheme.sans(
                  fontSize: 24,
                  fontWeight: FontWeight.w600,
                  color: AdminTheme.ink,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                subtitle,
                style: AdminTheme.sans(fontSize: 13, color: AdminTheme.mute),
              ),
            ],
          ),
        ),
        if (trailing != null) ...[
          const SizedBox(width: 16),
          trailing!,
        ],
      ],
    );
  }
}

/// Empty state card matching `ex-empty-state-card`.
class AdminEmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? action;

  const AdminEmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.action,
  });

  @override
  Widget build(BuildContext context) {
    return AdminSurfaceCard(
      color: AdminTheme.canvasSoft,
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 48),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AdminIconBadge(
              icon: icon,
              backgroundColor: AdminTheme.canvasRaised,
              iconColor: AdminTheme.mute,
              size: 48,
              iconSize: 24,
            ),
            const SizedBox(height: 14),
            Text(
              title,
              style: AdminTheme.sans(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: AdminTheme.ink,
              ),
              textAlign: TextAlign.center,
            ),
            if (subtitle != null) ...[
              const SizedBox(height: 6),
              Text(
                subtitle!,
                style: AdminTheme.sans(fontSize: 13, color: AdminTheme.mute),
                textAlign: TextAlign.center,
              ),
            ],
            if (action != null) ...[
              const SizedBox(height: 18),
              action!,
            ],
          ],
        ),
      ),
    );
  }
}
