import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../models/admin_user_model.dart';
import '../services/admin_supabase_service.dart';
import '../theme/admin_theme.dart';

class AnalyticsScreen extends StatefulWidget {
  const AnalyticsScreen({super.key});

  @override
  State<AnalyticsScreen> createState() => _AnalyticsScreenState();
}

class _AnalyticsScreenState extends State<AnalyticsScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final service = Provider.of<AdminSupabaseService>(context, listen: false);
      service.fetchAnalytics();
    });
  }

  @override
  Widget build(BuildContext context) {
    final service = Provider.of<AdminSupabaseService>(context);
    final summary = service.analyticsSummary;
    final users = service.allUsers.where((u) => !u.isDeleted).toList();
    final width = MediaQuery.of(context).size.width;
    final isDesktop = width >= 900;
    final isMobile = width < 600;

    final now = DateTime.now();
    final sevenDaysAgo = now.subtract(const Duration(days: 7));
    final oneDayAgo = now.subtract(const Duration(hours: 24));

    int active24h = 0;
    int newSignups7d = 0;
    int verifiedCount = 0;
    final Map<String, int> byBranch = {};
    final Map<String, int> byYear = {};
    final Map<String, int> byRole = {};
    final Map<String, int> dailySignups = {};

    for (int i = 6; i >= 0; i--) {
      final d = now.subtract(Duration(days: i));
      final key =
          '${d.month.toString().padLeft(2, '0')}/${d.day.toString().padLeft(2, '0')}';
      dailySignups[key] = 0;
    }

    for (final AdminUserModel u in users) {
      if (u.isVerifiedStudent) verifiedCount++;
      if (u.lastSeen != null && u.lastSeen!.isAfter(oneDayAgo)) {
        active24h++;
      }
      if (u.createdAt != null && u.createdAt!.isAfter(sevenDaysAgo)) {
        newSignups7d++;
      }
      if (u.createdAt != null) {
        final local = u.createdAt!.toLocal();
        final key =
            '${local.month.toString().padLeft(2, '0')}/${local.day.toString().padLeft(2, '0')}';
        if (dailySignups.containsKey(key)) {
          dailySignups[key] = (dailySignups[key] ?? 0) + 1;
        }
      }

      final branch = (u.branch?.trim().isNotEmpty == true)
          ? u.branch!.trim()
          : 'Unspecified';
      byBranch[branch] = (byBranch[branch] ?? 0) + 1;

      final year = (u.year?.trim().isNotEmpty == true)
          ? u.year!.trim()
          : 'Unspecified';
      byYear[year] = (byYear[year] ?? 0) + 1;

      final role = u.role.isNotEmpty ? u.role : 'student';
      byRole[role] = (byRole[role] ?? 0) + 1;
    }

    return SingleChildScrollView(
      padding: EdgeInsets.all(isDesktop ? 24.0 : 16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AdminTheme.primary.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.insights_rounded,
                  color: AdminTheme.primaryLight,
                  size: 24,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Campus & Community Analytics',
                      style: GoogleFonts.outfit(
                        fontSize: isDesktop ? 20 : 18,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                    Text(
                      summary != null
                          ? 'Live Supabase data · Updated ${DateFormat('hh:mm a').format(summary.refreshedAt)}'
                          : 'Aggregating Supabase community data...',
                      style: GoogleFonts.inter(
                        color: AdminTheme.textMuted,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              ElevatedButton.icon(
                onPressed: service.isLoadingAnalytics
                    ? null
                    : () {
                        service.fetchUsers();
                        service.fetchAnalytics();
                      },
                style: ElevatedButton.styleFrom(
                  backgroundColor: AdminTheme.surfaceCard,
                  foregroundColor: Colors.white,
                  side: const BorderSide(color: AdminTheme.borderDark),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                icon: service.isLoadingAnalytics
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.refresh_rounded, size: 18),
                label: Text(
                  'Refresh',
                  style: GoogleFonts.inter(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),

          // KPI Cards
          GridView.count(
            crossAxisCount: isDesktop ? 4 : (isMobile ? 1 : 2),
            crossAxisSpacing: 14,
            mainAxisSpacing: 14,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            childAspectRatio: isDesktop ? 1.6 : (isMobile ? 2.5 : 1.4),
            children: [
              _kpiCard(
                title: 'Active (24h)',
                value: '$active24h',
                subtitle: '${service.onlineUsers.length} live right now',
                icon: Icons.bolt_rounded,
                color: AdminTheme.statusOnline,
              ),
              _kpiCard(
                title: 'Students (${users.length})',
                value: '+$newSignups7d',
                subtitle: 'New in 7d · $verifiedCount verified',
                icon: Icons.group_add_rounded,
                color: AdminTheme.statusVerified,
              ),
              _kpiCard(
                title: 'Posts & Events',
                value: '${summary?.totalPosts ?? 0}',
                subtitle: '${summary?.totalLikes ?? 0} total appreciations',
                icon: Icons.article_rounded,
                color: AdminTheme.accentPurple,
              ),
              _kpiCard(
                title: 'Form Submissions',
                value: '${summary?.totalFormSubmissions ?? 0}',
                subtitle: '+${summary?.submissionsLast7Days ?? 0} in last 7 days',
                icon: Icons.assignment_turned_in_rounded,
                color: AdminTheme.accentCyan,
              ),
            ],
          ),
          const SizedBox(height: 24),

          // 7-Day Activity Charts
          LayoutBuilder(
            builder: (context, constraints) {
              final twoCols = constraints.maxWidth >= 820;
              final signupsChart = _buildDailyBarCard(
                title: 'New Signups (Last 7 Days)',
                data: dailySignups,
                barColor: AdminTheme.statusVerified,
              );
              final postsChart = _buildDailyBarCard(
                title: 'Posts & Events Created (Last 7 Days)',
                data: summary?.dailyPosts ?? const {},
                barColor: AdminTheme.accentPurple,
              );
              if (twoCols) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: signupsChart),
                    const SizedBox(width: 16),
                    Expanded(child: postsChart),
                  ],
                );
              }
              return Column(
                children: [
                  signupsChart,
                  const SizedBox(height: 16),
                  postsChart,
                ],
              );
            },
          ),
          const SizedBox(height: 20),

          // Distribution Breakdowns
          LayoutBuilder(
            builder: (context, constraints) {
              final twoCols = constraints.maxWidth >= 820;
              final branchCard = _buildBreakdownCard(
                title: 'Students by Department',
                counts: byBranch,
                total: users.length,
                color: AdminTheme.accentCyan,
              );
              final categoryCard = _buildBreakdownCard(
                title: 'Posts by Category',
                counts: summary?.postsByCategory ?? const {},
                total: summary?.totalPosts ?? 0,
                color: AdminTheme.primaryLight,
              );
              final yearCard = _buildBreakdownCard(
                title: 'Students by Academic Year',
                counts: byYear,
                total: users.length,
                color: AdminTheme.statusOnline,
              );
              final roleCard = _buildBreakdownCard(
                title: 'Community Roles',
                counts: byRole,
                total: users.length,
                color: AdminTheme.statusPending,
              );

              if (twoCols) {
                return Column(
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: branchCard),
                        const SizedBox(width: 16),
                        Expanded(child: categoryCard),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: yearCard),
                        const SizedBox(width: 16),
                        Expanded(child: roleCard),
                      ],
                    ),
                  ],
                );
              }
              return Column(
                children: [
                  branchCard,
                  const SizedBox(height: 16),
                  categoryCard,
                  const SizedBox(height: 16),
                  yearCard,
                  const SizedBox(height: 16),
                  roleCard,
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _kpiCard({
    required String title,
    required String value,
    required String subtitle,
    required IconData icon,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AdminTheme.surfaceCard,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AdminTheme.borderDark),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  title,
                  style: GoogleFonts.inter(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: AdminTheme.textMuted,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: color, size: 18),
              ),
            ],
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                value,
                style: GoogleFonts.outfit(
                  fontSize: 28,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: GoogleFonts.inter(
                  fontSize: 11,
                  color: AdminTheme.textMuted,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDailyBarCard({
    required String title,
    required Map<String, int> data,
    required Color barColor,
  }) {
    final maxVal = data.values.fold<int>(1, (a, b) => math.max(a, b));
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AdminTheme.surfaceCard,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AdminTheme.borderDark),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: GoogleFonts.outfit(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 18),
          if (data.isEmpty)
            Text(
              'No recent activity yet.',
              style: GoogleFonts.inter(
                fontSize: 13,
                color: AdminTheme.textMuted,
              ),
            )
          else
            SizedBox(
              height: 140,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: data.entries.map((entry) {
                  final ratio = maxVal > 0 ? entry.value / maxVal : 0.0;
                  return Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          Text(
                            '${entry.value}',
                            style: GoogleFonts.inter(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: Colors.white70,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Flexible(
                            child: FractionallySizedBox(
                              heightFactor: math.max(0.06, ratio),
                              child: Container(
                                decoration: BoxDecoration(
                                  color: barColor,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            entry.key,
                            style: GoogleFonts.inter(
                              fontSize: 10,
                              color: AdminTheme.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildBreakdownCard({
    required String title,
    required Map<String, int> counts,
    required int total,
    required Color color,
  }) {
    final sorted = counts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final topItems = sorted.take(8).toList();

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AdminTheme.surfaceCard,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AdminTheme.borderDark),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: GoogleFonts.outfit(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 14),
          if (topItems.isEmpty)
            Text(
              'No data available.',
              style: GoogleFonts.inter(
                fontSize: 13,
                color: AdminTheme.textMuted,
              ),
            )
          else
            ...topItems.map((entry) {
              final pct = total > 0 ? entry.value / total : 0.0;
              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            entry.key,
                            style: GoogleFonts.inter(
                              fontSize: 13,
                              color: Colors.white,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        Text(
                          '${entry.value} (${(pct * 100).round()}%)',
                          style: GoogleFonts.inter(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: AdminTheme.textMuted,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: pct,
                        minHeight: 7,
                        backgroundColor: AdminTheme.bgDark,
                        valueColor: AlwaysStoppedAnimation<Color>(color),
                      ),
                    ),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }
}
