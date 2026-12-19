import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import '../models/reported_content_model.dart';
import '../services/admin_supabase_service.dart';
import '../theme/admin_theme.dart';
import '../widgets/admin_components.dart';

class ContentModerationScreen extends StatefulWidget {
  const ContentModerationScreen({super.key});

  @override
  State<ContentModerationScreen> createState() => _ContentModerationScreenState();
}

class _ContentModerationScreenState extends State<ContentModerationScreen> {
  bool _showHistory = false;

  void _showFeedback(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message, style: const TextStyle(fontWeight: FontWeight.w600)),
        backgroundColor: isError ? AdminTheme.statusDanger : AdminTheme.statusOnline,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _showWarnDialog(
    AdminSupabaseService service,
    ReportedContentModel report, {
    required bool deleteAfterWarn,
  }) async {
    final controller = TextEditingController(
      text:
          'Your post was flagged for "${report.reportReason}". Please ensure future posts follow StudentHub community guidelines.',
    );
    bool submitting = false;

    await showDialog<void>(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          return AlertDialog(
            backgroundColor: AdminTheme.surfaceCard,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
              side: const BorderSide(color: AdminTheme.borderDark),
            ),
            title: Row(
              children: [
                Icon(
                  deleteAfterWarn ? Icons.gavel_rounded : Icons.warning_amber_rounded,
                  color: deleteAfterWarn ? AdminTheme.statusDanger : Colors.amber,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    deleteAfterWarn
                        ? 'Warn Author & Delete Post'
                        : 'Warn Host / Faculty',
                    style: GoogleFonts.plusJakartaSans(
                      color: AdminTheme.ink,
                      fontWeight: FontWeight.w600,
                      fontSize: 18,
                    ),
                  ),
                ),
              ],
            ),
            content: SizedBox(
              width: 440,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Recipient: ${report.authorName}',
                    style: GoogleFonts.plusJakartaSans(
                      color: AdminTheme.primaryLight,
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: controller,
                    maxLines: 4,
                    enabled: !submitting,
                    style: GoogleFonts.plusJakartaSans(color: AdminTheme.ink, fontSize: 13),
                    decoration: InputDecoration(
                      labelText: 'Warning Message',
                      labelStyle: GoogleFonts.plusJakartaSans(color: AdminTheme.textMuted),
                      filled: true,
                      fillColor: AdminTheme.bgDark,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(6),
                        borderSide: const BorderSide(color: AdminTheme.borderDark),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: submitting ? null : () => Navigator.of(dialogCtx).pop(),
                child: const Text('Cancel'),
              ),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: deleteAfterWarn
                      ? AdminTheme.statusDanger
                      : Colors.amber.shade700,
                  foregroundColor: AdminTheme.ink,
                ),
                onPressed: submitting
                    ? null
                    : () async {
                        final msg = controller.text.trim();
                        if (msg.isEmpty) return;
                        setDialogState(() => submitting = true);
                        final ok = deleteAfterWarn
                            ? await service.warnAndDeletePost(
                                postId: report.postId,
                                reportId: report.id,
                                authorId: report.authorId,
                                authorName: report.authorName,
                                warningMessage: msg,
                              )
                            : await service.warnAuthor(
                                authorId: report.authorId,
                                authorName: report.authorName,
                                reportId: report.id,
                                warningMessage: msg,
                              );
                        if (dialogCtx.mounted) Navigator.of(dialogCtx).pop();
                        _showFeedback(
                          ok
                              ? (deleteAfterWarn
                                  ? 'Warning sent and post removed.'
                                  : 'Warning sent to ${report.authorName}.')
                              : 'Action failed. Please try again.',
                          isError: !ok,
                        );
                      },
                icon: submitting
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AdminTheme.ink,
                        ),
                      )
                    : Icon(
                        deleteAfterWarn
                            ? Icons.delete_forever_rounded
                            : Icons.send_rounded,
                        size: 18,
                      ),
                label: Text(
                  deleteAfterWarn ? 'Warn & Delete Post' : 'Send Warning',
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _confirmDeleteOnly(
    AdminSupabaseService service,
    ReportedContentModel report,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: AdminTheme.surfaceCard,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: const BorderSide(color: AdminTheme.borderDark),
        ),
        title: Text(
          'Remove Post from App?',
          style: GoogleFonts.plusJakartaSans(
            color: AdminTheme.ink,
            fontWeight: FontWeight.w600,
          ),
        ),
        content: Text(
          'This will permanently delete the reported post by ${report.authorName} from StudentHub.',
          style: GoogleFonts.plusJakartaSans(color: AdminTheme.textMuted, fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AdminTheme.statusDanger,
              foregroundColor: AdminTheme.ink,
            ),
            onPressed: () => Navigator.of(dialogCtx).pop(true),
            child: const Text('Remove Post'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      final ok = await service.deletePost(report.postId, report.id);
      _showFeedback(
        ok ? 'Post removed from app.' : 'Failed to remove post.',
        isError: !ok,
      );
    }
  }

  String _formatDate(DateTime dt) {
    final local = dt.toLocal();
    final month = local.month.toString().padLeft(2, '0');
    final day = local.day.toString().padLeft(2, '0');
    final hour = local.hour.toString().padLeft(2, '0');
    final min = local.minute.toString().padLeft(2, '0');
    return '${local.year}-$month-$day $hour:$min';
  }

  @override
  Widget build(BuildContext context) {
    final service = Provider.of<AdminSupabaseService>(context);

    final pendingReports =
        service.reportedPosts.where((r) => r.status == 'pending').toList();
    final historyReports =
        service.reportedPosts.where((r) => r.status != 'pending').toList();
    final displayedReports = _showHistory ? historyReports : pendingReports;

    final isDesktop = MediaQuery.of(context).size.width >= 900;

    return Padding(
      padding: EdgeInsets.all(isDesktop ? 28 : 16),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1280),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AdminPageHeader(
                title: 'Content moderation',
                subtitle:
                    'Review flagged posts, warn hosts or faculty, or remove violating content.',
                trailing: Container(
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    color: AdminTheme.canvasSoft,
                    borderRadius:
                        BorderRadius.circular(AdminTheme.radiusButton),
                    border: Border.all(color: AdminTheme.hairline),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _segTab(
                        label: 'Pending (${pendingReports.length})',
                        selected: !_showHistory,
                        onTap: () => setState(() => _showHistory = false),
                      ),
                      _segTab(
                        label: 'History (${historyReports.length})',
                        selected: _showHistory,
                        onTap: () => setState(() => _showHistory = true),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 22),
              Expanded(
                child: displayedReports.isEmpty
                    ? AdminEmptyState(
                        icon: _showHistory
                            ? Icons.history_rounded
                            : Icons.verified_user_outlined,
                        title: _showHistory
                            ? 'No moderation history yet'
                            : 'No flagged posts awaiting review',
                        subtitle: _showHistory
                            ? 'Resolved, warned, and dismissed reports will appear here.'
                            : 'All student reports have been resolved.',
                      )
                    : ListView.builder(
                    itemCount: displayedReports.length,
                    itemBuilder: (context, index) {
                      final report = displayedReports[index];
                      final isPending = report.status == 'pending';

                      return Container(
                        margin: const EdgeInsets.only(bottom: 16),
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          color: AdminTheme.surfaceCard,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: AdminTheme.borderDark),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: 12,
                              runSpacing: 8,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(Icons.report_problem_rounded,
                                        color: AdminTheme.statusDanger,
                                        size: 20),
                                    const SizedBox(width: 8),
                                    Text(
                                      'Reason: ${report.reportReason}',
                                      style: GoogleFonts.plusJakartaSans(
                                        color: AdminTheme.statusDanger,
                                        fontWeight: FontWeight.w600,
                                        fontSize: 13,
                                      ),
                                    ),
                                  ],
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: AdminTheme.bgDark,
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(
                                        color: AdminTheme.borderDark),
                                  ),
                                  child: Text(
                                    report.status.toUpperCase(),
                                    style: GoogleFonts.plusJakartaSans(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                      color: isPending
                                          ? Colors.amber
                                          : AdminTheme.statusOnline,
                                    ),
                                  ),
                                ),
                                Text(
                                  'Reported by: ${report.reporterName} • ${_formatDate(report.createdAt)}',
                                  style: GoogleFonts.plusJakartaSans(
                                      color: AdminTheme.textMuted,
                                      fontSize: 12),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(16),
                              decoration: BoxDecoration(
                                color: AdminTheme.bgDark,
                                borderRadius: BorderRadius.circular(6),
                                border:
                                    Border.all(color: AdminTheme.borderDark),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Author: ${report.authorName}${report.authorId.isNotEmpty ? ' (ID: ${report.authorId})' : ''}',
                                    style: GoogleFonts.plusJakartaSans(
                                        color: AdminTheme.primaryLight,
                                        fontWeight: FontWeight.w600,
                                        fontSize: 12),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    report.postContent,
                                    style: GoogleFonts.plusJakartaSans(
                                        color: AdminTheme.ink, fontSize: 14),
                                  ),
                                ],
                              ),
                            ),
                            if (isPending) ...[
                              const SizedBox(height: 16),
                              Wrap(
                                alignment: WrapAlignment.end,
                                spacing: 10,
                                runSpacing: 10,
                                children: [
                                  OutlinedButton.icon(
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: AdminTheme.textMuted,
                                      side: const BorderSide(
                                          color: AdminTheme.borderDark),
                                    ),
                                    onPressed: () async {
                                      final ok = await service
                                          .dismissReport(report.id);
                                      _showFeedback(
                                        ok
                                            ? 'Report dismissed.'
                                            : 'Failed to dismiss report.',
                                        isError: !ok,
                                      );
                                    },
                                    icon: const Icon(Icons.close_rounded,
                                        size: 18),
                                    label: const Text('Dismiss'),
                                  ),
                                  OutlinedButton.icon(
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: Colors.amber,
                                      side: BorderSide(
                                          color: Colors.amber
                                              .withValues(alpha: 0.5)),
                                    ),
                                    onPressed: () => _showWarnDialog(
                                      service,
                                      report,
                                      deleteAfterWarn: false,
                                    ),
                                    icon: const Icon(
                                        Icons.warning_amber_rounded,
                                        size: 18),
                                    label: const Text('Warn Host / Faculty'),
                                  ),
                                  ElevatedButton.icon(
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor:
                                          AdminTheme.statusDanger,
                                      foregroundColor: AdminTheme.ink,
                                    ),
                                    onPressed: () =>
                                        _confirmDeleteOnly(service, report),
                                    icon: const Icon(
                                        Icons.delete_outline_rounded,
                                        size: 18),
                                    label: const Text('Remove Post'),
                                  ),
                                  ElevatedButton.icon(
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: Colors.red.shade900,
                                      foregroundColor: AdminTheme.ink,
                                    ),
                                    onPressed: () => _showWarnDialog(
                                      service,
                                      report,
                                      deleteAfterWarn: true,
                                    ),
                                    icon: const Icon(
                                        Icons.delete_forever_rounded,
                                        size: 18),
                                    label: const Text('Warn & Delete'),
                                  ),
                                ],
                              ),
                            ],
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    ),
    ),
    );
  }

  Widget _segTab({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? AdminTheme.canvasRaised : Colors.transparent,
          borderRadius: BorderRadius.circular(4),
        ),
        child: Text(
          label,
          style: AdminTheme.sans(
            fontSize: 12,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
            color: selected ? AdminTheme.ink : AdminTheme.mute,
          ),
        ),
      ),
    );
  }
}
