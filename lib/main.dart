import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'config/supabase_config.dart';
import 'models/post_model.dart';
import 'models/user_model.dart';
import 'services/mock_data_service.dart';
import 'services/local_store_service.dart';
import 'services/push_service.dart';
import 'services/deep_link_service.dart';
import 'services/analytics_service.dart';
import 'services/update_service.dart';
import 'theme/app_theme.dart';
import 'screens/splash_screen.dart';
import 'screens/auth_screen.dart';
import 'screens/auth_loading_screen.dart';
import 'screens/progressive_form_screen.dart';
import 'screens/home_feed_screen.dart';
import 'screens/events_screen.dart';
import 'screens/discover_screen.dart';
import 'screens/profile_screen.dart';
import 'screens/notifications_screen.dart';
import 'screens/student_hub_ai_screen.dart';
import 'widgets/create_post_modal.dart';
import 'widgets/create_event_modal.dart';
import 'widgets/create_gallery_modal.dart';
import 'widgets/post_detail_modal.dart';

Future<void>? _startupSessionFuture;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Fast unawaited local warm-up so runApp() starts on frame 1 immediately.
  unawaited(LocalStoreService.instance.warmUp());
  final dataService = MockDataService();
  _startupSessionFuture = _initBackend(dataService);
  runApp(
    ChangeNotifierProvider.value(
      value: dataService,
      child: const StudentHubApp(),
    ),
  );
}

Future<void> _initBackend(MockDataService dataService) async {
  try {
    await Supabase.initialize(
      url: SupabaseConfig.url,
      publishableKey: SupabaseConfig.anonKey,
    );
  } catch (e) {
    // Backend unavailable: continue with local/mock dataset.
    debugPrint('StudentHub: Supabase init skipped: $e');
    return;
  }
  await dataService.verifyOrRecoverSessionOnStartup();
  unawaited(dataService.syncNow());
  // OS-level push: registers the device token and listens for new-post pushes.
  // Safe to run even when Firebase config is present but the backend is down.
  try {
    await PushService.instance.init(dataService: dataService);
  } catch (e) {
    debugPrint('StudentHub: push init failed: $e');
  }
  try {
    await DeepLinkService.instance.init();
  } catch (e) {
    debugPrint('StudentHub: deep link init failed: $e');
  }
  await AnalyticsService.instance.init();
  if (!dataService.isLoggedOut && dataService.currentUser.id.isNotEmpty) {
    final user = dataService.currentUser;
    await AnalyticsService.instance.setUser(
      userId: user.id,
      role: user.roles.map((r) => r.name).join(','),
      department: user.department,
      year: user.year,
    );
  }
}

class StudentHubApp extends StatelessWidget {
  const StudentHubApp({super.key});

  @override
  Widget build(BuildContext context) {
    final cfg = context.select((MockDataService s) => s.config);
    final themeMode = context.select((MockDataService s) => s.themeMode);
    return MaterialApp(
      title: cfg.appName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme(cfg),
      darkTheme: AppTheme.darkTheme(cfg),
      themeMode: themeMode,
      themeAnimationDuration: const Duration(milliseconds: 350),
      themeAnimationCurve: Curves.easeInOut,
      navigatorObservers: [AnalyticsService.instance.observer],
      builder: (context, child) {
        return MediaQuery.withClampedTextScaling(
          minScaleFactor: 0.95,
          maxScaleFactor: 1.0,
          child: child ?? const SizedBox.shrink(),
        );
      },
      home: const AppRoot(),
    );
  }
}

class AppRoot extends StatefulWidget {
  const AppRoot({super.key});

  @override
  State<AppRoot> createState() => _AppRootState();
}

class _AppRootState extends State<AppRoot> {
  bool _showSplash = true;

  Future<void> _finishSplash() async {
    final pending = _startupSessionFuture;
    if (pending != null) {
      try {
        await pending.timeout(const Duration(milliseconds: 1200));
      } catch (_) {}
    }
    if (mounted) {
      setState(() => _showSplash = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_showSplash) {
      return SplashScreen(
        onGetStarted: () {
          unawaited(_finishSplash());
        },
      );
    }
    return const MainNavigationContainer();
  }
}

class MainNavigationContainer extends StatefulWidget {
  const MainNavigationContainer({super.key});

