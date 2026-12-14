import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/post_model.dart';
import '../services/mock_data_service.dart';
import '../utils/date_formatter.dart';
import 'registrants_screen.dart';

/// Entry screen for host/faculty: every event/workshop/post of theirs that
/// has registrations or form responses, with counts, capacity progress bars,
/// and search.
class RegistrationStatsScreen extends StatefulWidget {
  const RegistrationStatsScreen({super.key});

  @override
  State<RegistrationStatsScreen> createState() =>
      _RegistrationStatsScreenState();
}

class _RegistrationStatsScreenState extends State<RegistrationStatsScreen> {
  String _searchQuery = '';

  List<PostModel> _buildRows(MockDataService service) {
    final user = service.currentUser;
    return service.posts
        .where(
          (p) =>
              (p.authorId == user.id || p.authorName.contains(user.name)) &&
              (p.form != null ||
                  p.registeredUserIds.isNotEmpty ||
                  service.submissionsForPost(p.id).isNotEmpty),
        )
        .toList();
  }

  int _countFor(MockDataService service, PostModel post) {
    final subCount = service.submissionsForPost(post.id).length;
    final regCount = post.registeredUserIds.length;
    return regCount > subCount ? regCount : subCount;
  }

  @override
  Widget build(BuildContext context) {
    final service = Provider.of<MockDataService>(context);
    final allRows = _buildRows(service);

    final filteredRows = _searchQuery.trim().isEmpty
        ? allRows
        : allRows.where((p) {
            final q = _searchQuery.toLowerCase();
            return p.title.toLowerCase().contains(q) ||
                p.description.toLowerCase().contains(q) ||
                (p.venue ?? '').toLowerCase().contains(q);
          }).toList();

    final totalRegistrations = allRows.fold<int>(
      0,
      (sum, p) => sum + _countFor(service, p),
    );

    final now = DateTime.now();
    final upcomingCount = allRows
        .where((p) => p.isEvent && (p.eventDate == null || p.eventDate!.isAfter(now)))
        .length;
    final pastCount = allRows.length - upcomingCount;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: const Text(
          'Registration Analytics',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
        ),
        centerTitle: false,
        backgroundColor: isDark ? const Color(0xFF1E293B) : Colors.white,
        foregroundColor: isDark ? Colors.white : const Color(0xFF0F172A),
        elevation: 0,
        scrolledUnderElevation: 1,
      ),
      body: allRows.isEmpty
          ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.query_stats,
                    size: 56,
                    color: Colors.grey.shade400,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'No registrations yet',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: isDark ? Colors.white : const Color(0xFF0F172A),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'When students register for your events or fill your forms,\nthey appear here.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12,
                      color: isDark ? Colors.grey.shade400 : Colors.grey.shade600,
                      height: 1.5,
                    ),
                  ),
                ],
              ),
            )
          : Column(
              children: [
                // Top Summary Card
                Container(
                  margin: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF121212) : Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: isDark ? const Color(0xFF262626) : Colors.grey.shade200,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: isDark ? 0.3 : 0.03),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '$totalRegistrations Total Registrations',
                                style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w900,
                                  color: isDark ? Colors.white : const Color(0xFF0F172A),
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${allRows.length} Total Events & Forms',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: isDark ? const Color(0xFFA1A1AA) : Colors.grey.shade600,
                                ),
                              ),
                            ],
                          ),
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: const Color(0xFF1E1B4B).withValues(alpha: isDark ? 0.4 : 0.08),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.analytics_rounded,
                              color: Color(0xFF818CF8),
                              size: 22,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Expanded(
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
                              decoration: BoxDecoration(
                                color: isDark
                                    ? Colors.green.shade900.withValues(alpha: 0.25)
                                    : Colors.green.shade50,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    width: 7,
                                    height: 7,
                                    decoration: const BoxDecoration(
                                      color: Colors.green,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    '$upcomingCount Upcoming',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                      color: isDark ? Colors.green.shade300 : Colors.green.shade800,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
                              decoration: BoxDecoration(
                                color: isDark
                                    ? const Color(0xFF18181B)
                                    : Colors.grey.shade100,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    width: 7,
                                    height: 7,
                                    decoration: BoxDecoration(
                                      color: isDark ? const Color(0xFF71717A) : Colors.grey.shade500,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    '$pastCount Completed',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                      color: isDark ? const Color(0xFFA1A1AA) : Colors.grey.shade700,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                // Search Bar
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                  child: TextField(
                    onChanged: (val) => setState(() => _searchQuery = val),
                    decoration: InputDecoration(
                      hintText: 'Search your events or forms...',
                      hintStyle: TextStyle(fontSize: 13, color: isDark ? const Color(0xFF71717A) : Colors.grey.shade500),
                      prefixIcon: Icon(Icons.search, size: 18, color: isDark ? const Color(0xFF71717A) : Colors.grey),
                      filled: true,
                      fillColor: isDark ? const Color(0xFF121212) : Colors.white,
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(
                          color: isDark ? const Color(0xFF262626) : Colors.grey.shade200,
                        ),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(
                          color: isDark ? const Color(0xFF262626) : Colors.grey.shade200,
                        ),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: Color(0xFF818CF8)),
                      ),
                    ),
                  ),
                ),

                // Event Analytics List
                Expanded(
                  child: filteredRows.isEmpty
                      ? Center(
                          child: Text(
                            'No matching events found.',
                            style: TextStyle(color: isDark ? const Color(0xFFA1A1AA) : Colors.grey.shade600, fontSize: 13),
                          ),
                        )
                      : ListView.builder(
                          physics: const BouncingScrollPhysics(),
                          padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
                          itemCount: filteredRows.length,
                          itemBuilder: (ctx, idx) {
                            final post = filteredRows[idx];
                            final count = _countFor(service, post);
                            return _EventAnalyticsCard(
                              post: post,
                              count: count,
                              onTap: () {
                                Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) => RegistrantsScreen(post: post),
                                  ),
                                );
                              },
                            );
                          },
                        ),
                ),
              ],
            ),
    );
  }
}

