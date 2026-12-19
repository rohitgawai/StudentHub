import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:provider/provider.dart';

import '../models/admin_user_model.dart';
import '../services/admin_supabase_service.dart';
import '../theme/admin_theme.dart';
import '../widgets/admin_components.dart';

enum _AnalyticsRange { d7, d14, d30, d90, all }

enum _TrendSeries { signups, cumulative, posts, submissions }

class AnalyticsScreen extends StatefulWidget {
  const AnalyticsScreen({super.key});

  @override
  State<AnalyticsScreen> createState() => _AnalyticsScreenState();
}

class _AnalyticsScreenState extends State<AnalyticsScreen> {
  _AnalyticsRange _range = _AnalyticsRange.d30;
  _TrendSeries _series = _TrendSeries.signups;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final service = Provider.of<AdminSupabaseService>(context, listen: false);
      service.fetchAnalytics();
    });
  }

  int _rangeDays(_AnalyticsRange r, List<DateTime> allDates) {
    switch (r) {
      case _AnalyticsRange.d7:
        return 7;
      case _AnalyticsRange.d14:
        return 14;
      case _AnalyticsRange.d30:
        return 30;
      case _AnalyticsRange.d90:
        return 90;
      case _AnalyticsRange.all:
        if (allDates.isEmpty) return 30;
        final earliest = allDates.reduce((a, b) => a.isBefore(b) ? a : b);
        final diff = DateTime.now().difference(earliest).inDays + 1;
        return diff.clamp(7, 365);
    }
  }

  String _rangeLabel(_AnalyticsRange r) {
    switch (r) {
      case _AnalyticsRange.d7:
        return '7D';
      case _AnalyticsRange.d14:
        return '14D';
      case _AnalyticsRange.d30:
        return '30D';
      case _AnalyticsRange.d90:
        return '90D';
      case _AnalyticsRange.all:
        return 'All';
    }
  }

  String _rangeSubtext(_AnalyticsRange r) {
    switch (r) {
      case _AnalyticsRange.d7:
        return 'prev 7d';
      case _AnalyticsRange.d14:
        return 'prev 14d';
      case _AnalyticsRange.d30:
        return 'prev 30d';
      case _AnalyticsRange.d90:
        return 'prev 90d';
      case _AnalyticsRange.all:
        return 'all time';
    }
  }

  @override
  Widget build(BuildContext context) {
    final service = Provider.of<AdminSupabaseService>(context);
    final summary = service.analyticsSummary;
    final users = service.allUsers.where((u) => !u.isDeleted).toList();
    final posts = summary?.postRecords ?? const <AnalyticsPostRecord>[];
    final submissions = summary?.submissionTimestamps ?? const <DateTime>[];

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    final allDates = <DateTime>[
      for (final u in users)
        if (u.createdAt != null) u.createdAt!.toLocal(),
      for (final p in posts)
        if (p.createdAt != null) p.createdAt!.toLocal(),
      ...submissions.map((d) => d.toLocal()),
    ];

    final days = _rangeDays(_range, allDates);
    final start = today.subtract(Duration(days: days - 1));
    final prevStart = start.subtract(Duration(days: days));

    // --- Real DAU / WAU / MAU ---
    final d1 = now.subtract(const Duration(hours: 24));
    final d7 = now.subtract(const Duration(days: 7));
    final d30 = now.subtract(const Duration(days: 30));

    int dau = 0, wau = 0, mau = 0, verified = 0;
    int signupsInRange = 0, signupsPrevRange = 0;
    final Map<String, int> byBranch = {};
    final Map<String, int> byYear = {};
    final Map<String, int> byRole = {};

    for (final AdminUserModel u in users) {
      if (u.isVerifiedStudent) verified++;
      final last = u.lastSeen;
      if (last != null) {
        if (last.isAfter(d1)) dau++;
        if (last.isAfter(d7)) wau++;
        if (last.isAfter(d30)) mau++;
      }
      final c = u.createdAt?.toLocal();
      if (c != null) {
        if (!c.isBefore(start)) {
          signupsInRange++;
        } else if (!c.isBefore(prevStart) && c.isBefore(start)) {
          signupsPrevRange++;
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

      final role = u.role.trim().isNotEmpty ? u.role.trim() : 'student';
      byRole[role] = (byRole[role] ?? 0) + 1;
    }

    // --- Posts & Likes in Range ---
    int postsInRange = 0, postsPrevRange = 0, totalLikes = 0;
    final Map<String, _CatStats> categoryStats = {};
    final weekdayActivity = List<int>.filled(7, 0); // 0=Mon..6=Sun

    for (final p in posts) {
      totalLikes += p.likeCount;
      final cs = categoryStats.putIfAbsent(p.category, () => _CatStats());
      cs.count++;
      cs.likes += p.likeCount;

      final c = p.createdAt?.toLocal();
      if (c != null) {
        if (!c.isBefore(start)) {
          postsInRange++;
          weekdayActivity[c.weekday - 1]++;
        } else if (!c.isBefore(prevStart) && c.isBefore(start)) {
          postsPrevRange++;
        }
      }
    }

    // Include signups in weekday activity strip if posts are sparse
    for (final u in users) {
      final c = u.createdAt?.toLocal();
      if (c != null && !c.isBefore(start)) {
        weekdayActivity[c.weekday - 1]++;
      }
    }

    // --- Form Submissions in Range ---
    int subsInRange = 0, subsPrevRange = 0;
    for (final s in submissions) {
      final local = s.toLocal();
      if (!local.isBefore(start)) {
        subsInRange++;
      } else if (!local.isBefore(prevStart) && local.isBefore(start)) {
        subsPrevRange++;
      }
    }

    // --- Build Daily Time Series Buckets ---
    final buckets = List.generate(
      days,
      (i) => start.add(Duration(days: i)),
    );
    final signupSeries = List<int>.filled(days, 0);
    final postSeries = List<int>.filled(days, 0);
    final subSeries = List<int>.filled(days, 0);
    int baselineUsers = 0;

    for (final u in users) {
      final c = u.createdAt?.toLocal();
      if (c == null) continue;
      final day = DateTime(c.year, c.month, c.day);
      final idx = day.difference(start).inDays;
      if (idx < 0) {
        baselineUsers++;
      } else if (idx < days) {
        signupSeries[idx]++;
      }
    }

    for (final p in posts) {
      final c = p.createdAt?.toLocal();
      if (c == null) continue;
      final day = DateTime(c.year, c.month, c.day);
      final idx = day.difference(start).inDays;
      if (idx >= 0 && idx < days) postSeries[idx]++;
    }

    for (final s in submissions) {
      final local = s.toLocal();
      final day = DateTime(local.year, local.month, local.day);
      final idx = day.difference(start).inDays;
      if (idx >= 0 && idx < days) subSeries[idx]++;
    }

    final cumulativeSeries = <int>[];
    int running = baselineUsers;
    for (final v in signupSeries) {
      running += v;
      cumulativeSeries.add(running);
    }

    final stickiness = mau > 0 ? (dau / mau * 100) : 0.0;
    final verifiedRate = users.isNotEmpty ? (verified / users.length * 100) : 0.0;
    final avgLikes = posts.isNotEmpty ? (totalLikes / posts.length) : 0.0;
    final pendingRoles =
        service.roleRequests.where((r) => r.status == 'pending').length;
    final pendingReports =
        service.reportedPosts.where((r) => r.status == 'pending').length;
    final pendingQueries = service.pendingQueriesCount;

    final isDesktop = MediaQuery.of(context).size.width >= 960;

    return SingleChildScrollView(
      padding: EdgeInsets.all(isDesktop ? 28 : 16),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1280),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AdminPageHeader(
                title: 'Campus analytics',
                subtitle: summary != null
                    ? 'Live Supabase data · Refreshed ${DateFormat('hh:mm a').format(summary.refreshedAt)}'
                    : 'Aggregating Supabase community data…',
                trailing: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    _buildRangeSelector(),
                    OutlinedButton.icon(
                      onPressed: service.isLoadingAnalytics
                          ? null
                          : () {
                              service.fetchUsers();
                              service.fetchAnalytics();
                            },
                      icon: service.isLoadingAnalytics
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.refresh_rounded, size: 16),
                      label: const Text('Refresh'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 22),

              // --- Real KPI Strip ---
              LayoutBuilder(
                builder: (context, constraints) {
                  final cols = constraints.maxWidth >= 1020
                      ? 4
                      : (constraints.maxWidth >= 580 ? 2 : 1);
                  const gap = 14.0;
                  final cardW = (constraints.maxWidth - gap * (cols - 1)) / cols;

                  final cards = [
                    _MetricCard(
                      label: 'Active users (DAU)',
                      value: '$dau',
                      footer: 'WAU $wau · MAU $mau · ${stickiness.toStringAsFixed(0)}% stickiness',
                      icon: Icons.sensors_rounded,
                      accent: AdminTheme.statusOnline,
                      badge: '${service.onlineUsers.length} live',
                    ),
                    _MetricCard(
                      label: 'New signups (${_rangeLabel(_range)})',
                      value: '$signupsInRange',
                      footer: '${users.length} total · ${verifiedRate.toStringAsFixed(0)}% verified',
                      icon: Icons.person_add_alt_1_outlined,
                      accent: AdminTheme.link,
                      delta: _range == _AnalyticsRange.all
                          ? null
                          : _computeDelta(signupsInRange, signupsPrevRange),
                      deltaSub: _rangeSubtext(_range),
                    ),
                    _MetricCard(
                      label: 'Posts (${_rangeLabel(_range)})',
                      value: '$postsInRange',
                      footer: '${posts.length} total · ${avgLikes.toStringAsFixed(1)} avg likes',
                      icon: Icons.forum_outlined,
                      accent: AdminTheme.purpleAccent,
                      delta: _range == _AnalyticsRange.all
                          ? null
                          : _computeDelta(postsInRange, postsPrevRange),
                      deltaSub: _rangeSubtext(_range),
                    ),
                    _MetricCard(
                      label: 'Form submissions (${_rangeLabel(_range)})',
                      value: '$subsInRange',
                      footer: '${summary?.totalFormSubmissions ?? 0} total submissions',
                      icon: Icons.assignment_turned_in_outlined,
                      accent: AdminTheme.statusPending,
                      delta: _range == _AnalyticsRange.all
                          ? null
                          : _computeDelta(subsInRange, subsPrevRange),
                      deltaSub: _rangeSubtext(_range),
                    ),
                  ];

                  return Wrap(
                    spacing: gap,
                    runSpacing: gap,
                    children: [
                      for (final c in cards) SizedBox(width: cardW, child: c),
                    ],
                  );
                },
              ),
              const SizedBox(height: 20),

              // --- Interactive Trend Chart ---
              AdminSurfaceCard(
                color: AdminTheme.canvasSoft,
                padding: EdgeInsets.all(isDesktop ? 24 : 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 12,
                      runSpacing: 12,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _seriesTitle(_series),
                              style: AdminTheme.sans(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                                color: AdminTheme.ink,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Hover over the chart to inspect exact daily values',
                              style: AdminTheme.sans(
                                fontSize: 12,
                                color: AdminTheme.mute,
                              ),
                            ),
                          ],
                        ),
                        _buildSeriesTabs(),
                      ],
                    ),
                    const SizedBox(height: 20),
                    _InteractiveAreaChart(
                      dates: buckets,
                      values: _valuesForSeries(
                        _series,
                        signupSeries,
                        cumulativeSeries,
                        postSeries,
                        subSeries,
                      ),
                      color: _colorForSeries(_series),
                      unitLabel: _unitForSeries(_series),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              // --- Retention Funnel + Peak Weekday Activity ---
              LayoutBuilder(
                builder: (context, constraints) {
                  final wide = constraints.maxWidth >= 820;
                  final funnel = _buildActivityFunnel(
                    dau: dau,
                    wau: wau,
                    mau: mau,
                    total: users.length,
                  );
                  final weekday = _buildWeekdayChart(weekdayActivity);
                  if (wide) {
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(flex: 5, child: funnel),
                        const SizedBox(width: 16),
                        Expanded(flex: 5, child: weekday),
                      ],
                    );
                  }
                  return Column(
                    children: [funnel, const SizedBox(height: 16), weekday],
                  );
                },
              ),
              const SizedBox(height: 20),

              // --- Content Categories + Operations Health ---
              LayoutBuilder(
                builder: (context, constraints) {
                  final wide = constraints.maxWidth >= 820;
                  final catCard = _buildCategoryPerformance(
                    categoryStats,
                    posts.length,
                  );
                  final opsCard = _buildOperationsHealth(
                    pendingRoles: pendingRoles,
                    pendingReports: pendingReports,
                    pendingQueries: pendingQueries,
                    totalLikes: totalLikes,
                    totalUsers: users.length,
                    verified: verified,
                  );
                  if (wide) {
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(flex: 6, child: catCard),
                        const SizedBox(width: 16),
                        Expanded(flex: 4, child: opsCard),
                      ],
                    );
                  }
                  return Column(
                    children: [catCard, const SizedBox(height: 16), opsCard],
                  );
                },
              ),
              const SizedBox(height: 20),

              // --- Campus Demographics (Branch, Year, Role) ---
              LayoutBuilder(
                builder: (context, constraints) {
                  final cols = constraints.maxWidth >= 960
                      ? 3
                      : (constraints.maxWidth >= 600 ? 2 : 1);
                  const gap = 16.0;
                  final w = (constraints.maxWidth - gap * (cols - 1)) / cols;
                  return Wrap(
                    spacing: gap,
                    runSpacing: gap,
                    children: [
                      SizedBox(
                        width: w,
                        child: _buildBreakdownCard(
                          title: 'By branch',
                          data: byBranch,
                          total: users.length,
                          color: AdminTheme.link,
                        ),
                      ),
                      SizedBox(
                        width: w,
                        child: _buildBreakdownCard(
                          title: 'By academic year',
                          data: byYear,
                          total: users.length,
                          color: AdminTheme.purpleAccent,
                        ),
                      ),
                      SizedBox(
                        width: w,
                        child: _buildBreakdownCard(
                          title: 'By role',
                          data: byRole,
                          total: users.length,
                          color: AdminTheme.statusOnline,
                        ),
                      ),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRangeSelector() {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: AdminTheme.canvasSoft,
        borderRadius: BorderRadius.circular(AdminTheme.radiusButton),
        border: Border.all(color: AdminTheme.hairline),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final r in _AnalyticsRange.values)
            GestureDetector(
              onTap: () => setState(() => _range = r),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: _range == r
                      ? AdminTheme.canvasRaised
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  _rangeLabel(r),
                  style: AdminTheme.sans(
                    fontSize: 12,
                    fontWeight:
                        _range == r ? FontWeight.w600 : FontWeight.w400,
                    color: _range == r ? AdminTheme.ink : AdminTheme.mute,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildSeriesTabs() {
    const items = [
      (_TrendSeries.signups, 'Signups'),
      (_TrendSeries.cumulative, 'Cumulative'),
      (_TrendSeries.posts, 'Posts'),
      (_TrendSeries.submissions, 'Forms'),
    ];
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final (s, label) in items)
          InkWell(
            onTap: () => setState(() => _series = s),
            borderRadius: BorderRadius.circular(AdminTheme.radiusButton),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: _series == s
                    ? _colorForSeries(s).withValues(alpha: 0.16)
                    : AdminTheme.canvas,
                borderRadius: BorderRadius.circular(AdminTheme.radiusButton),
                border: Border.all(
                  color: _series == s
                      ? _colorForSeries(s).withValues(alpha: 0.5)
                      : AdminTheme.hairline,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(
                      color: _colorForSeries(s),
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    label,
                    style: AdminTheme.sans(
                      fontSize: 12,
                      fontWeight:
                          _series == s ? FontWeight.w500 : FontWeight.w400,
                      color: _series == s ? AdminTheme.ink : AdminTheme.mute,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildActivityFunnel({
    required int dau,
    required int wau,
    required int mau,
    required int total,
  }) {
    final stages = [
      ('Total registered', total, AdminTheme.hairlineStrong),
      ('Active last 30d (MAU)', mau, AdminTheme.purpleAccent),
      ('Active last 7d (WAU)', wau, AdminTheme.link),
      ('Active last 24h (DAU)', dau, AdminTheme.statusOnline),
    ];

    return AdminSurfaceCard(
      color: AdminTheme.canvasSoft,
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Activity funnel',
            style: AdminTheme.sans(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: AdminTheme.ink,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            'Share of registered accounts active in each window',
            style: AdminTheme.sans(fontSize: 12, color: AdminTheme.mute),
          ),
          const SizedBox(height: 18),
          for (final (label, count, color) in stages) ...[
            Builder(builder: (_) {
              final pct = total > 0 ? (count / total).clamp(0.0, 1.0) : 0.0;
              return Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            label,
                            style: AdminTheme.sans(
                              fontSize: 13,
                              color: AdminTheme.body,
                            ),
                          ),
                        ),
                        Text(
                          '$count',
                          style: AdminTheme.mono(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: AdminTheme.ink,
                          ),
                        ),
                        const SizedBox(width: 8),
                        SizedBox(
                          width: 44,
                          child: Text(
                            '${(pct * 100).toStringAsFixed(0)}%',
                            textAlign: TextAlign.right,
                            style: AdminTheme.mono(
                              fontSize: 11,
                              color: AdminTheme.mute,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: pct,
                        minHeight: 8,
                        backgroundColor: AdminTheme.canvas,
                        valueColor: AlwaysStoppedAnimation<Color>(color),
                      ),
                    ),
                  ],
                ),
              );
            }),
          ],
        ],
      ),
    );
  }

  Widget _buildWeekdayChart(List<int> counts) {
    const labels = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    final maxVal = counts.fold<int>(0, (m, v) => math.max(m, v));

    return AdminSurfaceCard(
      color: AdminTheme.canvasSoft,
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Activity by weekday',
            style: AdminTheme.sans(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: AdminTheme.ink,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            'Combined signups & posts in selected range',
            style: AdminTheme.sans(fontSize: 12, color: AdminTheme.mute),
          ),
          const SizedBox(height: 22),
          SizedBox(
            height: 150,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (int i = 0; i < 7; i++)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 5),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          Text(
                            '${counts[i]}',
                            style: AdminTheme.mono(
                              fontSize: 11,
                              color: counts[i] == maxVal && maxVal > 0
                                  ? AdminTheme.ink
                                  : AdminTheme.mute,
                            ),
                          ),
                          const SizedBox(height: 6),
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 240),
                            height: maxVal > 0
                                ? (counts[i] / maxVal) * 96 + 6
                                : 6,
                            decoration: BoxDecoration(
                              color: counts[i] == maxVal && maxVal > 0
                                  ? AdminTheme.primary
                                  : AdminTheme.canvasRaised,
                              borderRadius: const BorderRadius.vertical(
                                top: Radius.circular(4),
                              ),
                              border: Border.all(
                                color: counts[i] == maxVal && maxVal > 0
                                    ? AdminTheme.link.withValues(alpha: 0.4)
                                    : AdminTheme.hairline,
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            labels[i],
                            style: AdminTheme.sans(
                              fontSize: 11,
                              color: AdminTheme.mute,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCategoryPerformance(
    Map<String, _CatStats> stats,
    int totalPosts,
  ) {
    final entries = stats.entries.toList()
      ..sort((a, b) => b.value.count.compareTo(a.value.count));

    return AdminSurfaceCard(
      color: AdminTheme.canvasSoft,
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Content category performance',
            style: AdminTheme.sans(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: AdminTheme.ink,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            'Post volume, share, and average likes per category',
            style: AdminTheme.sans(fontSize: 12, color: AdminTheme.mute),
          ),
          const SizedBox(height: 16),
          if (entries.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 20),
              child: Text(
                'No posts found in Supabase yet.',
                style: AdminTheme.sans(fontSize: 13, color: AdminTheme.mute),
              ),
            )
          else ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: AdminTheme.canvas,
                borderRadius: BorderRadius.circular(4),
                border: Border.all(color: AdminTheme.hairline),
              ),
              child: Row(
                children: [
                  Expanded(
                    flex: 4,
                    child: Text(
                      'CATEGORY',
                      style: AdminTheme.sans(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: AdminTheme.mute,
                      ),
                    ),
                  ),
                  Expanded(
                    flex: 2,
                    child: Text(
                      'POSTS',
                      textAlign: TextAlign.right,
                      style: AdminTheme.sans(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: AdminTheme.mute,
                      ),
                    ),
                  ),
                  Expanded(
                    flex: 2,
                    child: Text(
                      'LIKES',
                      textAlign: TextAlign.right,
                      style: AdminTheme.sans(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: AdminTheme.mute,
                      ),
                    ),
                  ),
                  Expanded(
                    flex: 2,
                    child: Text(
                      'AVG',
                      textAlign: TextAlign.right,
                      style: AdminTheme.sans(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: AdminTheme.mute,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            for (final e in entries.take(8))
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                decoration: const BoxDecoration(
                  border: Border(
                    bottom: BorderSide(color: AdminTheme.hairline),
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      flex: 4,
                      child: Row(
                        children: [
                          Flexible(
                            child: Text(
                              _capitalize(e.key),
                              style: AdminTheme.sans(
                                fontSize: 13,
                                color: AdminTheme.ink,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            totalPosts > 0
                                ? '${(e.value.count / totalPosts * 100).toStringAsFixed(0)}%'
                                : '0%',
                            style: AdminTheme.mono(
                              fontSize: 11,
                              color: AdminTheme.mute,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      flex: 2,
                      child: Text(
                        '${e.value.count}',
                        textAlign: TextAlign.right,
                        style: AdminTheme.mono(
                          fontSize: 12,
                          color: AdminTheme.body,
                        ),
                      ),
                    ),
                    Expanded(
                      flex: 2,
                      child: Text(
                        '${e.value.likes}',
                        textAlign: TextAlign.right,
                        style: AdminTheme.mono(
                          fontSize: 12,
                          color: AdminTheme.body,
                        ),
                      ),
                    ),
                    Expanded(
                      flex: 2,
                      child: Text(
                        e.value.count > 0
                            ? (e.value.likes / e.value.count).toStringAsFixed(1)
                            : '0.0',
                        textAlign: TextAlign.right,
                        style: AdminTheme.mono(
                          fontSize: 12,
                          color: AdminTheme.link,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget _buildOperationsHealth({
    required int pendingRoles,
    required int pendingReports,
    required int pendingQueries,
    required int totalLikes,
    required int totalUsers,
    required int verified,
  }) {
    final rows = [
      ('Verified accounts', '$verified / $totalUsers', AdminTheme.statusOnline),
      ('Total post likes', '$totalLikes', AdminTheme.link),
      (
        'Pending role apps',
        '$pendingRoles',
        pendingRoles > 0 ? AdminTheme.statusPending : AdminTheme.statusOnline,
      ),
      (
        'Pending reports',
        '$pendingReports',
        pendingReports > 0 ? AdminTheme.statusDanger : AdminTheme.statusOnline,
      ),
      (
        'Open support queries',
        '$pendingQueries',
        pendingQueries > 0 ? AdminTheme.statusDanger : AdminTheme.statusOnline,
      ),
    ];

    return AdminSurfaceCard(
      color: AdminTheme.canvasSoft,
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Community health',
            style: AdminTheme.sans(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: AdminTheme.ink,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            'Operational queues & engagement summary',
            style: AdminTheme.sans(fontSize: 12, color: AdminTheme.mute),
          ),
          const SizedBox(height: 16),
          for (int i = 0; i < rows.length; i++) ...[
            if (i > 0) const Divider(height: 1, color: AdminTheme.hairline),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 11),
              child: Row(
                children: [
                  Container(
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(
                      color: rows[i].$3,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      rows[i].$1,
                      style: AdminTheme.sans(
                        fontSize: 13,
                        color: AdminTheme.body,
                      ),
                    ),
                  ),
                  Text(
                    rows[i].$2,
                    style: AdminTheme.mono(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: AdminTheme.ink,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildBreakdownCard({
    required String title,
    required Map<String, int> data,
    required int total,
    required Color color,
  }) {
    final entries = data.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    return AdminSurfaceCard(
      color: AdminTheme.canvasSoft,
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: AdminTheme.sans(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: AdminTheme.ink,
            ),
          ),
          const SizedBox(height: 14),
          if (entries.isEmpty)
            Text(
              'No data available',
              style: AdminTheme.sans(fontSize: 13, color: AdminTheme.mute),
            )
          else
            for (final e in entries.take(6)) ...[
              Builder(builder: (_) {
                final frac = total > 0 ? (e.value / total).clamp(0.0, 1.0) : 0.0;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              _capitalize(e.key),
                              style: AdminTheme.sans(
                                fontSize: 13,
                                color: AdminTheme.body,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          Text(
                            '${e.value} (${(frac * 100).toStringAsFixed(0)}%)',
                            style: AdminTheme.mono(
                              fontSize: 11,
                              color: AdminTheme.mute,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 5),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(3),
                        child: LinearProgressIndicator(
                          value: frac,
                          minHeight: 6,
                          backgroundColor: AdminTheme.canvas,
                          valueColor: AlwaysStoppedAnimation<Color>(color),
                        ),
                      ),
                    ],
                  ),
                );
              }),
            ],
        ],
      ),
    );
  }

  String _seriesTitle(_TrendSeries s) {
    switch (s) {
      case _TrendSeries.signups:
        return 'Daily new signups';
      case _TrendSeries.cumulative:
        return 'Cumulative registered users';
      case _TrendSeries.posts:
        return 'Daily community posts';
      case _TrendSeries.submissions:
        return 'Daily form submissions';
    }
  }

  String _unitForSeries(_TrendSeries s) {
    switch (s) {
      case _TrendSeries.signups:
        return 'signups';
      case _TrendSeries.cumulative:
        return 'total users';
      case _TrendSeries.posts:
        return 'posts';
      case _TrendSeries.submissions:
        return 'submissions';
    }
  }

  Color _colorForSeries(_TrendSeries s) {
    switch (s) {
      case _TrendSeries.signups:
        return AdminTheme.link;
      case _TrendSeries.cumulative:
        return AdminTheme.purpleAccent;
      case _TrendSeries.posts:
        return AdminTheme.statusOnline;
      case _TrendSeries.submissions:
        return AdminTheme.statusPending;
    }
  }

  List<int> _valuesForSeries(
    _TrendSeries s,
    List<int> signups,
    List<int> cumulative,
    List<int> posts,
    List<int> subs,
  ) {
    switch (s) {
      case _TrendSeries.signups:
        return signups;
      case _TrendSeries.cumulative:
        return cumulative;
      case _TrendSeries.posts:
        return posts;
      case _TrendSeries.submissions:
        return subs;
    }
  }

  double? _computeDelta(int current, int previous) {
    if (previous == 0) {
      return current > 0 ? 100.0 : 0.0;
    }
    return ((current - previous) / previous) * 100.0;
  }

  String _capitalize(String s) {
    if (s.isEmpty) return s;
    return s[0].toUpperCase() + s.substring(1);
  }
}

class _CatStats {
  int count = 0;
  int likes = 0;
}

class _MetricCard extends StatelessWidget {
  final String label;
  final String value;
  final String footer;
  final IconData icon;
  final Color accent;
  final String? badge;
  final double? delta;
  final String? deltaSub;

  const _MetricCard({
    required this.label,
    required this.value,
    required this.footer,
    required this.icon,
    required this.accent,
    this.badge,
    this.delta,
    this.deltaSub,
  });

  @override
  Widget build(BuildContext context) {
    return AdminSurfaceCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              AdminIconBadge(
                icon: icon,
                backgroundColor: accent.withValues(alpha: 0.16),
                iconColor: accent,
                size: 32,
                iconSize: 16,
              ),
              const Spacer(),
              if (badge != null)
                AdminStatusBadge(
                  label: badge!,
                  color: AdminTheme.statusOnline,
                  dot: true,
                )
              else if (delta != null)
                AdminStatusBadge(
                  label:
                      '${delta! >= 0 ? '+' : ''}${delta!.toStringAsFixed(0)}%',
                  color: delta! >= 0
                      ? AdminTheme.statusOnline
                      : AdminTheme.statusDanger,
                ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            value,
            style: AdminTheme.sans(
              fontSize: 28,
              fontWeight: FontWeight.w600,
              color: AdminTheme.ink,
              height: 1.1,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: AdminTheme.sans(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: AdminTheme.body,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            delta != null && deltaSub != null
                ? '$footer · vs $deltaSub'
                : footer,
            style: AdminTheme.sans(fontSize: 11, color: AdminTheme.mute),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

class _InteractiveAreaChart extends StatefulWidget {
  final List<DateTime> dates;
  final List<int> values;
  final Color color;
  final String unitLabel;

  const _InteractiveAreaChart({
    required this.dates,
    required this.values,
    required this.color,
    required this.unitLabel,
  });

  @override
  State<_InteractiveAreaChart> createState() => _InteractiveAreaChartState();
}

class _InteractiveAreaChartState extends State<_InteractiveAreaChart> {
  int? _hoverIndex;

  @override
  Widget build(BuildContext context) {
    if (widget.values.isEmpty) {
      return SizedBox(
        height: 220,
        child: Center(
          child: Text(
            'No data points in selected range',
            style: AdminTheme.sans(fontSize: 13, color: AdminTheme.mute),
          ),
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        const leftPad = 36.0;
        const rightPad = 14.0;
        const topPad = 16.0;
        const bottomPad = 28.0;
        final chartWidth =
            math.max(10.0, constraints.maxWidth - leftPad - rightPad);

        void updateHover(Offset localPos) {
          final rel = (localPos.dx - leftPad).clamp(0.0, chartWidth);
          final n = widget.values.length;
          if (n <= 1) {
            setState(() => _hoverIndex = 0);
            return;
          }
          final idx = ((rel / chartWidth) * (n - 1)).round().clamp(0, n - 1);
          if (idx != _hoverIndex) {
            setState(() => _hoverIndex = idx);
          }
        }

        final hoverIdx = _hoverIndex != null &&
                _hoverIndex! < widget.values.length &&
                _hoverIndex! >= 0
            ? _hoverIndex
            : null;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            MouseRegion(
              onHover: (e) => updateHover(e.localPosition),
              onExit: (_) => setState(() => _hoverIndex = null),
              child: GestureDetector(
                onTapDown: (e) => updateHover(e.localPosition),
                child: SizedBox(
                  height: 230,
                  width: double.infinity,
                  child: Stack(
                    children: [
                      CustomPaint(
                        size: Size(constraints.maxWidth, 230),
                        painter: _AreaChartPainter(
                          dates: widget.dates,
                          values: widget.values,
                          color: widget.color,
                          hoverIndex: hoverIdx,
                          leftPad: leftPad,
                          rightPad: rightPad,
                          topPad: topPad,
                          bottomPad: bottomPad,
                        ),
                      ),
                      if (hoverIdx != null)
                        Positioned(
                          right: 12,
                          top: 4,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: AdminTheme.canvasOverlay,
                              borderRadius: BorderRadius.circular(
                                AdminTheme.radiusButton,
                              ),
                              border: Border.all(
                                color: AdminTheme.hairlineStrong,
                              ),
                            ),
                            child: Text(
                              '${DateFormat('MMM d').format(widget.dates[hoverIdx])} · ${widget.values[hoverIdx]} ${widget.unitLabel}',
                              style: AdminTheme.mono(
                                fontSize: 11,
                                color: AdminTheme.ink,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _AreaChartPainter extends CustomPainter {
  final List<DateTime> dates;
  final List<int> values;
  final Color color;
  final int? hoverIndex;
  final double leftPad;
  final double rightPad;
  final double topPad;
  final double bottomPad;

  _AreaChartPainter({
    required this.dates,
    required this.values,
    required this.color,
    required this.hoverIndex,
    required this.leftPad,
    required this.rightPad,
    required this.topPad,
    required this.bottomPad,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final plotW = size.width - leftPad - rightPad;
    final plotH = size.height - topPad - bottomPad;
    final maxVal = math.max(1, values.reduce(math.max));

    final gridPaint = Paint()
      ..color = AdminTheme.hairline.withValues(alpha: 0.7)
      ..strokeWidth = 1;

    // Horizontal gridlines + Y labels
    const ticks = 4;
    for (int i = 0; i <= ticks; i++) {
      final frac = i / ticks;
      final y = topPad + plotH * (1 - frac);
      canvas.drawLine(
        Offset(leftPad, y),
        Offset(leftPad + plotW, y),
        gridPaint,
      );
      final labelVal = (maxVal * frac).round();
      final tp = TextPainter(
        text: TextSpan(
          text: '$labelVal',
          style: const TextStyle(color: AdminTheme.mute, fontSize: 10),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(leftPad - tp.width - 8, y - tp.height / 2));
    }

    // Build line points
    final points = <Offset>[];
    final n = values.length;
    for (int i = 0; i < n; i++) {
      final x = n == 1 ? leftPad + plotW / 2 : leftPad + (i / (n - 1)) * plotW;
      final y = topPad + plotH * (1 - values[i] / maxVal);
      points.add(Offset(x, y));
    }

    if (points.isNotEmpty) {
      final linePath = Path()..moveTo(points.first.dx, points.first.dy);
      for (int i = 1; i < points.length; i++) {
        linePath.lineTo(points[i].dx, points[i].dy);
      }

      final areaPath = Path.from(linePath)
        ..lineTo(points.last.dx, topPad + plotH)
        ..lineTo(points.first.dx, topPad + plotH)
        ..close();

      final fillPaint = Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            color.withValues(alpha: 0.28),
            color.withValues(alpha: 0.0),
          ],
        ).createShader(Rect.fromLTWH(leftPad, topPad, plotW, plotH));

      canvas.drawPath(areaPath, fillPaint);

      final strokePaint = Paint()
        ..color = color
        ..strokeWidth = 2
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round;

      canvas.drawPath(linePath, strokePaint);
    }

    // X-axis labels (up to 6 evenly spaced)
    final labelCount = math.min(6, dates.length);
    if (labelCount > 0) {
      for (int i = 0; i < labelCount; i++) {
        final idx = labelCount == 1
            ? 0
            : (i * (dates.length - 1) / (labelCount - 1)).round();
        final x = points[idx].dx;
        final text = DateFormat('M/d').format(dates[idx]);
        final tp = TextPainter(
          text: TextSpan(
            text: text,
            style: const TextStyle(color: AdminTheme.mute, fontSize: 10),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(
          canvas,
          Offset(
            (x - tp.width / 2).clamp(leftPad, size.width - tp.width),
            topPad + plotH + 8,
          ),
        );
      }
    }

    // Hover crosshair & marker
    if (hoverIndex != null && hoverIndex! < points.length) {
      final p = points[hoverIndex!];
      final guidePaint = Paint()
        ..color = AdminTheme.hairlineStrong
        ..strokeWidth = 1;
      canvas.drawLine(
        Offset(p.dx, topPad),
        Offset(p.dx, topPad + plotH),
        guidePaint,
      );
      canvas.drawCircle(p, 5, Paint()..color = AdminTheme.canvas);
      canvas.drawCircle(p, 4, Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(covariant _AreaChartPainter old) =>
      old.values != values ||
      old.color != color ||
      old.hoverIndex != hoverIndex;
}
