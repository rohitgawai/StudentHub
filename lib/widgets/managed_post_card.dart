import 'package:flutter/material.dart';
import '../config/app_config.dart';
import '../models/post_model.dart';
import '../utils/date_formatter.dart';
import 'app_image.dart';
import 'post_detail_modal.dart';

/// Management-first card for Host and Faculty dashboards.
///
/// Surfaces status badges, capacity/registration progress bars, compact
/// thumbnails, and integrated Preview / Registrants / Edit / Delete actions
/// inside a single cohesive container. Tapping the card opens the full post.
class ManagedPostCard extends StatelessWidget {
  final PostModel post;
  final AppConfig? config;
  final int? registrationCount;
  final bool isSaved;
  final bool isRegistered;
  final bool isCongratulated;
  final bool isLiked;
  final String? currentUserId;
  final VoidCallback? onToggleSave;
  final VoidCallback? onToggleRegister;
  final VoidCallback? onToggleCongratulate;
  final VoidCallback? onToggleLike;
  final VoidCallback? onTap;
  final VoidCallback? onRepost;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final VoidCallback? onViewRegistrants;

  const ManagedPostCard({
    super.key,
    required this.post,
    this.config,
    this.registrationCount,
    this.isSaved = false,
    this.isRegistered = false,
    this.isCongratulated = false,
    this.isLiked = false,
    this.currentUserId,
    this.onToggleSave,
    this.onToggleRegister,
    this.onToggleCongratulate,
    this.onToggleLike,
    this.onTap,
    this.onRepost,
    required this.onEdit,
    required this.onDelete,
    this.onViewRegistrants,
  });

  String? get _thumbnailSource {
    if (post.imageUrl != null && post.imageUrl!.trim().isNotEmpty) {
      return post.imageUrl;
    }
    if (post.imageUrls.isNotEmpty) {
      return post.imageUrls.first;
    }
    return null;
  }

  ({String label, Color color}) _categoryStyle() {
    switch (post.category) {
      case PostCategory.event:
        return (label: 'Event', color: const Color(0xFF4F46E5));
      case PostCategory.workshop:
        return (label: 'Workshop', color: const Color(0xFF7C3AED));
      case PostCategory.announcement:
        return (label: 'Notice', color: const Color(0xFF0284C7));
      case PostCategory.academic:
        return (label: 'Academic', color: const Color(0xFF0D9488));
      case PostCategory.achievement:
        return (label: 'Achievement', color: const Color(0xFFD97706));
      case PostCategory.gallery:
        return (label: 'Gallery', color: const Color(0xFF059669));
      case PostCategory.placement:
        return (label: 'Placement', color: const Color(0xFF2563EB));
      case PostCategory.urgent:
        return (label: 'Urgent', color: const Color(0xFFDC2626));
    }
  }

