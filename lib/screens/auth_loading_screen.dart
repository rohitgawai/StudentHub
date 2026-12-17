import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../services/mock_data_service.dart';
import '../services/push_service.dart';

/// Dedicated transition loading screen shown after Create Account, Log In,
/// or Continue As so the campus feed syncs cleanly before opening Home.
class AuthLoadingScreen extends StatefulWidget {
  final String title;
  final String subtitle;
  final VoidCallback onReady;

  const AuthLoadingScreen({
    super.key,
    this.title = 'Setting up your Campus Hub',
    this.subtitle = 'Syncing your profile, feed & notifications...',
    required this.onReady,
  });

  @override
  State<AuthLoadingScreen> createState() => _AuthLoadingScreenState();
}

class _AuthLoadingScreenState extends State<AuthLoadingScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulseCtrl;
  int _stepIndex = 0;
  Timer? _stepTimer;

  static const _statusLines = [
    'Verifying campus credentials...',
    'Syncing your department feed...',
    'Preparing your StudentHub...',
  ];

  @override
  void initState() {
    super.initState();
    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    )..repeat(reverse: true);

    _stepTimer = Timer.periodic(const Duration(milliseconds: 650), (t) {
      if (!mounted) return;
      if (_stepIndex < _statusLines.length - 1) {
        setState(() => _stepIndex++);
      }
    });

    _prepareAndEnter();
  }

  Future<void> _prepareAndEnter() async {
    final dataService = Provider.of<MockDataService>(context, listen: false);
    final minDelay = Future.delayed(const Duration(milliseconds: 1400));
    try {
      await Future.wait([
        minDelay,
        dataService.syncNow().timeout(
          const Duration(seconds: 6),
          onTimeout: () {},
        ),
        PushService.instance.rebindToken().timeout(
          const Duration(seconds: 3),
          onTimeout: () {},
        ),
      ]);
    } catch (_) {
      await minDelay;
    }
    if (mounted) {
      widget.onReady();
    }
  }

  @override
  void dispose() {
    _stepTimer?.cancel();
    _pulseCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cfg = context.select((MockDataService s) => s.config);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF0A0A0A) : const Color(0xFFF8FAFC),
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 32),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                ScaleTransition(
                  scale: Tween<double>(begin: 0.94, end: 1.06).animate(
                    CurvedAnimation(parent: _pulseCtrl, curve: Curves.easeInOut),
                  ),
                  child: Container(
                    width: 78,
                    height: 78,
                    decoration: BoxDecoration(
                      color: cfg.primaryColor.withValues(alpha: isDark ? 0.2 : 0.12),
                      borderRadius: BorderRadius.circular(24),
                    ),
                    child: Icon(
                      Icons.school_rounded,
                      size: 42,
                      color: cfg.primaryColor,
                    ),
                  ),
                ),
                const SizedBox(height: 28),
                Text(
                  widget.title,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: isDark ? Colors.white : const Color(0xFF0F172A),
                  ),
                ),
                const SizedBox(height: 8),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 250),
                  child: Text(
                    _statusLines[_stepIndex],
                    key: ValueKey(_stepIndex),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13,
                      color: isDark ? const Color(0xFFA1A1AA) : const Color(0xFF64748B),
                    ),
                  ),
                ),
                const SizedBox(height: 28),
                SizedBox(
                  width: 180,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: LinearProgressIndicator(
                      minHeight: 5,
                      backgroundColor: isDark
                          ? const Color(0xFF27272A)
                          : cfg.primaryColor.withValues(alpha: 0.15),
                      valueColor: AlwaysStoppedAnimation<Color>(cfg.primaryColor),
                    ),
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
