import 'package:flutter/material.dart';
import 'attachments_section_card.dart';

/// Shared Target Audience card with side-by-side Target Department and
/// Target Academic Year dropdowns, matching the Attachments / Additional
/// card design.
class TargetAudienceCard extends StatelessWidget {
  final String subtitle;
  final String department;
  final List<String> departmentOptions;
  final ValueChanged<String> onDepartmentChanged;
  final String targetYear;
  final List<String> yearOptions;
  final ValueChanged<String?> onYearChanged;

  const TargetAudienceCard({
    super.key,
    this.subtitle = 'Select who should see this post',
    required this.department,
    required this.departmentOptions,
    required this.onDepartmentChanged,
    required this.targetYear,
    required this.yearOptions,
    required this.onYearChanged,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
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
            title: 'Target Audience',
            subtitle: subtitle,
            icon: Icons.groups_outlined,
            accentColor: const Color(0xFF2563EB),
          ),
          const SizedBox(height: 14),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: _LabeledDropdownBox(
                    label: 'Target Department',
                    icon: Icons.school_outlined,
                    value: department,
                    items: departmentOptions,
                    onChanged: (val) {
                      if (val != null) onDepartmentChanged(val);
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _LabeledDropdownBox(
                    label: 'Target Academic Year',
                    icon: Icons.calendar_month_outlined,
                    value: targetYear,
                    items: yearOptions,
                    onChanged: onYearChanged,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _LabeledDropdownBox extends StatelessWidget {
  final String label;
  final IconData icon;
  final String value;
  final List<String> items;
  final ValueChanged<String?> onChanged;

  const _LabeledDropdownBox({
    required this.label,
    required this.icon,
    required this.value,
    required this.items,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    const blue = Color(0xFF2563EB);
    final iconColor = isDark ? const Color(0xFF60A5FA) : blue;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: isDark ? Colors.grey.shade300 : const Color(0xFF1E293B),
          ),
        ),
        const SizedBox(height: 6),
        Expanded(
          child: Container(
            constraints: const BoxConstraints(minHeight: 52),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF18181B) : Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: isDark ? const Color(0xFF262626) : Colors.grey.shade300,
              ),
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                value: items.contains(value) ? value : items.first,
                isExpanded: true,
                isDense: true,
                itemHeight: null,
                icon: Icon(
                  Icons.keyboard_arrow_down_rounded,
                  size: 20,
                  color: isDark ? Colors.grey.shade400 : Colors.grey.shade600,
                ),
                menuMaxHeight: 280,
                borderRadius: BorderRadius.circular(14),
                dropdownColor: isDark ? const Color(0xFF18181B) : Colors.white,
                onChanged: onChanged,
                selectedItemBuilder: (context) {
                  return items.map((item) {
                    return Row(
                      children: [
                        Icon(icon, size: 18, color: iconColor),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            item,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              height: 1.2,
                              color: isDark ? Colors.white : const Color(0xFF0F172A),
                            ),
                          ),
                        ),
                      ],
                    );
                  }).toList();
                },
                items: items.map((item) {
                  final isSelected = item == value;
                  return DropdownMenuItem<String>(
                    value: item,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Text(
                        item,
                        style: TextStyle(
                          fontSize: 13,
                          height: 1.25,
                          fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                          color: isSelected
                              ? iconColor
                              : (isDark ? Colors.white : const Color(0xFF0F172A)),
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