class _EventAnalyticsCard extends StatelessWidget {
  final PostModel post;
  final int count;
  final VoidCallback onTap;

  const _EventAnalyticsCard({
    required this.post,
    required this.count,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isEvent = post.isEvent;
    final maxCapacity = post.maxParticipants ?? 100;
    final double fillPercentage = maxCapacity > 0
        ? (count / maxCapacity).clamp(0.0, 1.0)
        : 0.0;
    final int percentInt = (fillPercentage * 100).round();

    final isUpcoming = isEvent &&
        (post.eventDate == null || post.eventDate!.isAfter(DateTime.now()));

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF121212) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? const Color(0xFF262626) : Colors.grey.shade200,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.3 : 0.02),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: (isEvent ? const Color(0xFF312E81) : Colors.blue)
                            .withValues(alpha: isDark ? 0.25 : 0.1),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        isEvent ? Icons.event_available : Icons.description_outlined,
                        color: isEvent
                            ? (isDark ? const Color(0xFF818CF8) : const Color(0xFF312E81))
                            : (isDark ? Colors.blue.shade300 : Colors.blue.shade700),
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  post.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.bold,
                                    color: isDark ? Colors.white : const Color(0xFF0F172A),
                                  ),
                                ),
                              ),
                              if (isEvent)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: isUpcoming
                                        ? (isDark
                                            ? Colors.green.shade900.withValues(alpha: 0.3)
                                            : Colors.green.shade50)
                                        : (isDark
                                            ? const Color(0xFF0F172A)
                                            : Colors.grey.shade100),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: isUpcoming
                                          ? (isDark ? Colors.green.shade700 : Colors.green.shade200)
                                          : (isDark ? const Color(0xFF334155) : Colors.grey.shade300),
                                    ),
                                  ),
                                  child: Text(
                                    isUpcoming ? 'UPCOMING' : 'PAST',
                                    style: TextStyle(
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.bold,
                                      color: isUpcoming
                                          ? (isDark ? Colors.green.shade300 : Colors.green.shade800)
                                          : (isDark ? Colors.grey.shade400 : Colors.grey.shade600),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 3),
                          Text(
                            isEvent
                                ? (post.eventDate != null
                                    ? formatEventDateTime(post.eventDate!)
                                    : post.venue ?? 'Campus')
                                : (post.description.isEmpty
                                    ? post.category.displayName
                                    : post.description),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11.5,
                              color: isDark ? const Color(0xFFA1A1AA) : Colors.grey.shade600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                // Capacity Progress Bar
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Capacity: $count / $maxCapacity Seats',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: isDark ? const Color(0xFFA1A1AA) : Colors.grey.shade700,
                      ),
                    ),
                    Text(
                      '$percentInt% filled',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.bold,
                        color: isDark ? const Color(0xFF818CF8) : const Color(0xFF312E81),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: fillPercentage,
                    minHeight: 6,
                    backgroundColor: isDark ? const Color(0xFF262626) : Colors.grey.shade200,
                    valueColor: AlwaysStoppedAnimation<Color>(
                      percentInt >= 90
                          ? Colors.redAccent
                          : percentInt >= 50
                              ? Colors.orange
                              : (isDark ? const Color(0xFF818CF8) : const Color(0xFF312E81)),
                    ),
                  ),
                ),
                const SizedBox(height: 12),

                // Bottom Action Row
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF0A0A0A) : const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: isDark ? const Color(0xFF262626) : const Color(0xFFE2E8F0),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.people_outline,
                        size: 16,
                        color: isDark ? const Color(0xFF818CF8) : const Color(0xFF312E81),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        '$count ${count == 1 ? 'Registrant' : 'Registrants'}',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: isDark ? const Color(0xFF818CF8) : const Color(0xFF312E81),
                        ),
                      ),
                      const Spacer(),
                      Text(
                        'View Attendees →',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: isDark ? const Color(0xFF818CF8) : const Color(0xFF312E81),
                        ),
                      ),
                    ],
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