  @override
  State<MainNavigationContainer> createState() =>
      _MainNavigationContainerState();
}

class _MainNavigationContainerState extends State<MainNavigationContainer> with WidgetsBindingObserver {
  int currentIndex = 0;
  // Starts false: anonymous/seed auto-login is not allowed. The app opens
  // straight to the feed only after a real login or a restored session that
  // completed onboarding (see restoredCompletedSession below).
  bool isAuthenticated = false;
  bool _showAuthLoading = false;

  final GlobalKey _homeKey = GlobalKey();
  final GlobalKey _eventsKey = GlobalKey();
  final GlobalKey _discoverKey = GlobalKey();

  late final List<Widget> screens = [
    HomeFeedScreen(key: _homeKey),
    EventsScreen(key: _eventsKey),
    DiscoverScreen(key: _discoverKey),
    const ProfileScreen(),
  ];

  void _handleBottomNavTap(int idx) {
    if (currentIndex == idx) {
      if (idx == 0) {
        (_homeKey.currentState as dynamic)?.scrollToTop();
      } else if (idx == 1) {
        (_eventsKey.currentState as dynamic)?.scrollToTop();
      } else if (idx == 2) {
        (_discoverKey.currentState as dynamic)?.scrollToTop();
      }
    } else {
      setState(() => currentIndex = idx);
      const tabNames = ['HomeFeed', 'Events', 'Discover', 'Profile'];
      if (idx >= 0 && idx < tabNames.length) {
        unawaited(AnalyticsService.instance.logScreen(tabNames[idx]));
      }
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    PushService.instance.openCategory.addListener(_handlePushTap);
    PushService.instance.targetPostId.addListener(_handlePushTap);
    PushService.instance.openNotifications.addListener(_handleNotificationsPushTap);
    PushService.instance.triggerAppUpdate.addListener(_handleAppUpdatePushTap);

    // Initialize OTA auto-update listener (notices delivered as push & in-app bell text)
    UpdateService.instance.initialize(() => context);

    // If app was opened from terminated state by tapping a push notification:
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        if (PushService.instance.triggerAppUpdate.value) {
          _handleAppUpdatePushTap();
        } else if (PushService.instance.openNotifications.value) {
          _handleNotificationsPushTap();
        } else if (PushService.instance.targetPostId.value != null &&
            PushService.instance.targetPostId.value!.isNotEmpty) {
          _handlePushTap();
        }
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // App lifecycle changes without intrusive modal interruptions
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    PushService.instance.openCategory.removeListener(_handlePushTap);
    PushService.instance.targetPostId.removeListener(_handlePushTap);
    PushService.instance.openNotifications.removeListener(_handleNotificationsPushTap);
    PushService.instance.triggerAppUpdate.removeListener(_handleAppUpdatePushTap);
    super.dispose();
  }

  void _handleAppUpdatePushTap() {
    if (PushService.instance.triggerAppUpdate.value) {
      PushService.instance.triggerAppUpdate.value = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          UpdateService.instance.checkForUpdate(context, silent: false, forceShow: true);
        }
      });
    }
  }

  void _handleNotificationsPushTap() {
    if (PushService.instance.openNotifications.value) {
      PushService.instance.openNotifications.value = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (c) => const NotificationsScreen(),
            ),
          );
        }
      });
    }
  }

  void _handlePushTap() {
    final category = PushService.instance.openCategory.value;
    final postId = PushService.instance.targetPostId.value;
    final targetIndex = category == PostCategory.event ? 1 : 0;
    if (currentIndex != targetIndex) {
      setState(() => currentIndex = targetIndex);
    }
    if (postId != null &&
        postId.isNotEmpty &&
        !postId.startsWith('announcement_')) {
      PushService.instance.targetPostId.value = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          PostDetailModal.show(context, postId);
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final dataService = Provider.of<MockDataService>(context);
    final user = dataService.currentUser;
    final isLoggedOut = dataService.isLoggedOut;

    if (isLoggedOut) {
      if (dataService.logoutReason != null && !dataService.wasLoggedOutFromAnotherDevice) {
        final reason = dataService.logoutReason;
        dataService.logoutReason = null;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(reason ?? ''),
                behavior: SnackBarBehavior.floating,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                backgroundColor: const Color(0xFF1E293B),
                duration: const Duration(seconds: 4),
              ),
            );
          }
        });
      }
      return AuthScreen(
        onLoginComplete: () {
          setState(() {
            isAuthenticated = true;
            _showAuthLoading = true;
          });
        },
      );
    }

    if (dataService.isLoading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    if (dataService.pendingAuthLoading || _showAuthLoading) {
      return AuthLoadingScreen(
        onReady: () {
          dataService.pendingAuthLoading = false;
          if (mounted) {
            setState(() => _showAuthLoading = false);
          }
        },
      );
    }

    if (!isAuthenticated && !dataService.restoredCompletedSession) {
      return AuthScreen(
        onLoginComplete: () {
          setState(() {
            isAuthenticated = true;
            _showAuthLoading = true;
          });
        },
      );
    }

    if (!user.hasCompletedProgressiveForm) {
      return ProgressiveFormScreen(
        onComplete: () {
          setState(() {});
        },
      );
    }

    final cfg = context.select((MockDataService s) => s.config);
    final unreadNotifs = context.select(
      (MockDataService s) => s.notifications.where((n) => !n.isRead).length,
    );
    final activeRole = context.select((MockDataService s) => s.activeRole);
    // Publishing is reserved for elevated roles: a pure Student view has no
    // Create button (switch roles in Profile to publish).
    final canCreate = activeRole != UserRole.student;

    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 16,
        title: RichText(
          text: TextSpan(
            style: TextStyle(
              fontSize: 22,
              color: isDark ? Colors.white : const Color(0xFF0F172A),
              letterSpacing: -0.3,
              height: 1.1,
            ),
            children: [
              TextSpan(
                text: 'Student',
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: isDark ? Colors.white : const Color(0xFF0F172A),
                ),
              ),
              TextSpan(
                text: 'Hub',
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  color: isDark ? const Color(0xFF2979FF) : const Color(0xFF0038D8),
                ),
              ),
            ],
          ),
        ),
        actions: [
          // StudentHub AI shortcut
          IconButton(
            icon: const Icon(Icons.auto_awesome_outlined),
            tooltip: 'StudentHub AI',
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (c) => const StudentHubAiScreen(),
                ),
              );
            },
          ),
          // Notification Bell with Badge
          Stack(
            children: [
              IconButton(
                icon: const Icon(Icons.notifications_outlined),
                tooltip: 'Notifications',
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (c) => const NotificationsScreen(),
                    ),
                  );
                },
              ),
              if (unreadNotifs > 0)
                Positioned(
                  right: 8,
                  top: 8,
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: const BoxDecoration(
                      color: Colors.red,
                      shape: BoxShape.circle,
                    ),
                    constraints: const BoxConstraints(
                      minWidth: 16,
                      minHeight: 16,
                    ),
                    child: Text(
                      '$unreadNotifs',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 9,
                        fontWeight: FontWeight.bold,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
            ],
          ),
          if (currentIndex == 3) ...[
            const ProfileOptionsMenu(),
          ],
          const SizedBox(width: 8),
        ],
      ),

      // Body Navigation Screen
      body: IndexedStack(index: currentIndex, children: screens),

      // Bottom Navigation with active-tab pill and centered Create for elevated roles
      bottomNavigationBar: _PillNavigationBar(
        currentIndex: currentIndex,
        activeColor: cfg.primaryColor,
        canCreate: canCreate,
        onTap: _handleBottomNavTap,
        onCreateTap: () => _showCreateOptionsSheet(
          context,
          dataService: context.read<MockDataService>(),
        ),
      ),
    );
  }

  void _showCreateOptionsSheet(
    BuildContext context, {
    required MockDataService dataService,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) {
        return Container(
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF121212) : Colors.white,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.5 : 0.1),
                blurRadius: 24,
                offset: const Offset(0, -4),
              ),
            ],
          ),
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Top Drag Handle
                  Center(
                    child: Container(
                      width: 40,
                      height: 4.5,
                      decoration: BoxDecoration(
                        color: isDark ? const Color(0xFF262626) : const Color(0xFFE2E8F0),
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),

                  // Header with title and close button
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'What would you like to publish?',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                              color: isDark ? Colors.white : const Color(0xFF0F172A),
                              letterSpacing: -0.3,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            'Share updates, organize campus events, or photos',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w400,
                              color: isDark ? const Color(0xFFA1A1AA) : const Color(0xFF64748B),
                            ),
                          ),
                        ],
                      ),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        icon: Icon(
                          Icons.close_rounded,
                          size: 20,
                          color: isDark ? const Color(0xFFA1A1AA) : const Color(0xFF94A3B8),
                        ),
                        onPressed: () => Navigator.of(ctx).pop(),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),

                  // 1. Create Event & Workshop
                  _buildPublishOptionCard(
                    title: 'Event & Workshop',
                    subtitle: 'Host competitions, hackathons & sessions with registrations',
                    badgeGradient: const [Color(0xFFFF6B6B), Color(0xFFFF8E53)],
                    icon: Icons.celebration_rounded,
                    isDark: isDark,
                    onTap: () {
                      Navigator.of(ctx).pop();
                      showDialog(
                        context: context,
                        builder: (c) => const CreateEventModal(),
                      );
                    },
                  ),
                  const SizedBox(height: 12),

                  // 2. Create Campus Post
                  _buildPublishOptionCard(
                    title: 'Campus Post',
                    subtitle: 'Post announcements, achievements, notes & academic updates',
                    badgeGradient: const [Color(0xFF3B82F6), Color(0xFF1D4ED8)],
                    icon: Icons.campaign_rounded,
                    isDark: isDark,
                    onTap: () {
                      Navigator.of(ctx).pop();
                      showDialog(
                        context: context,
                        builder: (c) => const CreatePostModal(),
                      );
                    },
                  ),
                  const SizedBox(height: 12),

                  // 3. Upload Photo Gallery
                  _buildPublishOptionCard(
                    title: 'Photo Gallery',
                    subtitle: 'Publish campus event highlights & photo albums',
                    badgeGradient: const [Color(0xFF10B981), Color(0xFF047857)],
                    icon: Icons.collections_rounded,
                    isDark: isDark,
                    onTap: () {
                      Navigator.of(ctx).pop();
                      showDialog(
                        context: context,
                        builder: (c) => const CreateGalleryModal(),
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildPublishOptionCard({
    required String title,
    required String subtitle,
    required List<Color> badgeGradient,
    required IconData icon,
    required bool isDark,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        splashColor: badgeGradient.first.withValues(alpha: 0.08),
        highlightColor: badgeGradient.first.withValues(alpha: 0.04),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF18181B) : const Color(0xFFF8FAFC),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: isDark ? const Color(0xFF262626) : const Color(0xFFE2E8F0),
              width: 1.2,
            ),
          ),
          child: Row(
            children: [
              // Vibrant Gradient Icon Badge
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: badgeGradient,
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(14),
                  boxShadow: [
                    BoxShadow(
                      color: badgeGradient.first.withValues(alpha: 0.28),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Icon(icon, color: Colors.white, size: 23),
              ),
              const SizedBox(width: 14),

              // Title and Subtitle
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: isDark ? Colors.white : const Color(0xFF0F172A),
                        letterSpacing: -0.2,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w400,
                        color: isDark ? const Color(0xFFA1A1AA) : const Color(0xFF64748B),
                        height: 1.25,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),

              // Arrow action indicator
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF262626) : Colors.white,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: isDark ? const Color(0xFF333333) : const Color(0xFFE2E8F0),
                  ),
                ),
                child: Icon(
                  Icons.arrow_forward_ios_rounded,
                  size: 12,
                  color: isDark ? Colors.white70 : const Color(0xFF64748B),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NavItem {
  final IconData icon;
  final IconData activeIcon;
  final String label;

  const _NavItem({
    required this.icon,
    required this.activeIcon,
    required this.label,
  });
}

/// Bottom navigation where the active tab sits inside an animated pill,
/// instead of a thin indicator line.
class _PillNavigationBar extends StatelessWidget {
  final int currentIndex;
  final Color activeColor;
  final bool canCreate;
  final ValueChanged<int> onTap;
  final VoidCallback onCreateTap;

  const _PillNavigationBar({
    required this.currentIndex,
    required this.activeColor,
    required this.canCreate,
    required this.onTap,
    required this.onCreateTap,
  });

  static const List<_NavItem> _items = [
    _NavItem(icon: Icons.feed_outlined, activeIcon: Icons.feed, label: 'Home'),
    _NavItem(
      icon: Icons.event_outlined,
      activeIcon: Icons.event,
      label: 'Events',
    ),
    _NavItem(
      icon: Icons.explore_outlined,
      activeIcon: Icons.explore,
      label: 'Discover',
    ),
    _NavItem(
      icon: Icons.person_outline,
      activeIcon: Icons.person,
      label: 'Profile',
    ),
  ];

  Widget _buildTabItem({
    required _NavItem item,
    required int screenIndex,
    required Color effectiveActiveColor,
    required Color unselectedColor,
    required bool isDark,
  }) {
    final selected = screenIndex == currentIndex;
    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onTap(screenIndex),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
          padding: const EdgeInsets.symmetric(vertical: 6),
          decoration: BoxDecoration(
            color: selected
                ? effectiveActiveColor.withValues(alpha: isDark ? 0.18 : 0.14)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 180),
                child: Icon(
                  selected ? item.activeIcon : item.icon,
                  key: ValueKey(selected),
                  size: 22,
                  color: selected ? effectiveActiveColor : unselectedColor,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                item.label,
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected ? effectiveActiveColor : unselectedColor,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCreateItem(Color effectiveActiveColor) {
    return Expanded(
      child: Semantics(
        label: 'Create',
        button: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onCreateTap,
          child: Center(
            heightFactor: 1.0,
            child: Container(
              width: 44,
              height: 36,
              decoration: BoxDecoration(
                color: effectiveActiveColor,
                borderRadius: BorderRadius.circular(12),
                boxShadow: [
                  BoxShadow(
                    color: effectiveActiveColor.withValues(alpha: 0.28),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: const Icon(
                Icons.add_rounded,
                size: 24,
                color: Colors.white,
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final effectiveActiveColor = isDark ? const Color(0xFF60A5FA) : activeColor;
    final unselectedColor = isDark ? Colors.white : Colors.grey.shade600;

    final children = <Widget>[
      _buildTabItem(
        item: _items[0],
        screenIndex: 0,
        effectiveActiveColor: effectiveActiveColor,
        unselectedColor: unselectedColor,
        isDark: isDark,
      ),
      _buildTabItem(
        item: _items[1],
        screenIndex: 1,
        effectiveActiveColor: effectiveActiveColor,
        unselectedColor: unselectedColor,
        isDark: isDark,
      ),
      if (canCreate) _buildCreateItem(effectiveActiveColor),
      _buildTabItem(
        item: _items[2],
        screenIndex: 2,
        effectiveActiveColor: effectiveActiveColor,
        unselectedColor: unselectedColor,
        isDark: isDark,
      ),
      _buildTabItem(
        item: _items[3],
        screenIndex: 3,
        effectiveActiveColor: effectiveActiveColor,
        unselectedColor: unselectedColor,
        isDark: isDark,
      ),
    ];

    return Container(
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF000000) : Theme.of(context).cardColor,
        border: Border(
          top: BorderSide(
            color: isDark ? const Color(0xFF262626) : Colors.grey.shade200,
            width: 0.8,
          ),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          child: Row(
            children: children,
          ),
        ),
      ),
    );
  }
}