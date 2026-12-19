import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/admin_supabase_service.dart';
import '../theme/admin_theme.dart';
import '../widgets/admin_components.dart';

class BroadcastScreen extends StatefulWidget {
  const BroadcastScreen({super.key});

  @override
  State<BroadcastScreen> createState() => _BroadcastScreenState();
}

class _BroadcastScreenState extends State<BroadcastScreen> {
  final _titleController = TextEditingController();
  final _bodyController = TextEditingController();

  String _selectedBranch = 'ALL';
  String _selectedYear = 'ALL';
  bool _isSending = false;

  static const _branches = [
    'ALL',
    'Agricultural Engineering',
    'Artificial Intelligence and Data Science',
    'Basic Sciences and Humanities',
    'Civil Engineering',
    'Computer Science and Design',
    'Computer Science and Engineering',
    'Electrical Engineering',
    'Electronics and Computer Engineering',
    'Electronics and Telecommunication Engineering',
    'Mechanical Engineering',
    'Mechatronics Engineering',
    'Plastic and Polymer Engineering',
  ];

  static const _years = [
    'ALL',
    '1st Year',
    '2nd Year',
    '3rd Year',
    '4th Year',
  ];

  @override
  void dispose() {
    _titleController.dispose();
    _bodyController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDesktop = MediaQuery.of(context).size.width >= 960;

    return SingleChildScrollView(
      padding: EdgeInsets.all(isDesktop ? 28.0 : 16.0),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1280),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const AdminPageHeader(
                title: 'Broadcast announcements',
                subtitle:
                    'Send official campus-wide or department-targeted push alerts directly to student devices.',
              ),
              const SizedBox(height: 22),

              if (isDesktop)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 6, child: _buildComposerCard(context)),
                    const SizedBox(width: 20),
                    Expanded(flex: 4, child: _buildPreviewCard()),
                  ],
                )
              else
                Column(
                  children: [
                    _buildComposerCard(context),
                    const SizedBox(height: 16),
                    _buildPreviewCard(),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildComposerCard(BuildContext context) {
    final isMobile = MediaQuery.of(context).size.width < 600;

    return AdminSurfaceCard(
      color: AdminTheme.canvasCard,
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Compose notice',
            style: AdminTheme.sans(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: AdminTheme.ink,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Craft a concise title and message for push notifications.',
            style: AdminTheme.sans(fontSize: 12, color: AdminTheme.mute),
          ),
          const SizedBox(height: 20),

          Text(
            'Announcement title',
            style: AdminTheme.sans(
              fontSize: 12.5,
              fontWeight: FontWeight.w500,
              color: AdminTheme.ink,
            ),
          ),
          const SizedBox(height: 6),
          TextField(
            controller: _titleController,
            onChanged: (_) => setState(() {}),
            style: AdminTheme.sans(color: AdminTheme.ink, fontSize: 14),
            decoration: const InputDecoration(
              hintText: 'e.g., Mid-term exam schedule published',
            ),
          ),
          const SizedBox(height: 16),

          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Message body',
                style: AdminTheme.sans(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                  color: AdminTheme.ink,
                ),
              ),
              Text(
                '${_bodyController.text.length} chars',
                style: AdminTheme.mono(fontSize: 11, color: AdminTheme.mute),
              ),
            ],
          ),
          const SizedBox(height: 6),
          TextField(
            controller: _bodyController,
            onChanged: (_) => setState(() {}),
            maxLines: 5,
            style: AdminTheme.sans(color: AdminTheme.ink, fontSize: 14),
            decoration: const InputDecoration(
              hintText: 'Write clear details students should know...',
              alignLabelWithHint: true,
            ),
          ),
          const SizedBox(height: 18),

          Text(
            'Audience targeting',
            style: AdminTheme.sans(
              fontSize: 12.5,
              fontWeight: FontWeight.w500,
              color: AdminTheme.ink,
            ),
          ),
          const SizedBox(height: 8),
          if (isMobile) ...[
            _buildCompactSelector(
              label: 'Department',
              value: _selectedBranch,
              items: _branches,
              display: (v) => v == 'ALL' ? 'All Departments' : v,
              onChanged: (v) => setState(() => _selectedBranch = v),
            ),
            const SizedBox(height: 12),
            _buildCompactSelector(
              label: 'Academic year',
              value: _selectedYear,
              items: _years,
              display: (v) => v == 'ALL' ? 'All Years' : v,
              onChanged: (v) => setState(() => _selectedYear = v),
            ),
          ] else
            Row(
              children: [
                Expanded(
                  child: _buildCompactSelector(
                    label: 'Department',
                    value: _selectedBranch,
                    items: _branches,
                    display: (v) => v == 'ALL' ? 'All Departments' : v,
                    onChanged: (v) => setState(() => _selectedBranch = v),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: _buildCompactSelector(
                    label: 'Academic year',
                    value: _selectedYear,
                    items: _years,
                    display: (v) => v == 'ALL' ? 'All Years' : v,
                    onChanged: (v) => setState(() => _selectedYear = v),
                  ),
                ),
              ],
            ),
          const SizedBox(height: 24),

          SizedBox(
            width: double.infinity,
            height: 42,
            child: ElevatedButton.icon(
              onPressed:
                  _isSending ? null : () => _handleSendBroadcast(context),
              icon: _isSending
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        color: AdminTheme.onPrimary,
                        strokeWidth: 2,
                      ),
                    )
                  : const Icon(Icons.send_rounded, size: 16),
              label: Text(
                _isSending ? 'Broadcasting notice…' : 'Broadcast notice now',
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Bounded-height dropdown in `canvasOverlay` so long department lists never
  /// swallow the whole screen.
  Widget _buildCompactSelector({
    required String label,
    required String value,
    required List<String> items,
    required String Function(String) display,
    required ValueChanged<String> onChanged,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: AdminTheme.sans(fontSize: 11, color: AdminTheme.mute),
        ),
        const SizedBox(height: 5),
        DropdownButtonFormField<String>(
          initialValue: value,
          isExpanded: true,
          menuMaxHeight: 300,
          dropdownColor: AdminTheme.canvasOverlay,
          icon: const Icon(
            Icons.keyboard_arrow_down_rounded,
            color: AdminTheme.mute,
            size: 18,
          ),
          style: AdminTheme.sans(color: AdminTheme.ink, fontSize: 13),
          decoration: const InputDecoration(
            contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          ),
          items: [
            for (final item in items)
              DropdownMenuItem(
                value: item,
                child: Text(
                  display(item),
                  overflow: TextOverflow.ellipsis,
                  maxLines: 1,
                ),
              ),
          ],
          onChanged: (v) {
            if (v != null) onChanged(v);
          },
        ),
      ],
    );
  }

  Widget _buildPreviewCard() {
    final title = _titleController.text.trim().isEmpty
        ? 'Your announcement title'
        : _titleController.text.trim();
    final body = _bodyController.text.trim().isEmpty
        ? 'The push notification message body will appear here exactly as students see it.'
        : _bodyController.text.trim();

    return AdminSurfaceCard(
      color: AdminTheme.canvasSoft,
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.notifications_active_outlined,
                size: 16,
                color: AdminTheme.link,
              ),
              const SizedBox(width: 8),
              Text(
                'Live push preview',
                style: AdminTheme.sans(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: AdminTheme.ink,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AdminTheme.canvas,
              borderRadius: BorderRadius.circular(AdminTheme.radiusCard),
              border: Border.all(color: AdminTheme.hairline),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: Image.asset(
                        'assets/images/app_logo.png',
                        width: 18,
                        height: 18,
                        fit: BoxFit.cover,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'StudentHub',
                      style: AdminTheme.sans(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w500,
                        color: AdminTheme.mute,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      'now',
                      style: AdminTheme.mono(
                        fontSize: 10.5,
                        color: AdminTheme.mute,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  title,
                  style: AdminTheme.sans(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: _titleController.text.trim().isEmpty
                        ? AdminTheme.mute
                        : AdminTheme.ink,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
                Text(
                  body,
                  style: AdminTheme.sans(
                    fontSize: 12.5,
                    color: _bodyController.text.trim().isEmpty
                        ? AdminTheme.mute
                        : AdminTheme.body,
                    height: 1.4,
                  ),
                  maxLines: 4,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          const Divider(height: 1, color: AdminTheme.hairline),
          const SizedBox(height: 14),
          Text(
            'DELIVERY TARGET',
            style: AdminTheme.sans(
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
              color: AdminTheme.mute,
              letterSpacing: 0.6,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              AdminStatusBadge(
                label: _selectedBranch == 'ALL'
                    ? 'All Departments'
                    : _selectedBranch,
                color: AdminTheme.link,
                icon: Icons.apartment_rounded,
              ),
              AdminStatusBadge(
                label: _selectedYear == 'ALL' ? 'All Years' : _selectedYear,
                color: AdminTheme.purpleAccent,
                icon: Icons.school_outlined,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _handleSendBroadcast(BuildContext context) async {
    if (_titleController.text.trim().isEmpty ||
        _bodyController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content:
              Text('Please enter both title and body for the announcement.'),
          backgroundColor: AdminTheme.statusDanger,
        ),
      );
      return;
    }

    setState(() => _isSending = true);

    final service = Provider.of<AdminSupabaseService>(context, listen: false);
    final messenger = ScaffoldMessenger.of(context);
    final success = await service.sendBroadcastAnnouncement(
      title: _titleController.text.trim(),
      body: _bodyController.text.trim(),
      targetBranch: _selectedBranch,
      targetYear: _selectedYear,
    );

    if (!mounted) return;
    setState(() => _isSending = false);

    if (success) {
      _titleController.clear();
      _bodyController.clear();
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Broadcast push notification sent successfully.'),
          backgroundColor: AdminTheme.statusOnline,
        ),
      );
    } else {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Failed to send broadcast alert. Please try again.'),
          backgroundColor: AdminTheme.statusDanger,
        ),
      );
    }
  }
}
