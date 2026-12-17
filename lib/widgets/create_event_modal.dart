import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/form_models.dart';
import '../models/post_model.dart';
import '../services/mock_data_service.dart';
import '../utils/date_formatter.dart';
import 'attachments_section_card.dart';
import 'target_audience_card.dart';

class CreateEventModal extends StatefulWidget {
  const CreateEventModal({super.key});

  @override
  State<CreateEventModal> createState() => _CreateEventModalState();
}

class _CreateEventModalState extends State<CreateEventModal> {
  final _formKey = GlobalKey<FormState>();
  final titleController = TextEditingController();
  final descController = TextEditingController();
  final venueController = TextEditingController();
  final maxSeatsController = TextEditingController(text: '100');
  String? targetYear;
  String? selectedImageUrl;
  String? selectedOriginalImageUrl;
  PostCategory eventKind = PostCategory.event;
  bool _isPublishing = false;

  List<PostAttachment> attachedPdfs = [];
  List<PostLink> links = [];
  FormDefinition? form;

  late String department;
  DateTime eventDate = DateTime.now().add(const Duration(days: 3));
  DateTime regDeadline = DateTime.now().add(const Duration(days: 2));

  @override
  void initState() {
    super.initState();
    final dataService = Provider.of<MockDataService>(context, listen: false);
    final userDept = dataService.currentUser.department;
    final options = ['All Departments', ...dataService.config.departments];
    department = options.contains(userDept) ? userDept : 'All Departments';
    final userYear = dataService.currentUser.year.trim();
    final selectableYears = dataService.config.academicYears
        .where((y) => y.trim().toLowerCase() != 'postgraduate')
        .toList();
    targetYear = selectableYears.contains(userYear) ? userYear : null;
  }

  @override
  void dispose() {
    titleController.dispose();
    descController.dispose();
    venueController.dispose();
    maxSeatsController.dispose();
    super.dispose();
  }

