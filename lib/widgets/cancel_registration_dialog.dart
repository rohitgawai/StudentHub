import 'package:flutter/material.dart';

/// Shows a StudentHub-styled confirmation dialog before permanently cancelling
/// an event or workshop registration. Returns `true` if the user confirms.
Future<bool> showCancelRegistrationDialog(BuildContext context) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (dialogCtx) {
      final isDark = Theme.of(dialogCtx).brightness == Brightness.dark;
      final bgColor = isDark ? const Color(0xFF18181B) : Colors.white;
      final borderColor =
          isDark ? const Color(0xFF27272A) : const Color(0xFFE2E8F0);
      final titleColor = isDark ? Colors.white : const Color(0xFF0F172A);
      final bodyColor =
          isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
      final keepBgColor =
          isDark ? const Color(0xFF27272A) : const Color(0xFFF1F5F9);
      const dangerColor = Color(0xFFE11D48);

      return Dialog(
        backgroundColor: bgColor,
        elevation: 0,
        insetPadding: const EdgeInsets.symmetric(horizontal: 28),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: BorderSide(color: borderColor),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: dangerColor.withValues(alpha: isDark ? 0.16 : 0.10),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.event_busy_rounded,
                  color: dangerColor,
                  size: 26,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Cancel Registration?',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: titleColor,
                  letterSpacing: -0.2,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'You cannot register again once cancelled. Are you sure you want to cancel your registration?',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13.5,
                  height: 1.45,
                  color: bodyColor,
                ),
              ),
              const SizedBox(height: 22),
              Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 46,
                      child: TextButton(
                        style: TextButton.styleFrom(
                          backgroundColor: keepBgColor,
                          foregroundColor: titleColor,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        onPressed: () => Navigator.of(dialogCtx).pop(false),
                        child: const Text(
                          'Keep Spot',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: SizedBox(
                      height: 46,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          elevation: 0,
                          backgroundColor: dangerColor,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        onPressed: () => Navigator.of(dialogCtx).pop(true),
                        child: const Text(
                          'Cancel It',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    },
  );

  return result ?? false;
}
