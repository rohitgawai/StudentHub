import 'package:flutter/material.dart';

class MitIdInputField extends StatefulWidget {
  final String initialValue;
  final String department;
  final String year;
  final ValueChanged<String> onChanged;

  const MitIdInputField({
    super.key,
    required this.initialValue,
    required this.department,
    required this.year,
    required this.onChanged,
  });

  @override
  State<MitIdInputField> createState() => _MitIdInputFieldState();
}

class _MitIdInputFieldState extends State<MitIdInputField> {
  late TextEditingController yearCtrl;
  late TextEditingController sectionCtrl;
  late TextEditingController groupCtrl;
  late TextEditingController deptCtrl;
  late TextEditingController rollCtrl;
  static const String _fixedLevel = 'UG';

  @override
  void initState() {
    super.initState();
    _parseInitialValue();
  }

  @override
  void didUpdateWidget(covariant MitIdInputField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.department != widget.department) {
      deptCtrl.text = _defaultDeptCode(widget.department);
      _notifyCombined();
    }
  }

  String _defaultDeptCode(String department) {
    final d = department.toLowerCase();
    if (d.contains('agricultural')) return 'AGRI';
    if (d.contains('artificial intelligence') || d.contains('data science')) return 'AIDS';
    if (d.contains('basic sciences') || d.contains('humanities')) return 'BSH';
    if (d.contains('civil')) return 'CIVIL';
    if (d.contains('computer science and design') || d.contains('design')) return 'CSD';
    if (d.contains('computer science') || d.contains('cse')) return 'CSE';
    if (d.contains('electrical')) return 'EE';
    if (d.contains('electronics and computer')) return 'ECE';
    if (d.contains('telecommunication') || d.contains('entc')) return 'ENTC';
    if (d.contains('mechatronics')) return 'MCTR';
    if (d.contains('mechanical')) return 'MECH';
    if (d.contains('plastic') || d.contains('polymer')) return 'PPE';
    return 'CSE';
  }

  void _parseInitialValue() {
    var yr = '25';
    var sec = 'A';
    var grp = '03';
    var dpt = _defaultDeptCode(widget.department);
    var rll = '47401';

    if (widget.initialValue.isNotEmpty) {
      final val = widget.initialValue.trim();
      final parts = val.split('-');
      if (parts.isNotEmpty) {
        final firstPart = parts[0];
        if (firstPart.toUpperCase().startsWith('MIT')) {
          final digits = firstPart.substring(3);
          if (digits.isNotEmpty) {
            yr = digits;
          }
        }
      }
      if (parts.length >= 6) {
        sec = parts[1];
        grp = parts[2];
        if (parts[4].trim().isNotEmpty) {
          dpt = parts[4].trim().toUpperCase();
        }
        rll = parts[5];
      }
    }

    yearCtrl = TextEditingController(text: yr);
    sectionCtrl = TextEditingController(text: sec);
    groupCtrl = TextEditingController(text: grp);
    deptCtrl = TextEditingController(text: dpt);
    rollCtrl = TextEditingController(text: rll);
  }

  @override
  void dispose() {
    yearCtrl.dispose();
    sectionCtrl.dispose();
    groupCtrl.dispose();
    deptCtrl.dispose();
    rollCtrl.dispose();
    super.dispose();
  }

  void _notifyCombined() {
    final yr = yearCtrl.text.trim();
    final sec = sectionCtrl.text.trim().toUpperCase();
    final grp = groupCtrl.text.trim();
    final dpt = deptCtrl.text.trim().toUpperCase();
    final rll = rollCtrl.text.trim();
    final full =
        'MIT${yr.isEmpty ? '25' : yr}-${sec.isEmpty ? 'A' : sec}-${grp.isEmpty ? '03' : grp}-$_fixedLevel-${dpt.isEmpty ? 'CSE' : dpt}-${rll.isEmpty ? '47401' : rll}';
    widget.onChanged(full);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = isDark ? const Color(0xFF818CF8) : Theme.of(context).primaryColor;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'MIT Unique Identification Number:',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 13,
            color: isDark ? Colors.white : const Color(0xFF0F172A),
          ),
        ),
        const SizedBox(height: 8),

        // Live Combined ID Banner
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: primaryColor.withValues(alpha: isDark ? 0.15 : 0.08),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: primaryColor.withValues(alpha: isDark ? 0.4 : 0.3)),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.badge_outlined,
                size: 18,
                color: isDark ? const Color(0xFFA1A1AA) : Colors.blueGrey,
              ),
              const SizedBox(width: 8),
              SelectableText(
                'MIT${yearCtrl.text}-${sectionCtrl.text.toUpperCase()}-${groupCtrl.text}-$_fixedLevel-${deptCtrl.text.toUpperCase()}-${rollCtrl.text}',
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 15,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1.0,
                  color: primaryColor,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // OTP / Segmented Box Controls
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              // Segment 1: MIT Prefix Badge (Fixed)
              _buildBadgeBox('MIT', primaryColor, isDark),

              // Segment 2: Year Code (2 Digits Inputable)
              _buildInputBox(
                controller: yearCtrl,
                width: 50,
                maxLength: 2,
                hint: '25',
                keyboardType: TextInputType.number,
                isDark: isDark,
              ),
              _buildHyphen(),

              // Segment 3: Section (1 Char Inputable)
              _buildInputBox(
                controller: sectionCtrl,
                width: 44,
                maxLength: 1,
                hint: 'A',
                textCapitalization: TextCapitalization.characters,
                isDark: isDark,
              ),
              _buildHyphen(),

              // Segment 4: Group (2 Chars Inputable)
              _buildInputBox(
                controller: groupCtrl,
                width: 52,
                maxLength: 2,
                hint: '03',
                keyboardType: TextInputType.number,
                isDark: isDark,
              ),
              _buildHyphen(),

              // Segment 5: Level (UG Only)
              _buildBadgeBox(
                _fixedLevel,
                isDark ? const Color(0xFF60A5FA) : Colors.blueGrey.shade700,
                isDark,
              ),
              _buildHyphen(),

              // Segment 6: Branch / Dept Code (Typable)
              _buildInputBox(
                controller: deptCtrl,
                width: 72,
                maxLength: 6,
                hint: 'CSE',
                textCapitalization: TextCapitalization.characters,
                isDark: isDark,
              ),
              _buildHyphen(),

              // Segment 7: Roll Number (5 Digits OTP Box)
              _buildInputBox(
                controller: rollCtrl,
                width: 90,
                maxLength: 5,
                hint: '47401',
                keyboardType: TextInputType.number,
                isDark: isDark,
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Format auto-generates (e.g. MIT25-A-03-UG-CSE-47401)',
          style: TextStyle(
            fontSize: 11,
            color: isDark ? const Color(0xFF71717A) : Colors.grey,
          ),
        ),
      ],
    );
  }

  Widget _buildBadgeBox(String label, Color color, bool isDark) {
    return Container(
      height: 48,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color.withValues(alpha: isDark ? 0.18 : 0.12),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: isDark ? 0.5 : 0.4)),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontWeight: FontWeight.w900,
          fontSize: 14,
          fontFamily: 'monospace',
        ),
      ),
    );
  }

  Widget _buildHyphen() {
    return const Padding(
      padding: EdgeInsets.symmetric(horizontal: 4),
      child: Text(
        '-',
        style: TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w900,
          color: Colors.grey,
        ),
      ),
    );
  }

  Widget _buildInputBox({
    required TextEditingController controller,
    required double width,
    required int maxLength,
    required String hint,
    TextInputType keyboardType = TextInputType.text,
    TextCapitalization textCapitalization = TextCapitalization.none,
    bool isDark = false,
  }) {
    return SizedBox(
      width: width,
      height: 48,
      child: TextField(
        controller: controller,
        maxLength: maxLength,
        keyboardType: keyboardType,
        textCapitalization: textCapitalization,
        textAlign: TextAlign.center,
        style: TextStyle(
          fontWeight: FontWeight.bold,
          fontSize: 14,
          fontFamily: 'monospace',
          color: isDark ? Colors.white : const Color(0xFF0F172A),
        ),
        decoration: InputDecoration(
          counterText: '',
          hintText: hint,
          hintStyle: TextStyle(
            color: isDark ? const Color(0xFF71717A) : Colors.grey.shade400,
          ),
          contentPadding: const EdgeInsets.symmetric(vertical: 12),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: BorderSide(
              color: isDark ? const Color(0xFF262626) : Colors.grey.shade400,
            ),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: BorderSide(
              color: isDark ? const Color(0xFF262626) : Colors.grey.shade400,
            ),
          ),
          filled: true,
          fillColor: isDark ? const Color(0xFF18181B) : Colors.white,
        ),
        onChanged: (_) => _notifyCombined(),
      ),
    );
  }
}