  ({String label, Color color})? _eventStatusBadge(int regCount) {
    if (!post.isEvent) return null;
    if (post.maxParticipants != null &&
        post.maxParticipants! > 0 &&
        regCount >= post.maxParticipants!) {
      return (label: 'Full', color: const Color(0xFFDC2626));
    }
    final dt = post.eventDate;
    if (dt == null) {
      return (label: 'Upcoming', color: const Color(0xFF4F46E5));
    }
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final eventDay = DateTime(dt.year, dt.month, dt.day);
    if (eventDay.isBefore(today)) {
      return (label: 'Ended', color: const Color(0xFF64748B));
    }
    if (eventDay == today) {
      return (label: 'Today', color: const Color(0xFF059669));
    }
    return (label: 'Upcoming', color: const Color(0xFF4F46E5));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final regCount = registrationCount ?? post.currentRegistrations;
    final catStyle = _categoryStyle();
    final eventStatus = _eventStatusBadge(regCount);
    final thumb = _thumbnailSource;
    final openPreview = onTap ?? () => PostDetailModal.show(context, post.id);

    final cardBg = isDark ? const Color(0xFF1E293B) : Colors.white;
    final borderColor =
        isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);
    final mutedText =
        isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 6, 16, 6),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor),
        boxShadow: isDark
            ? null
            : [
                BoxShadow(
                  color: const Color(0xFF0F172A).withValues(alpha: 0.04),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: openPreview,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Top metadata row: Category + Status/Flags + Timestamp
                    Row(
                      children: [
                        _BadgeChip(
                          label: catStyle.label,
                          color: catStyle.color,
                          isDark: isDark,
                        ),
                        if (eventStatus != null) ...[
                          const SizedBox(width: 6),
                          _BadgeChip(
                            label: eventStatus.label,
                            color: eventStatus.color,
                            isDark: isDark,
                          ),
                        ],
                        if (post.isUrgent &&
                            post.category != PostCategory.urgent) ...[
                          const SizedBox(width: 6),
                          _BadgeChip(
                            label: 'Urgent',
                            color: const Color(0xFFDC2626),
                            isDark: isDark,
                          ),
                        ],
                        if (post.isPinned) ...[
                          const SizedBox(width: 6),
                          _BadgeChip(
                            label: 'Pinned',
                            color: const Color(0xFFD97706),
                            isDark: isDark,
                          ),
                        ],
                        const Spacer(),
                        Text(
                          formatTimeAgo(post.timestamp),
                          style: TextStyle(
                            fontSize: 11.5,
                            color: mutedText,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),

                    // Title + Description + Optional Thumbnail
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                post.title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                  height: 1.25,
                                  color: isDark
                                      ? Colors.white
                                      : const Color(0xFF0F172A),
                                ),
                              ),
                              if (post.description.trim().isNotEmpty) ...[
                                const SizedBox(height: 4),
                                Text(
                                  post.description.trim(),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    height: 1.35,
                                    color: mutedText,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        if (thumb != null) ...[
                          const SizedBox(width: 12),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(10),
                            child: AppImage(
                              source: thumb,
                              width: 72,
                              height: 72,
                              fit: BoxFit.cover,
                            ),
                          ),
                        ],
                      ],
                    ),

                    const SizedBox(height: 12),

                    // Event Schedule & Capacity Progress OR Notice/Gallery Summary
                    if (post.isEvent) ...[
                      _EventDetailsBlock(
                        post: post,
                        regCount: regCount,
                        isDark: isDark,
                        mutedText: mutedText,
                      ),
                    ] else ...[
                      _NonEventSummaryBlock(
                        post: post,
                        isDark: isDark,
                        mutedText: mutedText,
                      ),
                    ],
                  ],
                ),
              ),

              Divider(height: 1, thickness: 1, color: borderColor),

              // Integrated Card Footer Actions
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                child: SizedBox(
                  width: double.infinity,
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                    if (onViewRegistrants != null)
                      TextButton.icon(
                        style: TextButton.styleFrom(
                          backgroundColor: const Color(0xFF312E81)
                              .withValues(alpha: isDark ? 0.35 : 0.08),
                          foregroundColor: isDark
                              ? const Color(0xFFA5B4FC)
                              : const Color(0xFF312E81),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                          visualDensity: VisualDensity.compact,
                        ),
                        onPressed: onViewRegistrants,
                        icon: const Icon(Icons.people_outline_rounded, size: 16),
                        label: Text(
                          'Registrants ($regCount)',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      )
                    else
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: (isDark
                                  ? Colors.white
                                  : const Color(0xFF0F172A))
                              .withValues(alpha: 0.05),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.visibility_outlined,
                              size: 16,
                              color: mutedText,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              '${post.effectiveViewCount} ${post.effectiveViewCount == 1 ? 'view' : 'views'}',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: mutedText,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (onRepost != null) ...[
                            TextButton.icon(
                              style: TextButton.styleFrom(
                                foregroundColor: isDark
                                    ? const Color(0xFF34D399)
                                    : Colors.teal.shade700,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 4,
                                ),
                                minimumSize: Size.zero,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                visualDensity: VisualDensity.compact,
                              ),
                              onPressed: onRepost,
                              icon: const Icon(Icons.repeat_rounded, size: 15),
                              label: const Text(
                                'Repost',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            const SizedBox(width: 2),
                          ],
                          TextButton.icon(
                            style: TextButton.styleFrom(
                              foregroundColor: isDark
                                  ? const Color(0xFF60A5FA)
                                  : Colors.blue.shade700,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 4,
                              ),
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              visualDensity: VisualDensity.compact,
                            ),
                            onPressed: onEdit,
                            icon: const Icon(Icons.edit_outlined, size: 15),
                            label: const Text(
                              'Edit',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          const SizedBox(width: 2),
                          TextButton.icon(
                            style: TextButton.styleFrom(
                              foregroundColor: isDark
                                  ? const Color(0xFFF87171)
                                  : Colors.red.shade600,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 4,
                              ),
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              visualDensity: VisualDensity.compact,
                            ),
                            onPressed: onDelete,
                            icon: const Icon(Icons.delete_outline_rounded, size: 15),
                            label: const Text(
                              'Delete',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BadgeChip extends StatelessWidget {
  final String label;
  final Color color;
  final bool isDark;

  const _BadgeChip({
    required this.label,
    required this.color,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: isDark ? 0.22 : 0.1),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: isDark ? color.withValues(alpha: 0.9) : color,
        ),
      ),
    );
  }
}

class _EventDetailsBlock extends StatelessWidget {
  final PostModel post;
  final int regCount;
  final bool isDark;
  final Color mutedText;

  const _EventDetailsBlock({
    required this.post,
    required this.regCount,
    required this.isDark,
    required this.mutedText,
  });

  @override
  Widget build(BuildContext context) {
    final max = post.maxParticipants;
    final hasCap = max != null && max > 0;
    final ratio = hasCap ? (regCount / max).clamp(0.0, 1.0) : 0.0;
    final pct = hasCap ? (ratio * 100).round() : 0;

    final barColor = ratio >= 1.0
        ? const Color(0xFFDC2626)
        : ratio >= 0.8
            ? const Color(0xFFD97706)
            : const Color(0xFF4F46E5);

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (post.eventDate != null || (post.venue?.trim().isNotEmpty ?? false))
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Wrap(
                spacing: 12,
                runSpacing: 4,
                children: [
                  if (post.eventDate != null)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.calendar_today_rounded,
                            size: 13, color: mutedText),
                        const SizedBox(width: 5),
                        Text(
                          formatEventDateTime(post.eventDate!),
                          style: TextStyle(
                            fontSize: 11.5,
                            color: mutedText,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  if (post.venue != null && post.venue!.trim().isNotEmpty)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.location_on_outlined,
                            size: 13, color: mutedText),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            post.venue!.trim(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11.5,
                              color: mutedText,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          if (hasCap) ...[
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '$regCount / $max seats filled',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: isDark ? Colors.white70 : const Color(0xFF334155),
                  ),
                ),
                Text(
                  '$pct%',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: barColor,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 5),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: ratio,
                minHeight: 6,
                backgroundColor:
                    isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
                valueColor: AlwaysStoppedAnimation<Color>(barColor),
              ),
            ),
          ] else
            Row(
              children: [
                Icon(Icons.people_alt_outlined, size: 14, color: barColor),
                const SizedBox(width: 6),
                Text(
                  '$regCount registered • Open capacity',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: isDark ? Colors.white70 : const Color(0xFF334155),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _NonEventSummaryBlock extends StatelessWidget {
  final PostModel post;
  final bool isDark;
  final Color mutedText;

  const _NonEventSummaryBlock({
    required this.post,
    required this.isDark,
    required this.mutedText,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Flexible(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              post.targetYear != null && post.targetYear!.trim().isNotEmpty
                  ? '${post.department} • ${post.targetYear}'
                  : post.department,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: mutedText,
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Icon(Icons.favorite_outline_rounded, size: 14, color: mutedText),
        const SizedBox(width: 3),
        Text(
          '${post.likeCount}',
          style: TextStyle(fontSize: 11.5, color: mutedText),
        ),
        const SizedBox(width: 10),
        Icon(Icons.bookmark_border_rounded, size: 14, color: mutedText),
        const SizedBox(width: 3),
        Text(
          '${post.saveCount}',
          style: TextStyle(fontSize: 11.5, color: mutedText),
        ),
        if (post.category == PostCategory.gallery) ...[
          const SizedBox(width: 10),
          Icon(Icons.photo_library_outlined, size: 14, color: mutedText),
          const SizedBox(width: 3),
          Text(
            '${post.imageUrls.length}',
            style: TextStyle(fontSize: 11.5, color: mutedText),
          ),
        ],
      ],
    );
  }
}