  Future<void> _publishEvent() async {
    final dataService = Provider.of<MockDataService>(context, listen: false);

    if (!_formKey.currentState!.validate()) return;

    final image = selectedImageUrl;
    if (image == null || image.trim().isEmpty) {
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          icon: const Icon(Icons.image_not_supported_outlined,
              color: Colors.orange, size: 40),
          title: const Text('Cover image required'),
          content: const Text(
            'Please upload a cover image before publishing your event.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('OK'),
            ),
          ],
        ),
      );
      return;
    }

    // Lock the button while the event is being added (prevents a double-tap
    // that would publish the same event twice).
    setState(() => _isPublishing = true);

    final maxCap = int.tryParse(maxSeatsController.text.trim()) ?? 100;

    final newEvent = PostModel(
      id: 'pst_${DateTime.now().millisecondsSinceEpoch}',
      title: titleController.text.trim(),
      description: descController.text.trim(),
      category: eventKind,
      department: department,
      targetYear: targetYear,
      authorName: dataService.currentUser.name,
      authorRole: dataService.activeRole,
      authorId: dataService.currentUser.id,
      authorAvatarUrl: dataService.currentUser.avatarUrl,
      timestamp: DateTime.now(),
      imageUrl: selectedImageUrl,
      originalImageUrl: selectedOriginalImageUrl,
      venue: venueController.text.trim(),
      eventDate: eventDate,
      registrationDeadline: regDeadline,
      maxParticipants: maxCap,
      registeredUserIds: const [],
      attachments: attachedPdfs,
      links: links,
      form: form,
    );

    dataService.addPost(newEvent);
    Navigator.of(context).pop();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('🚀 Event published to Campus Feed & Events Hub!'),
        backgroundColor: Colors.green,
      ),
    );
  }

  Future<DateTime?> _pickEventDateTime({
    required DateTime initial,
    required DateTime first,
    required DateTime last,
  }) async {
    // Clamp into the picker's allowed range: a pre-filled date (e.g. an edited
    // event's original date) can be outside [first, last] and would crash
    // showDatePicker with an assertion.
    var clampedInitial = initial;
    if (clampedInitial.isBefore(first)) clampedInitial = first;
    if (clampedInitial.isAfter(last)) clampedInitial = last;
    final date = await showDatePicker(
      context: context,
      initialDate: clampedInitial,
      firstDate: first,
      lastDate: last,
    );
    if (date == null) return null;
    if (!mounted) return null;

    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initial),
    );
    if (time == null) return null;
    if (!mounted) return null;

    return DateTime(date.year, date.month, date.day, time.hour, time.minute);
  }

  @override
  Widget build(BuildContext context) {
    final dataService = Provider.of<MockDataService>(context);
    final cfg = dataService.config;
    final departmentOptions = ['All Departments', ...cfg.departments];
    final selectableYears = cfg.academicYears
        .where((y) => y.trim().toLowerCase() != 'postgraduate')
        .toList();
    final yearOptions = ['All Academic Years', ...selectableYears];
    final isWorkshop = eventKind == PostCategory.workshop;

    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF000000) : const Color(0xFFF8FAFC),
      appBar: AppBar(
        backgroundColor: isDark ? const Color(0xFF121212) : Colors.white,
        elevation: 0,
        scrolledUnderElevation: 1,
        title: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFFFF6B6B), Color(0xFFFF8E53)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(10),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFFFF6B6B).withValues(alpha: 0.3),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: const Icon(Icons.celebration_rounded, color: Colors.white, size: 19),
            ),
            const SizedBox(width: 10),
            Text(
              'Event & Workshop',
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 17.5,
                color: isDark ? Colors.white : const Color(0xFF0F172A),
                letterSpacing: -0.2,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: Icon(Icons.close_rounded, color: isDark ? Colors.grey.shade400 : const Color(0xFF64748B)),
            tooltip: 'Close',
            onPressed: () => Navigator.of(context).pop(),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
          physics: const BouncingScrollPhysics(),
          children: [
            // Kind Selector (Modern Pill Switcher)
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF18181B) : const Color(0xFFE2E8F0).withValues(alpha: 0.7),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: _EventKindTab(
                      icon: Icons.celebration_rounded,
                      label: 'Campus Event',
                      selected: !isWorkshop,
                      isDark: isDark,
                      onTap: () => setState(() => eventKind = PostCategory.event),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: _EventKindTab(
                      icon: Icons.handyman_rounded,
                      label: 'Workshop',
                      selected: isWorkshop,
                      isDark: isDark,
                      onTap: () => setState(() => eventKind = PostCategory.workshop),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // Event Details Card
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF121212) : Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: isDark ? const Color(0xFF262626) : const Color(0xFFE2E8F0),
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: isDark ? 0.3 : 0.03),
                    blurRadius: 10,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AttachmentsCardHeader(
                    title: isWorkshop ? 'Workshop Details' : 'Event Details',
                    subtitle: isWorkshop
                        ? 'Add the main information about the workshop'
                        : 'Add the main information about the event',
                    icon: Icons.info_outline_rounded,
                    accentColor: Colors.orange,
                  ),
                  const SizedBox(height: 14),

                  TextFormField(
                    controller: titleController,
                    decoration: InputDecoration(
                      labelText: isWorkshop ? 'Workshop Title' : 'Event Title',
                      hintText: isWorkshop
                          ? 'e.g. Hands-On Flutter & Firebase Workshop'
                          : 'e.g. HackCampus 2026 24-Hour Hackathon',
                      prefixIcon: const Icon(Icons.event_note_rounded, color: Colors.orange),
                      filled: true,
                      fillColor: isDark ? const Color(0xFF18181B) : const Color(0xFFF8FAFC),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide(
                          color: isDark ? const Color(0xFF262626) : Colors.grey.shade300,
                        ),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide(
                          color: isDark ? const Color(0xFF262626) : Colors.grey.shade300,
                        ),
                      ),
                    ),
                    validator: (v) => v == null || v.trim().isEmpty
                        ? (isWorkshop ? 'Enter workshop title' : 'Enter event title')
                        : null,
                  ),
                  const SizedBox(height: 12),

                  TextFormField(
                    controller: descController,
                    maxLines: 3,
                    decoration: InputDecoration(
                      labelText: isWorkshop ? 'Workshop Description' : 'Event Description',
                      hintText: isWorkshop
                          ? 'Topics covered, prerequisites, hands-on requirements...'
                          : 'Rules, prerequisites, agenda and team details...',
                      prefixIcon: const Icon(Icons.description_outlined, color: Colors.orange),
                      alignLabelWithHint: true,
                      filled: true,
                      fillColor: isDark ? const Color(0xFF18181B) : const Color(0xFFF8FAFC),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide(
                          color: isDark ? const Color(0xFF262626) : Colors.grey.shade300,
                        ),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide(
                          color: isDark ? const Color(0xFF262626) : Colors.grey.shade300,
                        ),
                      ),
                    ),
                    validator: (v) => v == null || v.trim().isEmpty
                        ? (isWorkshop ? 'Enter workshop details' : 'Enter event details')
                        : null,
                  ),
                  const SizedBox(height: 12),

                  TextFormField(
                    controller: venueController,
                    decoration: InputDecoration(
                      labelText: 'Venue / Hall / Lab',
                      hintText: 'e.g. Main Auditorium / Lab 302',
                      prefixIcon: const Icon(Icons.location_on_outlined, color: Colors.orange),
                      filled: true,
                      fillColor: isDark ? const Color(0xFF18181B) : const Color(0xFFF8FAFC),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide(
                          color: isDark ? const Color(0xFF262626) : Colors.grey.shade300,
                        ),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide(
                          color: isDark ? const Color(0xFF262626) : Colors.grey.shade300,
                        ),
                      ),
                    ),
                    validator: (v) => v == null || v.trim().isEmpty ? 'Enter venue' : null,
                  ),
                  const SizedBox(height: 12),

                  TextFormField(
                    controller: maxSeatsController,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: 'Max Capacity',
                      prefixIcon: const Icon(Icons.groups_outlined, color: Colors.orange),
                      filled: true,
                      fillColor: isDark ? const Color(0xFF18181B) : const Color(0xFFF8FAFC),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide(
                          color: isDark ? const Color(0xFF262626) : Colors.grey.shade300,
                        ),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide(
                          color: isDark ? const Color(0xFF262626) : Colors.grey.shade300,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // Target Audience Card
            TargetAudienceCard(
              subtitle: isWorkshop
                  ? 'Select who should see this workshop'
                  : 'Select who should see this event',
              department: department,
              departmentOptions: departmentOptions,
              onDepartmentChanged: (val) => setState(() => department = val),
              targetYear: targetYear ?? 'All Academic Years',
              yearOptions: yearOptions,
              onYearChanged: (val) {
                setState(() {
                  targetYear = (val == 'All Academic Years') ? null : val;
                });
              },
            ),
            const SizedBox(height: 14),

            // Attachments (Image & PDF)
            AttachmentsSectionCard(
              initialImageUrl: selectedImageUrl,
              bannerAspectRatio: 2.8,
              onImageSelected: (url) {
                setState(() => selectedImageUrl = url);
              },
              onOriginalImageSelected: (url) {
                setState(() => selectedOriginalImageUrl = url);
              },
              onPdfsChanged: (attachments) {
                setState(() => attachedPdfs = attachments);
              },
            ),
            const SizedBox(height: 14),

            // Additional (Link & Form)
            AdditionalSectionCard(
              subtitle: isWorkshop
                  ? 'Add a link or create a form for this workshop'
                  : 'Add a link or create a form for this event',
              initialFormLabel: titleController.text.trim().isEmpty
                  ? (isWorkshop ? 'Workshop Registration' : 'Event Registration')
                  : titleController.text.trim(),
              onLinksChanged: (links) => setState(() => this.links = links),
              onFormChanged: (form) => setState(() => this.form = form),
            ),
            const SizedBox(height: 14),

            // Date & Deadline Schedule Cards
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF121212) : Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: isDark ? const Color(0xFF262626) : const Color(0xFFE2E8F0),
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: isDark ? 0.3 : 0.03),
                    blurRadius: 10,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AttachmentsCardHeader(
                    title: 'Date & Schedule',
                    subtitle: isWorkshop
                        ? 'Set workshop date and registration deadline'
                        : 'Set event date and registration deadline',
                    icon: Icons.calendar_month_rounded,
                    accentColor: Colors.orange,
                  ),
                  const SizedBox(height: 12),

                  ListTile(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                      side: BorderSide(
                        color: isDark ? const Color(0xFF262626) : Colors.grey.shade200,
                      ),
                    ),
                    tileColor: isDark ? const Color(0xFF18181B) : const Color(0xFFF8FAFC),
                    leading: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: Colors.orange.shade500.withValues(alpha: 0.15),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.event_rounded, color: Colors.orange, size: 20),
                    ),
                    title: Text(
                      isWorkshop ? 'Workshop Date & Time' : 'Event Date & Time',
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                    ),
                    subtitle: Text(formatEventDateTime(eventDate)),
                    trailing: const Icon(Icons.edit_calendar_rounded, size: 20),
                    onTap: () async {
                      final d = await _pickEventDateTime(
                        initial: eventDate,
                        first: DateTime.now(),
                        last: DateTime.now().add(const Duration(days: 365)),
                      );
                      if (d != null) {
                        setState(() => eventDate = d);
                      }
                    },
                  ),
                  const SizedBox(height: 10),

                  ListTile(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                      side: BorderSide(
                        color: isDark ? const Color(0xFF262626) : Colors.grey.shade200,
                      ),
                    ),
                    tileColor: isDark ? const Color(0xFF18181B) : const Color(0xFFF8FAFC),
                    leading: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: Colors.red.shade500.withValues(alpha: 0.15),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.timer_outlined, color: Colors.red, size: 20),
                    ),
                    title: const Text(
                      'Registration Deadline',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                    ),
                    subtitle: Text(formatEventDateTime(regDeadline)),
                    trailing: const Icon(Icons.edit_calendar_rounded, size: 20),
                    onTap: () async {
                      final d = await _pickEventDateTime(
                        initial: regDeadline,
                        first: DateTime.now(),
                        last: eventDate,
                      );
                      if (d != null) {
                        setState(() => regDeadline = d);
                      }
                    },
                  ),
                ],
              ),
            ),

            const SizedBox(height: 24),

            // Glowing Publish Button
            Container(
              height: 52,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFFFF6B6B), Color(0xFFFF8E53)],
                ),
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFFFF6B6B).withValues(alpha: 0.35),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.transparent,
                  shadowColor: Colors.transparent,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                onPressed: _isPublishing ? null : _publishEvent,
                child: _isPublishing
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2.5,
                        ),
                      )
                    : Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.rocket_launch_rounded, color: Colors.white, size: 20),
                          const SizedBox(width: 8),
                          Text(
                            isWorkshop ? 'Publish Workshop' : 'Publish Event',
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                              letterSpacing: 0.3,
                            ),
                          ),
                        ],
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EventKindTab extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool selected;
  final bool isDark;
  final VoidCallback onTap;

  const _EventKindTab({
    required this.icon,
    required this.label,
    required this.selected,
    required this.isDark,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final activeColor = isDark ? const Color(0xFFFF8E53) : const Color(0xFFEA580C);
    final inactiveColor = isDark ? Colors.grey.shade400 : const Color(0xFF475569);

    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
        padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 12),
        decoration: BoxDecoration(
          color: selected
              ? (isDark ? const Color(0xFF27272A) : Colors.white)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(11),
          boxShadow: selected
              ? [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: isDark ? 0.35 : 0.08),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ]
              : null,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 18,
              color: selected ? activeColor : inactiveColor,
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                  color: selected
                      ? (isDark ? Colors.white : const Color(0xFF0F172A))
                      : inactiveColor,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

