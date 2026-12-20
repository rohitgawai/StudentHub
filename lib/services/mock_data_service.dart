import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/app_config.dart';
import '../widgets/app_image.dart' show clearCachedImage;
import '../config/supabase_config.dart';
import '../models/user_model.dart';
import '../models/post_model.dart';
import '../models/role_request_model.dart';
import '../models/notification_model.dart';
import '../models/form_models.dart';
import 'local_store_service.dart';
import 'analytics_service.dart';
import 'update_service.dart';

/// Which password interaction the login form must show next.
enum PasswordMode {
  /// User must choose a first password (new or legacy account).
  set,

  /// User must enter the existing password (new device login).
  enter,
}

/// Thrown by [MockDataService.loginUser] when the account is password
/// protected and this login attempt cannot continue without one. The auth
/// screen switches to the matching password UI using [mode].
class PasswordRequiredException implements Exception {
  final PasswordMode mode;
  final String email;
  final String userId;
  final String accountName;

  /// True when the account row already exists on the server but never set a
  /// password (legacy user forced into the set-password flow).
  final bool isExistingAccount;

  const PasswordRequiredException({
    required this.mode,
    required this.email,
    this.userId = '',
    this.accountName = '',
    this.isExistingAccount = false,
  });

  @override
  String toString() =>
      mode == PasswordMode.set ? 'set_password' : 'enter_password';
}

/// Neutral placeholder written into a server row when an image could not be
/// uploaded (still device-only). Other devices see a generic image instead of
/// a broken frame; a background backfill replaces it with the real URL later.
const String _fallbackImageUrl =
    'https://images.unsplash.com/photo-1523240795612-9a054b0db644?auto=format&fit=crop&w=600';

class MockDataService extends ChangeNotifier with WidgetsBindingObserver {
  late AppConfig config;
  late UserModel currentUser;
  late UserRole activeRole;

  List<PostModel> _posts = [];
  List<RoleRequestModel> _roleRequests = [];
  List<NotificationModel> _notifications = [];
  List<FormSubmission> _formSubmissions = [];
  final Map<String, int> _profileLikes = {};
  final Set<String> _likedProfileAuthorIds = {};
  final Map<String, String> _authorAvatarCache = {};
  bool _notificationsCleared = false;
  DateTime? _notificationsClearedAt;
  final Set<String> _dismissedNotificationIds = {};
  final Set<String> _hiddenPostIds = {};
  bool get notificationsCleared => _notificationsCleared;
  DateTime? get notificationsClearedAt => _notificationsClearedAt;
  Set<String> get dismissedNotificationIds => Set.unmodifiable(_dismissedNotificationIds);
  Set<String> get hiddenPostIds => Set.unmodifiable(_hiddenPostIds);
  bool isPostHidden(String postId) => _hiddenPostIds.contains(postId);
  List<PostModel> get hiddenPosts =>
      _posts.where((p) => _hiddenPostIds.contains(p.id)).toList();

  static String? _sanitizeAvatarUrl(String? url) {
    if (url == null || url.trim().isEmpty) return null;
    final trimmed = url.trim();
    if (trimmed.contains('unsplash.com') || trimmed == _fallbackImageUrl) {
      return null;
    }
    return trimmed;
  }

  String? getAuthorAvatar(String? authorId, String? authorName) {
    return _resolveAuthorAvatar(authorId, authorName);
  }

  /// Post ids this device has confirmed exist on the server. The server is
  /// authoritative for them: they are never re-uploaded from a stale local
  /// copy (which resurrects deleted posts), and when the server stops
  /// returning one it is removed from the local feed.
  final Set<String> _serverKnownIds = {};

  /// Posts created while the backend was unreachable. They stay on-device
  /// ONLY: they are never uploaded on a later sync, so an offline draft can
  /// never resurface on the server (and on other devices' feeds).
  /// Persisted with the snapshot so the guarantee survives restarts.
  final Set<String> _deviceOnlyPostIds = {};

  bool _isLoading = true;
  bool get isLoading => _isLoading;

  /// True when a locally-restored session completed onboarding. Lets the app
  /// open straight to the feed for real users while stubs (seed/demo or
  /// phantom accounts) always land on the login screen.
  bool _restoredCompletedSession = false;
  bool get restoredCompletedSession => _restoredCompletedSession;

  /// True once this identity has (or had) a real row on the server. Lets the
  /// sync distinguish "never had a server profile" (seed/phantom stubs, which
  /// are silently ignored) from "had one and it disappeared" (account deleted
  /// by an admin — force logout + wipe the device).
  bool _hadServerProfile = false;
  bool get hadServerProfile => _hadServerProfile;

  Timer? _expiryTimer;
  Timer? _syncTimer;
  bool _syncInFlight = false;

  // --- Rebuild caches -------------------------------------------------------
  //
  // The data lists are mutated in place, so widget-level `context.select`
  // subscriptions need a stable *instance* whose identity changes exactly when
  // the underlying data changes. These caches provide that, and also memoize
  // the personalized feed so builds don't re-copy/re-sort unless inputs change.
  int _dataVersion = 0;
  List<PostModel> _cachePosts = const [];
  List<RoleRequestModel> _cacheRoleRequests = const [];
  List<NotificationModel> _cacheNotifications = const [];
  List<FormSubmission> _cacheSubmissions = const [];
  String? _feedCacheKey;
  List<PostModel>? _feedCacheValue;

  void _invalidateDataCaches() {
    _dataVersion++;
    _feedCacheKey = null;
    _feedCacheValue = null;
    _cachePosts = List.unmodifiable(_posts);
    _cacheRoleRequests = List.unmodifiable(_roleRequests);
    _cacheNotifications = List.unmodifiable(_notifications);
    _cacheSubmissions = List.unmodifiable(_formSubmissions);
  }

  List<PostModel> get posts => _cachePosts;
  List<RoleRequestModel> get roleRequests => _cacheRoleRequests;
  List<NotificationModel> get notifications => _cacheNotifications;
  List<FormSubmission> get formSubmissions => _cacheSubmissions;

  ThemeMode _themeMode = ThemeMode.system;
  ThemeMode get themeMode => _themeMode;

  Future<void> setThemeMode(ThemeMode mode) async {
    if (_themeMode == mode) return;
    _themeMode = mode;
    final modeStr = mode == ThemeMode.light
        ? 'light'
        : mode == ThemeMode.dark
            ? 'dark'
            : 'system';
    await LocalStoreService.instance.setThemeMode(modeStr);
    notifyListeners();
  }

  MockDataService({AppConfig? initialConfig}) {
    config = initialConfig ?? AppConfig.defaultConfig();
    _seedDefaults();
    _invalidateDataCaches();
    _attachLifecycleObserver();
    _initData(initialConfig);
  }
  bool _isDisposed = false;

  /// Registers for app lifecycle events so a pending debounced snapshot is
  /// flushed before the process is suspended or killed. Without this, read /
  /// clear marks made right before closing the app (within the 400ms debounce
  /// window) never reach disk and the notifications come back on the next
  /// launch. Guarded because unit tests may run without a widget binding.
  void _attachLifecycleObserver() {
    try {
      WidgetsBinding.instance.addObserver(this);
    } catch (_) {
      // No binding (pure Dart tests): lifecycle flush simply won't fire.
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      unawaited(flushLocalSave());
    }
  }

  @override
  void dispose() {
    _isDisposed = true;
    try {
      WidgetsBinding.instance.removeObserver(this);
    } catch (_) {}
    _expiryTimer?.cancel();
    _syncTimer?.cancel();
    _interactionProfileSyncTimer?.cancel();
    super.dispose();
  }

  Future<void> _initData(AppConfig? initialConfig) async {
    if (initialConfig == null) {
      AppConfig.loadFromAssets().then((c) {
        if (_isDisposed) return;
        config = c;
        _invalidateDataCaches();
        notifyListeners();
      });
    }

    final restored = await _loadLocalState();
    if (_isDisposed) return;

    _seedKnownProfiles();

    if (restored != null) {
      final cleanUserAvatar = _sanitizeAvatarUrl(restored.currentUser.avatarUrl) ?? '';
      final normalizedRoles = _normalizeRoles(restored.currentUser.roles);
      currentUser = restored.currentUser.copyWith(
        avatarUrl: cleanUserAvatar,
        roles: normalizedRoles,
      );
      final restoredActive = restored.activeRole;
      activeRole =
          (restoredActive != null && normalizedRoles.contains(restoredActive))
              ? restoredActive
              : _defaultActiveRoleFor(normalizedRoles);

      // A restored profile that completed onboarding is a genuine session and
      // may skip the login screen on restart. Stubs (seed/demo users and
      // phantom accounts created by older builds) never are.
      _restoredCompletedSession =
          currentUser.id.isNotEmpty && currentUser.hasCompletedProgressiveForm;
      _hadServerProfile = restored.hadServerProfile;

      _posts = restored.posts.map((p) {
        final clean = _sanitizeAvatarUrl(p.authorAvatarUrl);
        return clean != p.authorAvatarUrl ? p.copyWith(authorAvatarUrl: clean) : p;
      }).toList();
      for (final seed in _samplePostsList()) {
        final idx = _posts.indexWhere((p) => p.id == seed.id);
        if (idx == -1) {
          _posts.add(seed);
        } else {
          _posts[idx] = seed.copyWith(
            timestamp: _posts[idx].timestamp,
            repostedAt: _posts[idx].repostedAt,
            isPinned: _posts[idx].isPinned,
            saveCount: math.max(_posts[idx].saveCount, seed.saveCount),
            likeCount: math.max(_posts[idx].likeCount, seed.likeCount),
            congratulateCount: math.max(_posts[idx].congratulateCount, seed.congratulateCount),
            viewCount: math.max(_posts[idx].viewCount, seed.viewCount),
            likedUserIds: _posts[idx].likedUserIds,
            savedUserIds: _posts[idx].savedUserIds,
            congratulatedUserIds: _posts[idx].congratulatedUserIds,
            viewedUserIds: _posts[idx].viewedUserIds,
            registeredUserIds: _posts[idx].registeredUserIds,
            authorAvatarUrl: seed.authorAvatarUrl,
            imageUrl: seed.imageUrl,
            targetYear: seed.targetYear,
            registrationDeadline: seed.registrationDeadline,
            eventDate: seed.eventDate,
          );
        }
      }
      _posts.sort((a, b) => b.feedTimestamp.compareTo(a.feedTimestamp));
      _reconcileCurrentUserFromPosts();
      _notifications = restored.notifications
          .where((n) => !n.id.startsWith('notif_save_'))
          .toList();
      _notificationsCleared = restored.notificationsCleared;
      _notificationsClearedAt = restored.notificationsClearedAt;
      _dismissedNotificationIds
        ..clear()
        ..addAll(restored.dismissedNotificationIds);
      _hiddenPostIds
        ..clear()
        ..addAll(restored.hiddenPostIds);
      // Ensure 'app_update' category tag was not mistakenly saved as a dismissed notification ID
      _dismissedNotificationIds.remove('app_update');
      _dismissedNotificationIds.remove('announcement_update');
      _dismissedNotificationIds.remove('announcement_update_latest');
      if (_notificationsCleared && _notificationsClearedAt != null) {
        final cutoff = _notificationsClearedAt!.toUtc();
        _notifications.removeWhere((n) {
          if (_dismissedNotificationIds.contains(n.id)) return true;
          if (n.relatedPostId != null &&
              n.relatedPostId != 'app_update' &&
              _dismissedNotificationIds.contains(n.relatedPostId)) {
            return true;
          }
          // App updates must never be cleared by time cutoff
          if (n.relatedPostId == 'app_update' || n.id.contains('update')) return false;
          return !n.timestamp.toUtc().isAfter(cutoff);
        });
      }
      _deduplicateNotifications();
      _roleRequests = restored.roleRequests;
      _formSubmissions = restored.formSubmissions;
      _showAllYearsFeed = restored.showAllYearsFeed;
      _serverKnownIds
        ..clear()
        ..addAll(restored.serverKnownIds);
      _deviceOnlyPostIds
        ..clear()
        ..addAll(restored.deviceOnlyPostIds);
      _profileLikes
        ..clear()
        ..addAll(restored.profileLikes);
      _likedProfileAuthorIds
        ..clear()
        ..addAll(restored.likedProfileAuthorIds);
      checkForExpiredRoles();
      _invalidateDataCaches();
      notifyListeners();
    }

    if (_isDisposed) return;

    _expiryTimer = Timer.periodic(const Duration(minutes: 1), (_) {
      checkForExpiredRoles();
    });

    // Lightweight polling fallback: keeps feeds and notifications fresh across
    // all users & creators even if a realtime WebSocket event is missed.
    _syncTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      unawaited(_periodicSync());
    });

    final savedTheme = await LocalStoreService.instance.getThemeMode();
    if (savedTheme == 'light') {
      _themeMode = ThemeMode.light;
    } else if (savedTheme == 'dark') {
      _themeMode = ThemeMode.dark;
    } else {
      _themeMode = ThemeMode.system;
    }

    _isLoading = false;
    _invalidateDataCaches();
    notifyListeners();
  }

  Future<void> _periodicSync() async {
    if (_syncInFlight) return;
    _syncInFlight = true;
    try {
      final result = await _syncFromBackend(bufferNewPosts: true);
      if (result.changed) {
        _deduplicateNotifications();
        _invalidateDataCaches();
        notifyListeners();
      }
    } finally {
      _syncInFlight = false;
    }
  }

  /// Merges the Supabase mirror into the device state (background; safe to
  /// call repeatedly). Only notifies listeners when something actually
  /// changed, so the periodic poll is silent when the feed is unchanged.
  ///
  /// Concurrent calls coalesce into a single run: many flows trigger a sync
  /// back-to-back (post publish, push arrival, login), and overlapping merges
  /// could double-apply rows or interleave updates.
  final Map<String, String> _publishingPostTitles = <String, String>{};
  final List<PostModel> _pendingRemotePosts = <PostModel>[];

  bool get isPublishingPost => _publishingPostTitles.isNotEmpty;
  String? get publishingPostTitle =>
      _publishingPostTitles.isEmpty ? null : _publishingPostTitles.values.last;
  int get pendingNewPostsCount =>
      _pendingRemotePosts.where((p) => !p.isEvent).length;
  int get pendingNewEventsCount =>
      _pendingRemotePosts.where((p) => p.isEvent).length;

  /// Moves any buffered incoming posts into the live feed and notifies
  /// listeners (called when the user taps the "New posts" pill or refreshes).
  void flushPendingPosts() {
    if (_pendingRemotePosts.isEmpty) return;
    for (final p in _pendingRemotePosts.reversed) {
      final existingIdx = _posts.indexWhere((existing) => existing.id == p.id);
      if (existingIdx != -1) {
        _posts[existingIdx] = p;
      } else {
        _posts.insert(0, p);
      }
    }
    _posts.sort((a, b) => b.feedTimestamp.compareTo(a.feedTimestamp));
    _pendingRemotePosts.clear();
    _invalidateDataCaches();
    notifyListeners();
    _scheduleLocalSave();
    unawaited(flushLocalSave());
  }

  Future<void> syncNow({bool bufferNewPosts = false}) async {
    if (_syncInFlight) return;
    _syncInFlight = true;
    try {
      await _syncFromBackend(bufferNewPosts: bufferNewPosts);
      if (!bufferNewPosts) {
        _pendingRemotePosts.clear();
      }
      _deduplicateNotifications();
      _invalidateDataCaches();
      notifyListeners();
    } finally {
      _syncInFlight = false;
    }
  }

  Future<void> _seedDefaults() async {
    currentUser = UserModel(
      id: 'usr_101',
      name: 'Aarav Sharma',
      email: 'aarav.sharma@studenthub.edu',
      studentOrEmployeeId: 'MIT23-A-01-UG-CSE-101',
      department: 'Computer Science & Engineering',
      year: 'Third Year',
      mobileNumber: '+91 98765 43210',
      avatarUrl: '',
      roles: const [UserRole.eventHost],
      savedPostIds: const [],
      registeredEventIds: const [],
      congratulatedPostIds: const [],
      likedPostIds: const [],
      isVerified: true,
    );

    activeRole = UserRole.eventHost;

    _seedKnownProfiles();
    _generateMockPosts();
    _generateMockRoleRequests();
    _generateMockNotifications();
    _generateMockSubmissions();

    _profileLikes.addAll({
      'fac_director_mit': 148,
      'fac_hod_smita': 96,
      'usr_vedant_tawade': 135,
      'usr_abhishek_chavan': 118,
      'fac_tpo_sanjay': 104,
      'host_rohan_deshpande': 77,
      'usr_ananya_joshi': 210,
      'usr_pooja_gaikwad': 195,
      'usr_aditya_shinde': 142,
      'fac_rajesh_deshmukh': 68,
      'usr_101': 35,
    });
  }

  void _seedKnownProfiles() {
    _authorAvatarCache.addAll({
      'usr_vedant_tawade': 'assets/images/avatars/vedant_tawade.png',
      'fac_director_mit': 'assets/images/avatars/dr_nilesh_patil.png',
      'fac_hod_smita': 'assets/images/avatars/dr_smita_kasar.png',
      'fac_coordinator': 'assets/images/avatars/dr_bharati_chaudhari.png',
      'usr_abhishek_chavan': 'assets/images/avatars/abhishek_chavan.png',
      'fac_tpo_sanjay': 'assets/images/avatars/prof_sanjay_kulkarni.png',
      'host_rohan_deshpande': 'assets/images/avatars/rohan_deshpande.png',
      'usr_ananya_joshi': 'assets/images/avatars/ananya_joshi.png',
      'usr_pooja_gaikwad': 'assets/images/avatars/pooja_gaikwad.png',
      'usr_aditya_shinde': 'assets/images/avatars/aditya_shinde.png',
      'fac_rajesh_deshmukh': 'assets/images/avatars/prof_rajesh_deshmukh.png',
    });

    _knownProfiles.addAll({
      'usr_vedant_tawade': UserModel(
        id: 'usr_vedant_tawade',
        name: 'Vedant Tawade',
        email: 'vedant.tawade@csn.mit.asia',
        studentOrEmployeeId: 'MIT23-A-04-UG-CSE-089',
        department: 'Computer Science & Engineering',
        year: 'Final Year',
        mobileNumber: '+91 75885 83192',
        avatarUrl: 'assets/images/avatars/vedant_tawade.png',
        roles: const [UserRole.eventHost],
        savedPostIds: const [],
        registeredEventIds: const [],
        isVerified: true,
      ),
      'fac_director_mit': UserModel(
        id: 'fac_director_mit',
        name: 'Dr. Nilesh Patil',
        email: 'director.mitt@mit.asia',
        studentOrEmployeeId: 'MIT-DIR-2018-001',
        department: 'Administration',
        year: 'Faculty',
        mobileNumber: '+91 240 2375355',
        avatarUrl: 'assets/images/avatars/dr_nilesh_patil.png',
        roles: const [UserRole.admin, UserRole.faculty],
        savedPostIds: const [],
        registeredEventIds: const [],
        isVerified: true,
      ),
      'fac_hod_smita': UserModel(
        id: 'fac_hod_smita',
        name: 'Dr. Smita Kasar',
        email: 'hod.cse@mit.asia',
        studentOrEmployeeId: 'MIT-EMP-CSE-102',
        department: 'Computer Science & Engineering',
        year: 'Faculty',
        mobileNumber: '+91 94222 18765',
        avatarUrl: 'assets/images/avatars/dr_smita_kasar.png',
        roles: const [UserRole.faculty],
        savedPostIds: const [],
        registeredEventIds: const [],
        isVerified: true,
      ),
      'usr_abhishek_chavan': UserModel(
        id: 'usr_abhishek_chavan',
        name: 'Abhishek Chavan',
        email: 'abhishek.chavan@mgmu.ac.in',
        studentOrEmployeeId: 'JNEC-2023-CS-045',
        department: 'Computer Science & Engineering',
        year: 'Final Year',
        mobileNumber: '+91 88880 99011',
        avatarUrl: 'assets/images/avatars/abhishek_chavan.png',
        roles: const [UserRole.eventHost],
        savedPostIds: const [],
        registeredEventIds: const [],
        isVerified: true,
      ),
      'fac_tpo_sanjay': UserModel(
        id: 'fac_tpo_sanjay',
        name: 'Prof. Sanjay Kulkarni',
        email: 'tpo@mit.asia',
        studentOrEmployeeId: 'MIT-EMP-TPO-015',
        department: 'Computer Science & Engineering',
        year: 'Faculty',
        mobileNumber: '+91 94231 67890',
        avatarUrl: 'assets/images/avatars/prof_sanjay_kulkarni.png',
        roles: const [UserRole.faculty],
        savedPostIds: const [],
        registeredEventIds: const [],
        isVerified: true,
      ),
      'host_rohan_deshpande': UserModel(
        id: 'host_rohan_deshpande',
        name: 'Rohan Deshpande',
        email: 'rohan.deshpande@studenthub.edu',
        studentOrEmployeeId: 'MIT24-B-02-UG-ETC-033',
        department: 'Electronics & Communication',
        year: 'Third Year',
        mobileNumber: '+91 97654 32109',
        avatarUrl: 'assets/images/avatars/rohan_deshpande.png',
        roles: const [UserRole.eventHost],
        savedPostIds: const [],
        registeredEventIds: const [],
        isVerified: true,
      ),
      'usr_ananya_joshi': UserModel(
        id: 'usr_ananya_joshi',
        name: 'Ananya Joshi',
        email: 'ananya.joshi@studenthub.edu',
        studentOrEmployeeId: 'MIT24-A-01-UG-IT-021',
        department: 'Information Technology',
        year: 'Third Year',
        mobileNumber: '+91 98901 23456',
        avatarUrl: 'assets/images/avatars/ananya_joshi.png',
        roles: const [UserRole.student],
        savedPostIds: const [],
        registeredEventIds: const [],
        isVerified: true,
      ),
      'usr_pooja_gaikwad': UserModel(
        id: 'usr_pooja_gaikwad',
        name: 'Pooja Gaikwad',
        email: 'pooja.gaikwad@studenthub.edu',
        studentOrEmployeeId: 'MIT24-A-03-UG-CSE-067',
        department: 'Computer Science & Engineering',
        year: 'Third Year',
        mobileNumber: '+91 95456 78901',
        avatarUrl: 'assets/images/avatars/pooja_gaikwad.png',
        roles: const [UserRole.student],
        savedPostIds: const [],
        registeredEventIds: const [],
        isVerified: true,
      ),
      'usr_aditya_shinde': UserModel(
        id: 'usr_aditya_shinde',
        name: 'Aditya Shinde',
        email: 'aditya.shinde@studenthub.edu',
        studentOrEmployeeId: 'MIT23-A-02-UG-CSE-112',
        department: 'Computer Science & Engineering',
        year: 'Final Year',
        mobileNumber: '+91 91580 12345',
        avatarUrl: 'assets/images/avatars/aditya_shinde.png',
        roles: const [UserRole.eventHost],
        savedPostIds: const [],
        registeredEventIds: const [],
        isVerified: true,
      ),
      'fac_rajesh_deshmukh': UserModel(
        id: 'fac_rajesh_deshmukh',
        name: 'Prof. Rajesh Deshmukh',
        email: 'innovation@mssu.ac.in',
        studentOrEmployeeId: 'MSIS-GOV-2026-09',
        department: 'Mechanical Engineering',
        year: 'Faculty',
        mobileNumber: '+91 98230 11223',
        avatarUrl: 'assets/images/avatars/prof_rajesh_deshmukh.png',
        roles: const [UserRole.faculty],
        savedPostIds: const [],
        registeredEventIds: const [],
        isVerified: true,
      ),
    });
  }

  // --- On-device persistence ---

  LocalStoreService get _localStore => LocalStoreService.instance;

  final bool _localPersistEnabled = true;

  Timer? _saveDebounce;
  bool _saving = false;
  bool _saveDirty = false;

  /// Schedules the on-device snapshot. Debounced so rapid mutations (role
  /// switches, save toggles, typing) collapse into a single disk write, and
  /// serialized so overlapping saves can't pile up on the event loop.
  void _scheduleLocalSave() {
    if (!_localPersistEnabled) return;
    _saveDirty = true;
    _saveDebounce?.cancel();
    _saveDebounce = Timer(const Duration(milliseconds: 400), _flushLocalSave);
  }

  Future<void>? _activeSaveFuture;

  /// Cancels any pending debounce and persists immediately. Exposed so tests
  /// (and lifecycle teardown) can deterministically flush state without
  /// leaving a dangling timer behind.
  Future<void> flushLocalSave() async {
    _saveDebounce?.cancel();
    _saveDebounce = null;
    if (_activeSaveFuture != null) {
      await _activeSaveFuture;
      if (!_saveDirty) return;
    }
    await _flushLocalSave();
  }

  Future<void> _flushLocalSave() async {
    if (_saving) return;
    _saveDebounce = null;
    _saving = true;
    try {
      while (true) {
        _saveDirty = false;
        final future = _saveLocalState();
        _activeSaveFuture = future;
        await future;
        if (!_saveDirty) break;
      }
    } finally {
      _activeSaveFuture = null;
      _saving = false;
    }
  }

  /// Persists everything that must survive a restart (profile incl. avatar,
  /// assigned + active role, and all posts/notifications/requests) as a JSON
  /// snapshot plus local blob files for any uploaded PDF/image. Blobs already
  /// stored as `local://` refs are left untouched, so repeated saves are cheap.
  Future<void> _saveLocalState() async {
    if (!_localPersistEnabled) return;
    try {
      final imageUrl = await _localStore.persistDataUri(
        currentUser.avatarUrl,
        currentUser.id,
        'avatar',
        _extFromDataUri(currentUser.avatarUrl),
      );
      if (imageUrl != currentUser.avatarUrl) {
        currentUser = currentUser.copyWith(avatarUrl: imageUrl);
      }

      final postsJson = <Map<String, dynamic>>[];
      for (final post in _posts) {
        postsJson.add(await _localRowFromPost(post));
      }

      final payload = {
        'version': 1,
        'savedAt': DateTime.now().toIso8601String(),
        'activeRole': activeRole.name,
        'currentUser': {
          'id': currentUser.id,
          'name': currentUser.name,
          'email': currentUser.email,
          'studentOrEmployeeId': currentUser.studentOrEmployeeId,
          'department': currentUser.department,
          'year': currentUser.year,
          'mobileNumber': currentUser.mobileNumber,
          'avatarUrl': imageUrl,
          'roles': currentUser.roles.map((r) => r.name).toList(),
          'savedPostIds': currentUser.savedPostIds,
          'registeredEventIds': currentUser.registeredEventIds,
          'cancelledEventIds': currentUser.cancelledEventIds,
          'congratulatedPostIds': currentUser.congratulatedPostIds,
          'likedPostIds': currentUser.likedPostIds,
          'isVerified': currentUser.isVerified,
          'hasChangedUniqueId': currentUser.hasChangedUniqueId,
          'hasCompletedProgressiveForm': currentUser.hasCompletedProgressiveForm,
          'interests': currentUser.interests,
          'activeDeviceId': currentUser.activeDeviceId,
          'roleExpirations': currentUser.roleExpirations.map(
            (role, expiry) => MapEntry(role.name, expiry.toIso8601String()),
          ),
        },
        'posts': postsJson,
        'notifications': _notifications.map(_notificationToJson).toList(),
        'roleRequests': _roleRequests.map(_roleRequestToJson).toList(),
        'formSubmissions': _formSubmissions.map(_submissionToJson).toList(),
        'serverKnownIds': _serverKnownIds.toList(),
        'deviceOnlyPostIds': _deviceOnlyPostIds.toList(),
        'showAllYearsFeed': _showAllYearsFeed,
        'profileLikes': _profileLikes,
        'likedProfileAuthorIds': _likedProfileAuthorIds.toList(),
        'hadServerProfile': _hadServerProfile,
        'notificationsCleared': _notificationsCleared,
        'notificationsClearedAt':
            _notificationsClearedAt?.toUtc().toIso8601String(),
        'dismissedNotificationIds': _dismissedNotificationIds.toList(),
        'hiddenPostIds': _hiddenPostIds.toList(),
      };

      await _localStore.saveSnapshot(jsonEncode(payload));
    } catch (_) {
      // Best-effort: ignore persistence failures.
    }
  }

  Future<_LocalState?> _loadLocalState() async {
    final raw = await _localStore.loadSnapshot();
    if (raw == null || raw.isEmpty) return null;
    try {
      final payload = await compute(_parseJsonHelper, raw);
      if (payload == null) return null;
      final user = _userFromJson(
        payload['currentUser'] as Map<String, dynamic>,
      );
      final active = payload['activeRole'] == null
          ? null
          : _roleFromName(payload['activeRole'].toString());

      final posts = ((payload['posts'] as List?) ?? const [])
          .whereType<Map>()
          .map((r) => _postFromRow(r.cast<String, dynamic>()))
          .whereType<PostModel>()
          .toList();
      final notifications = ((payload['notifications'] as List?) ?? const [])
          .whereType<Map>()
          .map((m) => _notificationFromJson(m.cast<String, dynamic>()))
          .toList();
      final roleRequests = ((payload['roleRequests'] as List?) ?? const [])
          .whereType<Map>()
          .map((m) => _roleRequestFromJson(m.cast<String, dynamic>()))
          .toList();
      final formSubmissions =
          ((payload['formSubmissions'] as List?) ?? const [])
              .whereType<Map>()
              .map(
                (m) => FormSubmission.fromJson(m.cast<String, dynamic>()),
              )
              .toList();
      final serverKnownIds = ((payload['serverKnownIds'] as List?) ?? const [])
          .whereType<String>()
          .toSet();
      final deviceOnlyPostIds =
          ((payload['deviceOnlyPostIds'] as List?) ?? const [])
              .whereType<String>()
              .toSet();
      final showAllYearsFeed = payload['showAllYearsFeed'] as bool? ?? false;
      final rawLikes = (payload['profileLikes'] as Map?) ?? const {};
      final profileLikes = <String, int>{};
      rawLikes.forEach((k, v) {
        if (v is int) profileLikes[k.toString()] = v;
      });
      final likedProfileAuthorIds =
          ((payload['likedProfileAuthorIds'] as List?) ?? const [])
              .whereType<String>()
              .toSet();
      final hadServerProfile =
          payload['hadServerProfile'] as bool? ?? false;
      final notificationsCleared =
          payload['notificationsCleared'] as bool? ?? false;
      final parsedClearedAt = DateTime.tryParse(
        payload['notificationsClearedAt']?.toString() ?? '',
      )?.toUtc();
      final notificationsClearedAt = (parsedClearedAt != null &&
              parsedClearedAt.isAfter(DateTime.now().toUtc()))
          ? DateTime.now().toUtc()
          : parsedClearedAt;
      final dismissedNotificationIds =
          ((payload['dismissedNotificationIds'] as List?) ?? const [])
              .whereType<String>()
              .toSet();
      final hiddenPostIds =
          ((payload['hiddenPostIds'] as List?) ?? const [])
              .whereType<String>()
              .toSet();

      return _LocalState(
        currentUser: user,
        activeRole: active,
        posts: posts,
        notifications: notifications,
        roleRequests: roleRequests,
        formSubmissions: formSubmissions,
        serverKnownIds: serverKnownIds,
        deviceOnlyPostIds: deviceOnlyPostIds,
        showAllYearsFeed: showAllYearsFeed,
        profileLikes: profileLikes,
        likedProfileAuthorIds: likedProfileAuthorIds,
        hadServerProfile: hadServerProfile,
        notificationsCleared: notificationsCleared,
        notificationsClearedAt: notificationsClearedAt,
        dismissedNotificationIds: dismissedNotificationIds,
        hiddenPostIds: hiddenPostIds,
      );
    } catch (_) {
      return null;
    }
  }

  UserRole _roleFromName(String name) {
    final clean = name.trim().toLowerCase();
    if (clean == 'host' || clean == 'eventhost' || clean == 'event_host') {
      return UserRole.eventHost;
    }
    if (clean == 'faculty') return UserRole.faculty;
    if (clean == 'admin') return UserRole.admin;
    return UserRole.values.firstWhere(
      (r) => r.name.toLowerCase() == clean,
      orElse: () => UserRole.student,
    );
  }

  String _extFromDataUri(String? url) {
    if (url == null || !url.startsWith('data:')) return 'jpg';
    final mimeMatch = RegExp(r'data:([^;,]+)').firstMatch(url);
    final mime = mimeMatch?.group(1)?.toLowerCase() ?? '';
    if (mime.contains('/pdf')) return 'pdf';
    final ext = mime.split('/').last;
    return ext.replaceAll(RegExp(r'[^a-z0-9.]'), '');
  }

  Future<Map<String, dynamic>> _localRowFromPost(PostModel p) async {
    final row = _rowFromPost(p);
    final localImage = await _localStore.persistDataUri(
      p.imageUrl,
      p.id,
      'cover',
      _extFromDataUri(p.imageUrl),
    );
    final localOriginalImage = await _localStore.persistDataUri(
      p.originalImageUrl,
      p.id,
      'orig',
      _extFromDataUri(p.originalImageUrl),
    );
    var changed = false;
    if (localImage != p.imageUrl) {
      changed = true;
      row['image_url'] = localImage;
    }
    if (localOriginalImage != p.originalImageUrl) {
      changed = true;
      row['original_image_url'] = localOriginalImage;
    }
    final attachments = <Map<String, dynamic>>[];
    final localAttachments = <PostAttachment>[];
    var i = 0;
    for (final att in p.attachments) {
      final url = await _localStore.persistDataUri(
        att.url,
        p.id,
        'att$i',
        att.fileType == 'pdf' ? 'pdf' : _extFromDataUri(att.url),
      );
      if (url != att.url) changed = true;
      localAttachments.add(
        PostAttachment(
          title: att.title,
          fileType: att.fileType,
          url: url,
          fileSize: att.fileSize,
        ),
      );
      attachments.add({
        'title': att.title,
        'fileType': att.fileType,
        'url': url,
        'fileSize': att.fileSize,
      });
      i++;
    }
    row['attachments'] = attachments;
    // Persist gallery images to local refs too, so offline snapshots keep
    // the full multi-image set instead of the raw base64 blobs.
    final localGallery = <String>[];
    var j = 0;
    for (final url in p.imageUrls) {
      final localUrl = await _localStore.persistDataUri(
        url,
        p.id,
        'g$j',
        _extFromDataUri(url),
      );
      if (localUrl != url) changed = true;
      localGallery.add(localUrl);
      j++;
    }
    if (localGallery.isNotEmpty) {
      row['image_urls'] = localGallery;
    }
    // Swap the in-memory post to `local://` refs so later saves skip the
    // expensive base64 decode + disk write entirely.
    if (changed) {
      final idx = _posts.indexWhere((x) => x.id == p.id);
      if (idx != -1) {
        _posts[idx] = _posts[idx].copyWith(
          imageUrl: localImage,
          originalImageUrl: localOriginalImage,
          imageUrls: localGallery,
          attachments: localAttachments,
        );
      }
    }
    return row;
  }

  UserModel _userFromJson(Map<String, dynamic> m) {
    final expirationsJson = (m['roleExpirations'] as Map?) ?? const {};
    final expirations = <UserRole, DateTime>{};
    expirationsJson.forEach((role, expiry) {
      final parsed = DateTime.tryParse(expiry?.toString() ?? '');
      if (parsed != null) expirations[_roleFromName(role.toString())] = parsed;
    });

    return UserModel(
      id: m['id']?.toString() ?? 'usr_local',
      name: m['name']?.toString() ?? '',
      email: m['email']?.toString() ?? '',
      studentOrEmployeeId: m['studentOrEmployeeId']?.toString() ?? '',
      department: m['department']?.toString() ?? '',
      year: m['year']?.toString() ?? '',
      mobileNumber: m['mobileNumber']?.toString() ?? '',
      avatarUrl: m['avatarUrl']?.toString() ?? '',
      roles: ((m['roles'] as List?) ?? const [])
          .whereType<String>()
          .map(_roleFromName)
          .toList(),
      savedPostIds: ((m['savedPostIds'] as List?) ?? const [])
          .whereType<String>()
          .toList(),
      registeredEventIds: ((m['registeredEventIds'] as List?) ?? const [])
          .whereType<String>()
          .toList(),
      cancelledEventIds: ((m['cancelledEventIds'] as List?) ?? const [])
          .whereType<String>()
          .toList(),
      congratulatedPostIds: ((m['congratulatedPostIds'] as List?) ?? const [])
          .whereType<String>()
          .toList(),
      likedPostIds: ((m['likedPostIds'] as List?) ?? const [])
          .whereType<String>()
          .toList(),
      isVerified: m['isVerified'] as bool? ?? true,
      roleExpirations: expirations,
      hasChangedUniqueId: m['hasChangedUniqueId'] as bool? ?? false,
      hasCompletedProgressiveForm:
          m['hasCompletedProgressiveForm'] as bool? ?? true,
      interests: ((m['interests'] as List?) ?? const [])
          .whereType<String>()
          .toList(),
      activeDeviceId: m['activeDeviceId']?.toString(),
    );
  }

  Map<String, dynamic> _notificationToJson(NotificationModel n) => {
    'id': n.id,
    'title': n.title,
    'body': n.body,
    'category': n.category.name,
    'timestamp': n.timestamp.toIso8601String(),
    'isRead': n.isRead,
    'relatedPostId': n.relatedPostId,
  };

  NotificationModel _notificationFromJson(Map<String, dynamic> m) =>
      NotificationModel(
        id: m['id']?.toString() ?? 'notif_local',
        title: m['title']?.toString() ?? '',
        body: m['body']?.toString() ?? '',
        category: NotificationCategory.values.firstWhere(
          (c) => c.name == m['category'],
          orElse: () => NotificationCategory.general,
        ),
        timestamp:
            DateTime.tryParse(m['timestamp']?.toString() ?? '') ??
            DateTime.now(),
        isRead: m['isRead'] as bool? ?? false,
        relatedPostId: m['relatedPostId'] as String?,
      );

  Map<String, dynamic> _roleRequestToJson(RoleRequestModel r) => {
    'id': r.id,
    'userId': r.userId,
    'userName': r.userName,
    'userEmail': r.userEmail,
    'department': r.department,
    'studentId': r.studentId,
    'requestedRole': r.requestedRole.name,
    'reason': r.reason,
    'phoneNumber': r.phoneNumber,
    'status': r.status.name,
    'submittedAt': r.submittedAt.toIso8601String(),
    'adminNotes': r.adminNotes,
    'isLimitedAccess': r.isLimitedAccess,
    'durationDays': r.durationDays,
  };

  RoleRequestModel _roleRequestFromJson(Map<String, dynamic> m) =>
      RoleRequestModel(
        id: m['id']?.toString() ?? '',
        userId: m['userId']?.toString() ?? '',
        userName: m['userName']?.toString() ?? '',
        userEmail: m['userEmail']?.toString() ?? '',
        department: m['department']?.toString() ?? '',
        studentId: m['studentId']?.toString() ?? '',
        requestedRole: _roleFromName(m['requestedRole']?.toString() ?? ''),
        reason: m['reason']?.toString() ?? '',
        phoneNumber: m['phoneNumber']?.toString() ?? '',
        status: RoleRequestStatus.values.firstWhere(
          (s) => s.name == m['status'],
          orElse: () => RoleRequestStatus.pending,
        ),
        submittedAt:
            DateTime.tryParse(m['submittedAt']?.toString() ?? '') ??
            DateTime.now(),
        adminNotes: m['adminNotes'] as String?,
        isLimitedAccess: m['isLimitedAccess'] as bool? ?? false,
        durationDays: m['durationDays'] as int?,
      );

  Map<String, dynamic> _submissionToJson(FormSubmission s) => s.toJson();

  void updateConfig(AppConfig newConfig) {
    config = newConfig;
    _invalidateDataCaches();
    notifyListeners();
  }

  /// Used by the sign-up flow: swaps in a brand-new student account and resets
  /// the active perspective, persisted on-device for future sessions.
  void initializeNewUser({
    required String id,
    required String name,
    required String email,
    required String studentOrEmployeeId,
    required String department,
    required String year,
    required String mobileNumber,
    String avatarUrl = '',
    List<String> savedPostIds = const [],
    List<String> registeredEventIds = const [],
    List<String> congratulatedPostIds = const [],
    List<String> likedPostIds = const [],
  }) {
    currentUser = UserModel(
      id: id,
      name: name,
      email: email,
      studentOrEmployeeId: studentOrEmployeeId,
      department: department,
      year: year,
      mobileNumber: mobileNumber,
      avatarUrl: avatarUrl,
      roles: const [UserRole.student],
      savedPostIds: savedPostIds,
      registeredEventIds: registeredEventIds,
      congratulatedPostIds: congratulatedPostIds,
      likedPostIds: likedPostIds,
      isVerified: true,
    );
    activeRole = UserRole.student;
    _invalidateDataCaches();
    notifyListeners();
    _scheduleLocalSave();
    unawaited(flushLocalSave());
  }

  bool _isLoggedOut = false;
  bool get isLoggedOut => _isLoggedOut;
  String? logoutReason;

  /// Device id this install was already security-logged-out for.
  String? _kickedForDeviceId;
  String? _syncedDeviceId;

  /// Required before an account can be used: either a password must be chosen
  /// (new/legacy account) or the correct one entered (password-protected
  /// account on a different device). The auth screen uses [mode] to pick the
  /// "Set Password" vs "Enter Password" UI.
  ///
  /// When [continueAs] is true (the "Continue as..." card) the account MUST
  /// already exist on the server: the lookup is never allowed to fabricate a
  /// fresh identity, so a failed/empty lookup surfaces a clear error instead
  /// of trapping the user in the onboarding form.
  Future<void> loginUser({
    required String name,
    required String email,
    required String mobileNumber,
    bool continueAs = false,
  }) async {
    _isLoggedOut = false;
    logoutReason = null;
    _kickedForDeviceId = null;
    _syncedDeviceId = null;
    final deviceId = await LocalStoreService.instance.getDeviceId();
    final client = _client;

    // Continue-as is a quick re-entry on THIS device for the account that was
    // just signed out of it. Restore it instantly from the local snapshot —
    // the server lookup happens in the background (syncNow), so a slow or
    // flaky network can never block the redirect or make the app look stuck.
    final snap = lastKnownUser;
    if (continueAs &&
        snap != null &&
        snap.email == email.trim().toLowerCase()) {
      currentUser = snap.copyWith(activeDeviceId: deviceId);
      activeRole = currentUser.roles.first;
      _syncedDeviceId = deviceId;
      _hadServerProfile = true;
      _invalidateDataCaches();
      notifyListeners();
      _scheduleLocalSave();
      _subscribeRealtimeOwnProfile();
      _subscribePresence();
      unawaited(syncNow());
      return;
    }

    if (client != null) {
      try {
        final r = await _bestProfileByEmail(email, client);

        if (r != null) {
          final hasPassword = r['has_password'] as bool? ?? false;
          final serverActiveDeviceId = r['active_device_id']?.toString() ?? '';

          if (hasPassword) {
            if (serverActiveDeviceId.isNotEmpty &&
                serverActiveDeviceId == deviceId) {
              // Same device that is already active on the server: log in as before, no prompt.
              await _adoptServerProfile(
                client,
                r,
                name: name,
                email: email,
                mobileNumber: mobileNumber,
                deviceId: deviceId,
              );
              return;
            }

            // Different device, new device, or session reset (e.g. after admin temporary password):
            // user must enter the password to verify identity!
            throw PasswordRequiredException(
              mode: PasswordMode.enter,
              email: email.trim().toLowerCase(),
              userId: r['user_id']?.toString() ?? '',
              accountName: r['name']?.toString() ?? name.trim(),
            );
          }
          // Legacy account that never set a password: force it now so every
          // account ends up protected.
          throw PasswordRequiredException(
            mode: PasswordMode.set,
            email: email.trim().toLowerCase(),
            userId: r['user_id']?.toString() ?? '',
            accountName: r['name']?.toString() ?? name.trim(),
            isExistingAccount: true,
          );
        }

        if (continueAs) {
          // Never invent an account when "continuing as": the server row must
          // exist for this device to pick it back up.
          throw Exception(
            'Your account was not found on the server. Log in with your details instead.',
          );
        }
        // Email not registered yet: a password must be chosen to create it.
        throw PasswordRequiredException(
          mode: PasswordMode.set,
          email: email.trim().toLowerCase(),
          accountName: name.trim(),
          isExistingAccount: false,
        );
      } on PasswordRequiredException {
        rethrow;
      } catch (e) {
        // Lookup failed (offline/timeout): never fabricate a fresh identity —
        // a phantom local account is what traps users in the onboarding form.
        debugPrint('StudentHub: login profile query failed: $e');
        throw Exception(
          continueAs
              ? "Couldn't verify your account on the server. Check your internet connection and try again."
              : 'Could not connect to the server. Check your internet and try again.',
        );
      }
    }

    // Truly offline (no backend configured at all): keep the legacy local
    // account creation so the app stays usable without connectivity. The
    // password is enforced once the server becomes reachable.
    currentUser = UserModel(
      id: 'usr_${DateTime.now().millisecondsSinceEpoch}',
      name: name.trim(),
      email: email.trim().toLowerCase(),
      studentOrEmployeeId: '',
      department: config.departments.first,
      year: config.academicYears.first,
      mobileNumber: mobileNumber.trim(),
      avatarUrl: '',
      roles: const [UserRole.student],
      savedPostIds: const [],
      registeredEventIds: const [],
      hasCompletedProgressiveForm: false,
      activeDeviceId: deviceId,
    );
    activeRole = UserRole.student;

    _syncedDeviceId = deviceId;
    _invalidateDataCaches();
    notifyListeners();
    await _persistProfile();
    _scheduleLocalSave();
    await syncNow();
  }

  /// Completes login after the user picked a first password (new account or
  /// legacy account that never had one). The server rejects the call if a
  /// password was already set elsewhere, in which case the caller switches to
  /// "Enter Password" mode.
  Future<void> setPasswordForLogin({
    required String name,
    required String email,
    required String mobileNumber,
    required String password,
  }) async {
    final client = _client;
    if (client == null) {
      throw Exception('You are offline. Connect to the internet to set a password.');
    }
    final deviceId = await LocalStoreService.instance.getDeviceId();
    final serverRow = await _bestProfileByEmail(email, client);

    if (serverRow != null) {
      if (serverRow['has_password'] as bool? ?? false) {
        // Another device already protected the account: fall back to verifying.
        throw PasswordRequiredException(
          mode: PasswordMode.enter,
          email: email.trim().toLowerCase(),
          userId: serverRow['user_id']?.toString() ?? '',
          accountName: serverRow['name']?.toString() ?? name.trim(),
        );
      }
      await _callCredentialsFunction(
        action: 'set_password',
        email: email,
        password: password,
        deviceId: deviceId,
      );
      await _adoptServerProfile(
        client,
        serverRow,
        name: name,
        email: email,
        mobileNumber: mobileNumber,
        deviceId: deviceId,
      );
      return;
    }

    // Brand-new account: create the profile row first so the function can find
    // it by email, then store the password.
    currentUser = UserModel(
      id: 'usr_${DateTime.now().millisecondsSinceEpoch}',
      name: name.trim(),
      email: email.trim().toLowerCase(),
      studentOrEmployeeId: '',
      department: config.departments.first,
      year: config.academicYears.first,
      mobileNumber: mobileNumber.trim(),
      avatarUrl: '',
      roles: const [UserRole.student],
      savedPostIds: const [],
      registeredEventIds: const [],
      hasCompletedProgressiveForm: false,
      activeDeviceId: deviceId,
    );
    activeRole = UserRole.student;
    _syncedDeviceId = deviceId;
    _invalidateDataCaches();
    notifyListeners();
    await _persistProfile();
    _hadServerProfile = true;
    _subscribePresence();
    await _callCredentialsFunction(
      action: 'set_password',
      email: email,
      password: password,
      deviceId: deviceId,
    );
    _scheduleLocalSave();
    unawaited(syncNow());
  }

  /// Checks email, mobile number, and MIT ID uniqueness via SQL RPC.
  Future<({bool emailAvailable, bool mobileAvailable, bool mitIdAvailable})>
      checkRegistrationAvailability({
    String email = '',
    String mobile = '',
    String mitId = '',
    String excludeUserId = '',
  }) async {
    final client = _client;
    if (client == null) {
      return (emailAvailable: true, mobileAvailable: true, mitIdAvailable: true);
    }
    final res = await client.rpc('check_registration_availability', params: {
      'p_email': email.trim().toLowerCase(),
      'p_mobile': mobile.trim(),
      'p_mit_id': mitId.trim().toUpperCase(),
      'p_exclude_user_id': excludeUserId,
    }).timeout(const Duration(seconds: 12));
    if (res is Map) {
      return (
        emailAvailable: res['email_available'] as bool? ?? true,
        mobileAvailable: res['mobile_available'] as bool? ?? true,
        mitIdAvailable: res['mit_id_available'] as bool? ?? true,
      );
    }
    return (emailAvailable: true, mobileAvailable: true, mitIdAvailable: true);
  }

  /// Creates a brand-new account with all mandatory fields (name, email,
  /// mobile, 8+ char password, department, year, MIT ID) plus optional avatar
  /// and interests.
  Future<void> createAccountWithDetails({
    required String name,
    required String email,
    required String mobileNumber,
    required String password,
    required String department,
    required String year,
    required String studentOrEmployeeId,
    String avatarUrl = '',
    List<String> interests = const [],
  }) async {
    final client = _client;
    if (client == null) {
      throw Exception('You are offline. Connect to the internet to create an account.');
    }
    final cleanEmail = email.trim().toLowerCase();
    final cleanMobile = mobileNumber.trim();
    final cleanMitId = studentOrEmployeeId.trim().toUpperCase();

    final avail = await checkRegistrationAvailability(
      email: cleanEmail,
      mobile: cleanMobile,
      mitId: cleanMitId,
    );
    if (!avail.emailAvailable) {
      throw Exception('This email is already registered. Please log in instead.');
    }
    if (!avail.mobileAvailable) {
      throw Exception('This mobile number is already registered to another account.');
    }
    if (!avail.mitIdAvailable) {
      throw Exception('MIT ID "$cleanMitId" is already registered to another account.');
    }

    _isLoggedOut = false;
    logoutReason = null;
    wasLoggedOutFromAnotherDevice = false;
    _kickedForDeviceId = null;
    pendingAuthLoading = true;
    final deviceId = await LocalStoreService.instance.getDeviceId();

    currentUser = UserModel(
      id: 'usr_${DateTime.now().millisecondsSinceEpoch}',
      name: name.trim(),
      email: cleanEmail,
      studentOrEmployeeId: cleanMitId,
      department: department,
      year: year,
      mobileNumber: cleanMobile,
      avatarUrl: avatarUrl,
      roles: const [UserRole.student],
      savedPostIds: const [],
      registeredEventIds: const [],
      hasCompletedProgressiveForm: true,
      interests: interests,
      activeDeviceId: deviceId,
    );
    activeRole = UserRole.student;
    _syncedDeviceId = deviceId;
    _restoredCompletedSession = true;
    _hadServerProfile = true;
    _invalidateDataCaches();
    await _persistProfile();
    await _callCredentialsFunction(
      action: 'set_password',
      email: cleanEmail,
      password: password,
      deviceId: deviceId,
    );
    notifyListeners();
    _scheduleLocalSave();
    unawaited(flushLocalSave());
    _subscribeRealtimeOwnProfile();
    _subscribePresence();
  }

  /// Logs in directly using Email OR Mobile Number + Password.
  Future<void> loginWithIdentifierAndPassword({
    required String identifier,
    required String password,
  }) async {
    final client = _client;
    if (client == null) {
      throw Exception('You are offline. Connect to the internet to log in.');
    }
    final cleanId = identifier.trim();
    if (cleanId.isEmpty) {
      throw Exception('Enter your registered email or mobile number.');
    }
    final deviceId = await LocalStoreService.instance.getDeviceId();

    final rows = await client
        .rpc('lookup_profile_for_login', params: {'p_identifier': cleanId})
        .timeout(const Duration(seconds: 12));
    if (rows is! List || rows.isEmpty) {
      throw Exception('Please check your email/mobile or password and try again.');
    }
    final serverRow = Map<String, dynamic>.from(rows.first as Map);
    final email = serverRow['email']?.toString() ?? '';
    final name = serverRow['name']?.toString() ?? '';
    final mobile = serverRow['mobile_number']?.toString() ?? '';

    await _callCredentialsFunction(
      action: 'verify_login',
      email: email.isNotEmpty ? email : cleanId,
      identifier: cleanId,
      password: password,
      deviceId: deviceId,
    );

    _isLoggedOut = false;
    logoutReason = null;
    wasLoggedOutFromAnotherDevice = false;
    _kickedForDeviceId = null;
    pendingAuthLoading = true;
    _restoredCompletedSession = serverRow['has_completed_progressive_form'] as bool? ?? true;

    await _adoptServerProfile(
      client,
      serverRow,
      name: name,
      email: email,
      mobileNumber: mobile,
      deviceId: deviceId,
    );
    await _pushLoginAlert(
      userId: serverRow['user_id']?.toString() ?? currentUser.id,
      deviceId: deviceId,
    );
    unawaited(
      AnalyticsService.instance.setUser(
        userId: currentUser.id,
        role: currentUser.roles.map((r) => r.name).join(','),
        department: currentUser.department,
        year: currentUser.year,
      ),
    );
    unawaited(AnalyticsService.instance.logEvent('login'));
  }

  /// Sends a Forgot Password request to Administration (`support_queries` table).
  Future<void> submitForgotPasswordQuery({
    required String email,
    String message = '',
  }) async {
    final client = _client;
    if (client == null) {
      throw Exception('You are offline. Connect to the internet to contact administration.');
    }
    final cleanEmail = email.trim().toLowerCase();
    String matchedUserId = '';
    String matchedName = '';
    String matchedMitId = '';
    try {
      final profile = await _bestProfileByEmail(cleanEmail, client);
      if (profile != null) {
        matchedUserId = profile['user_id']?.toString() ?? '';
        matchedName = profile['name']?.toString() ?? '';
        matchedMitId = profile['student_or_employee_id']?.toString() ?? '';
      }
    } catch (_) {
      // Best-effort profile enrichment.
    }
    final deviceId = await LocalStoreService.instance.getDeviceId();
    await client.from('support_queries').insert({
      'query_type': 'forgot_password',
      'email': cleanEmail,
      'user_id': matchedUserId,
      'user_name': matchedName,
      'student_or_employee_id': matchedMitId,
      'device_id': deviceId,
      'message': message.trim().isEmpty
          ? 'User requested password recovery assistance.'
          : message.trim(),
      'status': 'pending',
    }).timeout(const Duration(seconds: 12));
  }

  /// Runs during SplashScreen before HomeFeedScreen renders:
  /// 1. If a local session exists, verifies active_device_id on server so a
  ///    kicked device never flashes HomeFeedScreen.
  /// 2. If no local session exists (e.g. reinstalled on same Android device),
  ///    checks recover_session_by_device(deviceId) to auto-restore directly.
  Future<void> verifyOrRecoverSessionOnStartup() async {
    final client = _client;
    if (client == null) return;
    try {
      final deviceId = await LocalStoreService.instance.getDeviceId();
      if (!isLoggedOut && currentUser.id.isNotEmpty && currentUser.id != 'usr_101') {
        final rows = await client
            .from('profiles')
            .select('active_device_id')
            .eq('user_id', currentUser.id)
            .limit(1)
            .timeout(const Duration(seconds: 4));
        if (rows.isNotEmpty) {
          final serverDev = rows.first['active_device_id']?.toString() ?? '';
          if (serverDev.isNotEmpty && serverDev != deviceId) {
            await handleRemoteDeviceKick(serverDev);
          } else {
            _syncedDeviceId = deviceId;
          }
        }
      } else if (currentUser.id.isEmpty || currentUser.id == 'usr_101') {
        final rows = await client
            .rpc('recover_session_by_device', params: {'p_device_id': deviceId})
            .timeout(const Duration(seconds: 4));
        if (rows is List && rows.isNotEmpty) {
          final row = Map<String, dynamic>.from(rows.first as Map);
          _isLoggedOut = false;
          logoutReason = null;
          wasLoggedOutFromAnotherDevice = false;
          _restoredCompletedSession = true;
          await _adoptServerProfile(
            client,
            row,
            name: row['name']?.toString() ?? '',
            email: row['email']?.toString() ?? '',
            mobileNumber: row['mobile_number']?.toString() ?? '',
            deviceId: deviceId,
          );
        }
      }
    } catch (e) {
      debugPrint('StudentHub: startup session verify/recover skipped: $e');
    }
  }

  /// Smoothly logs out this device when another device logs into the account.
  Future<void> handleRemoteDeviceKick(String? newDeviceId) async {
    if (isLoggedOut) return;
    if (newDeviceId != null &&
        newDeviceId.isNotEmpty &&
        _kickedForDeviceId == newDeviceId) {
      return;
    }
    _kickedForDeviceId = newDeviceId ?? 'remote_kick';
    _notifications.insert(
      0,
      NotificationModel(
        id: 'notif_dev_${DateTime.now().microsecondsSinceEpoch}',
        title: 'Logged in on Another Device',
        body:
            'Your account is now active on another device. For single-device security, this device was signed out.',
        category: NotificationCategory.personal,
        timestamp: DateTime.now(),
      ),
    );
    await logout(
      reason: 'Your account is currently active on another device.',
      keepAsLastKnown: false,
      fromAnotherDevice: true,
    );
  }

  /// Verifies the account password (used when logging in from a device that is
  /// not the one that set the password). On success the account is adopted,
  /// the active device rotates server-side (kicking the previous session), and
  /// the owner's other devices are alerted about the new-device login.
  Future<void> loginWithPassword({
    required String name,
    required String email,
    required String mobileNumber,
    required String password,
  }) async {
    final client = _client;
    if (client == null) {
      throw Exception('You are offline. Connect to the internet to log in.');
    }
    final deviceId = await LocalStoreService.instance.getDeviceId();
    final serverRow = await _bestProfileByEmail(email, client);
    if (serverRow == null) {
      throw Exception('Account not found on server. Please check the email.');
    }
    await _callCredentialsFunction(
      action: 'verify_login',
      email: email,
      password: password,
      deviceId: deviceId,
    );
    await _adoptServerProfile(
      client,
      serverRow,
      name: name,
      email: email,
      mobileNumber: mobileNumber,
      deviceId: deviceId,
    );
    await _pushLoginAlert(
      userId: serverRow['user_id']?.toString() ?? currentUser.id,
      deviceId: deviceId,
    );
    unawaited(
      AnalyticsService.instance.setUser(
        userId: currentUser.id,
        role: currentUser.roles.map((r) => r.name).join(','),
        department: currentUser.department,
        year: currentUser.year,
      ),
    );
    unawaited(AnalyticsService.instance.logEvent('login'));
  }

  /// Resets an existing account password. Only succeeds when called from the
  /// device that originally set the password (server-enforced via
  /// `created_device_id`).
  Future<void> resetPassword({
    required String email,
    required String password,
  }) async {
    final client = _client;
    if (client == null) {
      throw Exception('You are offline. Connect to the internet to reset your password.');
    }
    final deviceId = await LocalStoreService.instance.getDeviceId();
    await _callCredentialsFunction(
      action: 'reset_password',
      email: email,
      password: password,
      deviceId: deviceId,
    );
  }

  /// Looks up the account for [email], preferring the most complete profile
  /// when duplicate rows exist (e.g. a phantom row created by an older build
  /// that fabricated local accounts). Completeness: a claimed MIT ID beats a
  /// completed onboarding flag beats a verified flag, so the real account
  /// always wins over an empty stub.
  Future<Map<String, dynamic>?> _bestProfileByEmail(
    String email,
    SupabaseClient client,
  ) async {
    final rows = await client
        .from('profiles')
        .select()
        .eq('email', email.trim().toLowerCase())
        .timeout(const Duration(seconds: 15));
    if (rows.isEmpty) return null;
    Map<String, dynamic>? best;
    var bestScore = -1;
    for (final r in rows) {
      // Deleted accounts (admin panel soft-delete residue) are never
      // loggable — even if the row still exists with the deleted marker.
      final deletedRoles = (r['roles'] as List?) ?? const [];
      if (deletedRoles.any((x) => x.toString() == 'deleted') ||
          (r['name']?.toString() ?? '') == '[DELETED USER]') {
        continue;
      }
      var score = 0;
      if ((r['student_or_employee_id']?.toString() ?? '').isNotEmpty) score += 4;
      if (r['has_completed_progressive_form'] as bool? ?? false) score += 2;
      if (r['is_verified'] as bool? ?? false) score += 1;
      if (score > bestScore) {
        bestScore = score;
        best = r;
      }
    }
    return best;
  }

  /// Shared tail of every successful login path: adopts the server profile as
  /// the current user and refreshes device-local caches.
  Future<void> _adoptServerProfile(
    SupabaseClient client,
    Map<String, dynamic> r, {
    required String name,
    required String email,
    required String mobileNumber,
    required String deviceId,
  }) async {
    final serverRoles = ((r['roles'] as List?) ?? const ['student'])
        .whereType<String>()
        .map(_roleFromName)
        .toList();
    final normalizedRoles = _normalizeRoles(serverRoles);

    currentUser = UserModel(
      id: r['user_id']?.toString() ?? 'usr_${DateTime.now().millisecondsSinceEpoch}',
      name: (r['name']?.toString() ?? '').isNotEmpty ? r['name'].toString() : name.trim(),
      email: email.trim().toLowerCase(),
      studentOrEmployeeId: r['student_or_employee_id']?.toString() ?? '',
      department: (r['department']?.toString() ?? '').isNotEmpty ? r['department'].toString() : config.departments.first,
      year: (r['year']?.toString() ?? '').isNotEmpty ? r['year'].toString() : config.academicYears.first,
      mobileNumber: (r['mobile_number']?.toString() ?? '').isNotEmpty ? r['mobile_number'].toString() : mobileNumber.trim(),
      avatarUrl: r['avatar_url']?.toString() ?? '',
      roles: normalizedRoles,
      savedPostIds: ((r['saved_post_ids'] as List?) ?? const []).whereType<String>().toList(),
      registeredEventIds: ((r['registered_event_ids'] as List?) ?? const []).whereType<String>().toList(),
      cancelledEventIds: ((r['cancelled_event_ids'] as List?) ?? const []).whereType<String>().toList(),
      congratulatedPostIds: ((r['congratulated_post_ids'] as List?) ?? const []).whereType<String>().toList(),
      likedPostIds: ((r['liked_post_ids'] as List?) ?? const []).whereType<String>().toList(),
      isVerified: r['is_verified'] as bool? ?? true,
      hasCompletedProgressiveForm: r['has_completed_progressive_form'] as bool? ?? false,
      interests: ((r['interests'] as List?) ?? const []).whereType<String>().toList(),
      activeDeviceId: deviceId,
    );

    final serverHidden =
        ((r['hidden_post_ids'] as List?) ?? const []).whereType<String>().toList();
    if (serverHidden.isNotEmpty) {
      _hiddenPostIds.addAll(serverHidden);
    }

    activeRole = _defaultActiveRoleFor(normalizedRoles);

    await client.from('profiles').update({
      'active_device_id': deviceId,
      'mobile_number': currentUser.mobileNumber,
      'updated_at': DateTime.now().toIso8601String(),
    }).eq('user_id', currentUser.id);

    _syncedDeviceId = deviceId;
    _hadServerProfile = true;
    _invalidateDataCaches();
    notifyListeners();
    _scheduleLocalSave();
    _subscribeRealtimeOwnProfile();
    _subscribePresence();
    // Pull latest posts and registrations right after login so counts are fresh
    unawaited(syncNow());
  }

  /// Calls the `account-credentials` edge function and maps server errors to
  /// human-readable messages.
  Future<Map<String, dynamic>> _callCredentialsFunction({
    required String action,
    required String email,
    String? identifier,
    required String password,
    required String deviceId,
  }) async {
    if (SupabaseConfig.pushSecret.isEmpty) {
      // Misconfigured build: the edge function rejects anonymous calls, so
      // fail with an explicit message instead of a confusing 401.
      throw Exception(
        'This build is missing the PUSH_SECRET. Rebuild with --dart-define=PUSH_SECRET=...',
      );
    }
    final res = await http
        .post(
          Uri.parse(SupabaseConfig.credentialsFunctionUrl),
          headers: {
            'Content-Type': 'application/json',
            'X-Push-Secret': SupabaseConfig.pushSecret,
          },
          body: jsonEncode({
            'action': action,
            'email': email.trim().toLowerCase(),
            if (identifier != null && identifier.trim().isNotEmpty)
              'identifier': identifier.trim(),
            'password': password,
            'device_id': deviceId,
          }),
        )
        .timeout(const Duration(seconds: 15));
    Map<String, dynamic> decoded = const {};
    if (res.body.isNotEmpty) {
      try {
        decoded = jsonDecode(res.body) as Map<String, dynamic>;
      } catch (_) {
        // Non-JSON error body: fall through to the generic message.
      }
    }
    if (res.statusCode >= 200 && res.statusCode < 300) return decoded;
    switch (decoded['error']?.toString()) {
      case 'wrong_password':
        throw Exception('Please check your password and try again.');
      case 'device_mismatch':
        throw Exception(
          'Password reset is only allowed from the device where the password was originally set.',
        );
      case 'password_already_set':
        throw PasswordRequiredException(
          mode: PasswordMode.enter,
          email: email.trim().toLowerCase(),
        );
      case 'account_not_found':
        throw Exception('Account not found on server. Please check the email.');
      case 'credentials_missing':
        throw PasswordRequiredException(
          mode: PasswordMode.set,
          email: email.trim().toLowerCase(),
          isExistingAccount: true,
        );
      default:
        throw Exception('Login failed (${res.statusCode}). Please try again.');
    }
  }

  /// Push alert to the account owner's other devices when a new device logs
  /// in with the correct password. Uses the existing send-push function; the
  /// logging-in device is excluded via skip_sender_device.
  Future<void> _pushLoginAlert({
    required String userId,
    required String deviceId,
  }) async {
    final client = _client;
    if (client == null) return;
    if (SupabaseConfig.pushSecret.isEmpty) return;
    try {
      final res = await http
          .post(
            Uri.parse(SupabaseConfig.pushFunctionUrl),
            headers: {
              'Content-Type': 'application/json',
              'X-Push-Secret': SupabaseConfig.pushSecret,
            },
            body: jsonEncode({
              'type': 'login_alert',
              'recipient_user_id': userId,
              'device_id': deviceId,
              'skip_sender_device': true,
              'title': '🔐 New Device Login',
              'body':
                  'Someone logged into your account from a new device. If this was not you, reset your password from Profile → ⋮ → Reset Password.',
              'category': 'announcement',
            }),
          )
          .timeout(const Duration(seconds: 8));
      if (res.statusCode < 200 || res.statusCode >= 300) {
        debugPrint(
          'StudentHub: login alert push rejected: ${res.statusCode} ${res.body}',
        );
      }
    } catch (e) {
      debugPrint('StudentHub: login alert push failed: $e');
    }
  }

  /// Checks whether an MIT ID (student/employee ID) is available or already
  /// registered to another user account on the server.
  Future<bool> isMitIdAvailable(
    String mitId, {
    String? excludeUserId,
  }) async {
    final trimmed = mitId.trim();
    if (trimmed.isEmpty) return true;
    final client = _client;
    if (client != null) {
      try {
        final rows = await client
            .from('profiles')
            .select('user_id, student_or_employee_id')
            .eq('student_or_employee_id', trimmed)
            .timeout(const Duration(seconds: 12));
        final targetExclude = excludeUserId ?? currentUser.id;
        final existingOther = rows.where(
          (r) =>
              r['user_id']?.toString() != null &&
              r['user_id']?.toString() != targetExclude &&
              r['user_id']?.toString() != '',
        );
        if (existingOther.isNotEmpty) return false;
      } catch (e) {
        debugPrint('StudentHub: error checking MIT ID availability: $e');
      }
    }
    return true;
  }

  Future<void> completeProgressiveForm({
    required String avatarUrl,
    required String department,
    required String year,
    required String studentOrEmployeeId,
    List<String> interests = const [],
  }) async {
    final trimmedId = studentOrEmployeeId.trim();
    if (trimmedId.isNotEmpty) {
      final available = await isMitIdAvailable(
        trimmedId,
        excludeUserId: currentUser.id,
      );
      if (!available) {
        throw Exception(
          'MIT ID "$trimmedId" is already registered to another account. Please use your unique MIT ID.',
        );
      }
    }

    currentUser = currentUser.copyWith(
      avatarUrl: avatarUrl,
      department: department,
      year: year,
      studentOrEmployeeId: trimmedId,
      interests: interests,
      hasCompletedProgressiveForm: true,
    );
    _invalidateDataCaches();
    notifyListeners();
    await _persistProfile();
    _scheduleLocalSave();
    unawaited(flushLocalSave());
  }

  UserModel? lastKnownUser;
  bool wasLoggedOutFromAnotherDevice = false;
  bool pendingAuthLoading = false;

  Future<void> logout({
    String? reason,
    bool keepAsLastKnown = true,
    bool fromAnotherDevice = false,
  }) async {
    _isLoggedOut = true;
    logoutReason = reason;
    wasLoggedOutFromAnotherDevice = fromAnotherDevice;
    _syncedDeviceId = null;
    unawaited(AnalyticsService.instance.logEvent('logout'));
    unawaited(AnalyticsService.instance.clearUser());
    if (fromAnotherDevice) {
      // Never offer "Continue as..." when another device actively owns the session
      lastKnownUser = null;
    } else if (keepAsLastKnown &&
        currentUser.name.isNotEmpty &&
        currentUser.email.isNotEmpty) {
      lastKnownUser = currentUser;
    } else if (!keepAsLastKnown &&
        lastKnownUser?.id.isNotEmpty == true &&
        lastKnownUser?.id == currentUser.id) {
      lastKnownUser = null;
    }
    _hadServerProfile = false;
    _profilesRealtimeChannel?.unsubscribe();
    _profilesRealtimeChannel = null;
    _postsRealtimeChannel?.unsubscribe();
    _postsRealtimeChannel = null;
    _untrackPresence();
    await LocalStoreService.instance.clearSnapshot();
    currentUser = UserModel(
      id: '',
      name: '',
      email: '',
      studentOrEmployeeId: '',
      department: config.departments.first,
      year: config.academicYears.first,
      mobileNumber: '',
      avatarUrl: '',
      roles: const [UserRole.student],
      savedPostIds: const [],
      registeredEventIds: const [],
      hasCompletedProgressiveForm: false,
    );
    _invalidateDataCaches();
    notifyListeners();
  }

  /// Pulls form submissions scoped to the current user (their own submissions
  /// plus submissions for posts they authored) via the `form-submissions` Edge
  /// Function, and merges them with device-local rows.
  Future<bool> _syncFormSubmissions(SupabaseClient client) async {
    if (SupabaseConfig.pushSecret.isEmpty || currentUser.id.isEmpty) {
      return false;
    }
    final res = await http
        .post(
          Uri.parse(SupabaseConfig.formSubmissionsFunctionUrl),
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer ${SupabaseConfig.anonKey}',
            'apikey': SupabaseConfig.anonKey,
            'X-Push-Secret': SupabaseConfig.pushSecret,
          },
          body: jsonEncode({
            'action': 'list',
            'user_id': currentUser.id,
          }),
        )
        .timeout(const Duration(seconds: 15));
    if (res.statusCode != 200) {
      throw Exception('form-submissions list failed: ${res.statusCode}');
    }
    final decoded = jsonDecode(res.body) as Map<String, dynamic>;
    final rows = ((decoded['submissions'] as List?) ?? const [])
        .whereType<Map>()
        .map((r) => Map<String, dynamic>.from(r))
        .toList();
    var changed = false;
    final localById = <String, FormSubmission>{
      for (final s in _formSubmissions) s.id: s,
    };
    final merged = List<FormSubmission>.from(_formSubmissions);
    for (final row in rows) {
      final id = row['id']?.toString() ?? '';
      final postId = row['post_id']?.toString() ?? '';
      if (id.isEmpty || postId.isEmpty) continue;
      final remote = FormSubmission(
        id: id,
        postId: postId,
        formId: row['form_id']?.toString().isEmpty == true
            ? null
            : row['form_id']?.toString(),
        userId: row['user_id']?.toString() ?? '',
        name: row['name']?.toString() ?? '',
        studentOrEmployeeId: row['student_or_employee_id']?.toString() ?? '',
        department: row['department']?.toString() ?? '',
        year: row['year']?.toString() ?? '',
        mobileNumber: row['mobile_number']?.toString() ?? '',
        answers:
            ((row['answers'] as Map?) ?? const {}).cast<String, dynamic>(),
        submittedAt: _parseDate(row['submitted_at']) ?? DateTime.now(),
      );
      final local = localById[id];
      if (local == null) {
        final missing = <String, FormSubmission>{
          for (final s in merged) '${s.postId}|${s.userId}': s,
        };
        final key = '${remote.postId}|${remote.userId}';
        final existing = missing[key];
        if (existing != null) {
          final idx = merged.indexOf(existing);
          merged[idx] = existing.copyWith(
            name: existing.name.isNotEmpty ? existing.name : remote.name,
            studentOrEmployeeId: existing.studentOrEmployeeId.isNotEmpty
                ? existing.studentOrEmployeeId
                : remote.studentOrEmployeeId,
            department: existing.department.isNotEmpty
                ? existing.department
                : remote.department,
            year: existing.year.isNotEmpty ? existing.year : remote.year,
            mobileNumber: existing.mobileNumber.isNotEmpty
                ? existing.mobileNumber
                : remote.mobileNumber,
          );
        } else {
          merged.add(remote);
        }
        changed = true;
      } else {
        final enriched = local.copyWith(
          name: local.name.isNotEmpty ? local.name : remote.name,
          studentOrEmployeeId: local.studentOrEmployeeId.isNotEmpty
              ? local.studentOrEmployeeId
              : remote.studentOrEmployeeId,
          department: local.department.isNotEmpty
              ? local.department
              : remote.department,
          year: local.year.isNotEmpty ? local.year : remote.year,
          mobileNumber: local.mobileNumber.isNotEmpty
              ? local.mobileNumber
              : remote.mobileNumber,
        );
        final idx = merged.indexOf(local);
        if (idx != -1 && !_sameSubmission(local, enriched)) {
          merged[idx] = enriched;
          changed = true;
        }
      }
    }
    if (changed) {
      _formSubmissions = merged;
    }
    return changed;
  }

  static bool _sameSubmission(FormSubmission a, FormSubmission b) =>
      a.name == b.name &&
      a.studentOrEmployeeId == b.studentOrEmployeeId &&
      a.department == b.department &&
      a.year == b.year &&
      a.mobileNumber == b.mobileNumber;

  final Map<String, UserModel> _knownProfiles = {};

  /// Syncs profiles for all registrants and submission authors from Supabase
  /// `profiles` table into [_knownProfiles]. This ensures hosts see the real
  /// student name, MIT ID, department, year, and mobile number even for
  /// historical registrations or when form_submissions table row is missing.
  Future<bool> _syncProfilesForRegistrants(SupabaseClient client) async {
    final uids = <String>{
      for (final p in _posts) ...p.registeredUserIds,
      for (final p in _posts) p.authorId,
      for (final s in _formSubmissions) s.userId,
    }.where((id) => id.isNotEmpty && id != currentUser.id).toList();

    if (uids.isEmpty) return false;

    var changed = false;
    try {
      final chunks = <List<String>>[];
      for (var i = 0; i < uids.length; i += 50) {
        chunks.add(uids.sublist(i, math.min(i + 50, uids.length)));
      }
      for (final chunk in chunks) {
        final rows = await client
            .from('profiles')
            .select()
            .inFilter('user_id', chunk)
            .timeout(const Duration(seconds: 8));

        for (final row in rows) {
          final uid = row['user_id']?.toString() ?? '';
          if (uid.isEmpty) continue;
          final avatar = _sanitizeAvatarUrl(row['avatar_url']?.toString()) ?? '';
          final serverRoles = ((row['roles'] as List?) ?? const [])
              .whereType<String>()
              .map(_roleFromName)
              .toList();
          final user = UserModel(
            id: uid,
            name: row['name']?.toString() ?? '',
            email: row['email']?.toString() ?? '',
            studentOrEmployeeId: row['student_or_employee_id']?.toString() ?? '',
            department: row['department']?.toString() ?? '',
            year: row['year']?.toString() ?? '',
            mobileNumber: row['mobile_number']?.toString() ?? '',
            avatarUrl: avatar,
            roles: _normalizeRoles(
              serverRoles.isEmpty ? const [UserRole.student] : serverRoles,
            ),
            savedPostIds: const [],
            registeredEventIds: const [],
          );
          if (_knownProfiles[uid] == null ||
              _knownProfiles[uid]!.name != user.name ||
              _knownProfiles[uid]!.mobileNumber != user.mobileNumber ||
              _knownProfiles[uid]!.avatarUrl != user.avatarUrl ||
              _knownProfiles[uid]!.roles.length != user.roles.length) {
            _knownProfiles[uid] = user;
            changed = true;
          }
          if (avatar.isNotEmpty) {
            final oldAvatar = _authorAvatarCache[uid];
            if (oldAvatar != null && oldAvatar != avatar) {
              clearCachedImage(oldAvatar);
              clearCachedImage(avatar);
            }
            _authorAvatarCache[uid] = avatar;
            for (var i = 0; i < _posts.length; i++) {
              if (_posts[i].authorId == uid && _posts[i].authorAvatarUrl != avatar) {
                _posts[i] = _posts[i].copyWith(authorAvatarUrl: avatar);
                changed = true;
              }
            }
          }
          final appreciatedBy =
              ((row['appreciated_by_user_ids'] as List?) ?? const [])
                  .whereType<String>()
                  .toList();
          if (_profileLikes[uid] != appreciatedBy.length) {
            _profileLikes[uid] = appreciatedBy.length;
            changed = true;
          }
          final meInList = appreciatedBy.contains(currentUser.id);
          if (meInList && !_likedProfileAuthorIds.contains(uid)) {
            _likedProfileAuthorIds.add(uid);
            changed = true;
          } else if (!meInList && _likedProfileAuthorIds.contains(uid)) {
            _likedProfileAuthorIds.remove(uid);
            changed = true;
          }
        }
      }
      if (changed) {
        _invalidateDataCaches();
        notifyListeners();
        _scheduleLocalSave();
      }
      return changed;
    } catch (e) {
      debugPrint('StudentHub: profiles lookup failed: $e');
      return false;
    }
  }

  UserModel? getKnownProfile(String authorId, String authorName) {
    if (authorId.isNotEmpty && _knownProfiles.containsKey(authorId)) {
      return _knownProfiles[authorId];
    }
    final normalized = authorName.trim().toLowerCase();
    if (normalized.isNotEmpty) {
      for (final p in _knownProfiles.values) {
        if (p.name.trim().toLowerCase() == normalized) {
          return p;
        }
      }
    }
    return null;
  }

  Future<UserModel?> fetchProfileForCreator(
    String authorId,
    String authorName,
  ) async {
    final cached = getKnownProfile(authorId, authorName);
    if (cached != null &&
        cached.email.trim().isNotEmpty &&
        cached.department.trim().isNotEmpty) {
      return cached;
    }

    final client = _client;
    if (client == null) return cached;

    try {
      List<dynamic> rows = const [];
      if (authorId.trim().isNotEmpty) {
        rows = await client
            .from('profiles')
            .select()
            .eq('user_id', authorId.trim())
            .limit(1)
            .timeout(const Duration(seconds: 8));
      }
      if (rows.isEmpty && authorName.trim().isNotEmpty) {
        rows = await client
            .from('profiles')
            .select()
            .ilike('name', authorName.trim())
            .limit(1)
            .timeout(const Duration(seconds: 8));
      }
      if (rows.isEmpty) return cached;

      final row = rows.first as Map<String, dynamic>;
      final uid = row['user_id']?.toString() ?? authorId;
      final avatar = _sanitizeAvatarUrl(row['avatar_url']?.toString()) ?? '';
      final user = UserModel(
        id: uid,
        name: row['name']?.toString() ?? authorName,
        email: row['email']?.toString() ?? '',
        studentOrEmployeeId: row['student_or_employee_id']?.toString() ?? '',
        department: row['department']?.toString() ?? '',
        year: row['year']?.toString() ?? '',
        mobileNumber: row['mobile_number']?.toString() ?? '',
        avatarUrl: avatar,
        roles: const [UserRole.student],
        savedPostIds: const [],
        registeredEventIds: const [],
      );

      if (uid.isNotEmpty) {
        _knownProfiles[uid] = user;
        if (avatar.isNotEmpty) {
          _authorAvatarCache[uid] = avatar;
        }
        notifyListeners();
      }
      return user;
    } catch (e) {
      debugPrint('StudentHub: fetchProfileForCreator failed: $e');
      return cached;
    }
  }

  /// Normalizes a user's role list so elevated creator roles (`faculty`,
  /// `eventHost`) operate directly without a redundant `student` role to swap
  /// between. Falls back to `[UserRole.student]` if empty.
  static List<UserRole> _normalizeRoles(List<UserRole> roles) {
    if (roles.isEmpty) return const [UserRole.student];
    final hasElevated =
        roles.contains(UserRole.faculty) || roles.contains(UserRole.eventHost);
    if (!hasElevated) return List<UserRole>.from(roles);
    final filtered = roles.where((r) => r != UserRole.student).toList();
    return filtered.isEmpty ? const [UserRole.student] : filtered;
  }

  static UserRole _defaultActiveRoleFor(List<UserRole> roles) {
    if (roles.contains(UserRole.eventHost)) return UserRole.eventHost;
    if (roles.contains(UserRole.faculty)) return UserRole.faculty;
    return roles.isNotEmpty ? roles.first : UserRole.student;
  }

  void switchActiveRole(UserRole newRole) {
    // Both conditions required: the role must actually be granted, and it must
    // differ from the current one (an OR here would let a user "switch" into a
    // role they were never granted).
    if (currentUser.roles.contains(newRole) && activeRole != newRole) {
      activeRole = newRole;
      notifyListeners();
      _scheduleLocalSave();
    }
  }

  // --- Supabase persistence ---
  SupabaseClient? get _client {
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }

  /// Cached backend reachability verdict (see [checkBackendReachable]) so
  /// publish flows fail instantly while offline instead of waiting out the
  /// probe timeout, which can be several seconds when the network is dead.
  static const _reachabilityOnlineWindow = Duration(seconds: 15);
  static const _reachabilityOfflineWindow = Duration(seconds: 45);
  DateTime? _lastReachabilityCheck;
  bool _backendReachable = false;

  void _recordReachability(bool reachable) {
    _backendReachable = reachable;
    _lastReachabilityCheck = DateTime.now();
  }

  /// Loads posts, the device user's profile and every role request from
  /// Supabase when available; merges them with device-local state so nothing
  /// saved on this device is ever dropped. Bounded by a timeout so a dead/slow
  /// network can never block the UI. Returns whether the backend was actually
  /// reached and whether the merge changed anything (so periodic polls stay
  /// silent when nothing changed).
  RealtimeChannel? _postsRealtimeChannel;

  void _subscribeRealtimePosts() {
    final client = _client;
    if (client == null || _postsRealtimeChannel != null) return;
    try {
      _postsRealtimeChannel = client
          .channel('public:posts')
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'posts',
            callback: (payload) {
              _handleRealtimePostPayload(payload);
            },
          )
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'broadcasts',
            callback: (payload) {
              _syncAdminBroadcasts(client);
            },
          )
          .onBroadcast(
            event: 'admin_broadcast',
            callback: (payload) {
              try {
                final id = payload['id']?.toString() ?? '';
                final title = payload['title']?.toString() ?? '';
                final body = payload['body']?.toString() ?? '';
                final branch = payload['branch']?.toString() ?? 'ALL';
                final year = payload['year']?.toString() ?? 'ALL';
                final targetUserId = payload['target_user_id']?.toString() ?? '';
                if (targetUserId.isNotEmpty && targetUserId != currentUser.id) {
                  return;
                }
                if (!_matchesBroadcastAudience(branch: branch, year: year)) {
                  return;
                }
                if (id.isNotEmpty && title.isNotEmpty) {
                  final broadcastNotifId = 'notif_admin_broadcast_$id';
                  final isUpdate = id.startsWith('announcement_update_') ||
                      title.toLowerCase().contains('update');
                  final displayTitle = title.startsWith('📢') ||
                          title.startsWith('🚀') ||
                          title.startsWith('⚠️')
                      ? title
                      : (isUpdate ? '🚀 $title' : '📢 $title');
                  if (!_notifications.any((n) => n.id == broadcastNotifId) &&
                      !_dismissedNotificationIds.contains(id) &&
                      !_dismissedNotificationIds.contains(broadcastNotifId)) {
                    _notifications.insert(
                      0,
                      NotificationModel(
                        id: broadcastNotifId,
                        title: displayTitle,
                        body: '$body\n\nBy Admin',
                        category: NotificationCategory.general,
                        timestamp: DateTime.now(),
                        relatedPostId: isUpdate ? 'app_update' : null,
                      ),
                    );
                    _invalidateDataCaches();
                    notifyListeners();
                    _scheduleLocalSave();
                  }
                }
              } catch (_) {}
              _syncAdminBroadcasts(client);
            },
          )
          .onBroadcast(
            event: 'post_sync',
            callback: (payload) {
              try {
                final record = payload['record'] as Map<String, dynamic>?;
                if (record != null && record.isNotEmpty) {
                  final post = _postFromRow(record);
                  if (post != null) {
                    _serverKnownIds.add(post.id);
                    final idx = _posts.indexWhere((p) => p.id == post.id);
                    if (idx != -1) {
                      final existing = _posts[idx];
                      // Same guard as the postgres realtime handler: the
                      // broadcast echo carries the author's own post row as it
                      // was written to the server — sanitized, with any still
                      // -uploading device-only images stripped. Never let the
                      // echo downgrade the better in-memory version.
                      final downgrade =
                          !_hasUsableRemoteSource(post) &&
                          (_hasUsableRemoteSource(existing) ||
                              _hasDeviceOnlySources(existing));
                      final isNewRepost =
                          post.authorId != currentUser.id &&
                          post.repostedAt != null &&
                          (existing.repostedAt == null ||
                              post.repostedAt!.isAfter(existing.repostedAt!)) &&
                          matchesDepartment(post) &&
                          matchesYear(post);
                      if (!downgrade) {
                        if (isNewRepost) {
                          _pendingRemotePosts.removeWhere((p) => p.id == post.id);
                          _pendingRemotePosts.insert(0, post);
                        } else {
                          _posts[idx] = post;
                        }
                      }
                    } else if (post.authorId == currentUser.id) {
                      if (!_publishingPostTitles.containsKey(post.id)) {
                        _posts.insert(0, post);
                      }
                    } else if (matchesDepartment(post) && matchesYear(post)) {
                      if (!_pendingRemotePosts.any((p) => p.id == post.id)) {
                        _pendingRemotePosts.insert(0, post);
                      }
                    } else {
                      _posts.insert(0, post);
                    }
                    _posts.sort((a, b) => b.feedTimestamp.compareTo(a.feedTimestamp));
                    _invalidateDataCaches();
                    notifyListeners();
                    _scheduleLocalSave();
                  }
                }
              } catch (_) {}
            },
          )
          .onBroadcast(
            event: 'profile_updated',
            callback: (payload) {
              try {
                final targetUserId = payload['user_id']?.toString() ?? '';
                final newAvatar = payload['avatar_url']?.toString() ?? '';
                if (targetUserId.isNotEmpty && targetUserId != currentUser.id) {
                  final sanitized = _sanitizeAvatarUrl(newAvatar) ?? '';
                  final oldAvatar = _authorAvatarCache[targetUserId];
                  if (oldAvatar != null && oldAvatar.isNotEmpty) {
                    clearCachedImage(oldAvatar);
                  }
                  clearCachedImage(sanitized);
                  _authorAvatarCache[targetUserId] = sanitized;
                  if (_knownProfiles.containsKey(targetUserId)) {
                    _knownProfiles[targetUserId] = _knownProfiles[targetUserId]!.copyWith(avatarUrl: sanitized);
                  }
                  for (var i = 0; i < _posts.length; i++) {
                    if (_posts[i].authorId == targetUserId && _posts[i].authorAvatarUrl != sanitized) {
                      _posts[i] = _posts[i].copyWith(authorAvatarUrl: sanitized);
                    }
                  }
                  _invalidateDataCaches();
                  notifyListeners();
                  _scheduleLocalSave();
                }
              } catch (_) {}
            },
          )
          .onBroadcast(
            event: 'post_milestone',
            callback: (payload) {
              try {
                final targetAuthorId =
                    payload['target_author_id']?.toString() ?? '';
                final targetAuthorName =
                    payload['target_author_name']?.toString() ?? '';
                final actorId = payload['actor_id']?.toString() ?? '';
                final postId = payload['post_id']?.toString() ?? '';
                final title = payload['title']?.toString() ?? '';
                final body = payload['body']?.toString() ?? '';

                // ONLY notify the creator on their own device, never the actor
                final isMyPost = (targetAuthorId.isNotEmpty &&
                        targetAuthorId == currentUser.id) ||
                    (targetAuthorName.isNotEmpty &&
                        targetAuthorName.trim().toLowerCase() ==
                            currentUser.name.trim().toLowerCase());
                if (isMyPost &&
                    actorId != currentUser.id &&
                    title.isNotEmpty &&
                    body.isNotEmpty) {
                  addPostMilestoneNotification(
                    postId: postId,
                    title: title,
                    body: body,
                  );
                }
              } catch (_) {}
            },
          )
          .onBroadcast(
            event: 'post_congratulated',
            callback: (payload) {
              try {
                final targetAuthorId = payload['target_author_id']?.toString() ?? '';
                final targetAuthorName = payload['target_author_name']?.toString() ?? '';
                final likerId = payload['liker_id']?.toString() ?? '';
                final likerName = payload['liker_name']?.toString() ?? 'Someone';
                final postId = payload['post_id']?.toString() ?? '';
                final postTitle = payload['post_title']?.toString() ?? 'your post';

                // ONLY notify the creator on their own device, never the sender
                final isMyPost = (targetAuthorId.isNotEmpty && targetAuthorId == currentUser.id) ||
                    (targetAuthorName.isNotEmpty &&
                        targetAuthorName.trim().toLowerCase() == currentUser.name.trim().toLowerCase());
                if (isMyPost && likerId != currentUser.id) {
                  _notifications.insert(
                    0,
                    NotificationModel(
                      id: 'notif_congrat_${DateTime.now().millisecondsSinceEpoch}',
                      title: '👏 New Congratulation!',
                      body: '$likerName congratulated you on "$postTitle"',
                      category: NotificationCategory.personal,
                      timestamp: DateTime.now().toUtc(),
                      relatedPostId: postId,
                    ),
                  );
                  _invalidateDataCaches();
                  notifyListeners();
                  _scheduleLocalSave();
                }
              } catch (_) {}
            },
          )
          .onBroadcast(
            event: 'profile_appreciated',
            callback: (payload) {
              try {
                final targetAuthorId = payload['target_author_id']?.toString() ?? '';
                final likerId = payload['liker_id']?.toString() ?? '';
                final likerName = payload['liker_name']?.toString() ?? 'Someone';
                if (targetAuthorId.isNotEmpty) {
                  // If this is the creator's device and not the liker, show notification
                  if (targetAuthorId == currentUser.id && likerId != currentUser.id) {
                    _notifications.insert(
                      0,
                      NotificationModel(
                        id: 'notif_prof_like_${DateTime.now().millisecondsSinceEpoch}',
                        title: '⭐ Profile Appreciated!',
                        body: '$likerName appreciated your creator profile.',
                        category: NotificationCategory.personal,
                        timestamp: DateTime.now().toUtc(),
                      ),
                    );
                    _invalidateDataCaches();
                    notifyListeners();
                    _scheduleLocalSave();
                  }
                  // Reconcile the authoritative count from the server instead of
                  // blind-incrementing (counts are server-persisted now).
                  unawaited(refreshProfileLikesFor(targetAuthorId));
                }
              } catch (_) {}
            },
          )
          .subscribe();
      debugPrint('StudentHub: Realtime posts channel subscribed.');
    } catch (e) {
      debugPrint('StudentHub: Realtime posts subscription error: $e');
    }
  }

  void _handleRealtimePostPayload(dynamic payload) {
    try {
      final eventType = payload.eventType;
      if (eventType == PostgresChangeEvent.insert ||
          eventType == PostgresChangeEvent.update) {
        final record = payload.newRecord;
        if (record.isEmpty) return;
        final post = _postFromRow(record);
        if (post == null) return;

        _serverKnownIds.add(post.id);
        final idx = _posts.indexWhere((p) => p.id == post.id);
        final prevRegCount = idx != -1 ? _posts[idx].registeredUserIds.length : 0;
        if (idx != -1) {
          final existing = _posts[idx];
          // A row with no real, resolvable URLs (device-only refs or the
          // neutral fallback) is a stale write from a failed upload. Never
          // downgrade the better in-memory version, which may hold URLs that
          // are newer than the row — otherwise the author's own device would
          // lose its local images to an echo of its own sanitized row.
          final downgrade =
              !_hasUsableRemoteSource(post) &&
              (_hasUsableRemoteSource(existing) ||
                  _hasDeviceOnlySources(existing));
          final isNewRepost =
              post.authorId != currentUser.id &&
              post.repostedAt != null &&
              (existing.repostedAt == null ||
                  post.repostedAt!.isAfter(existing.repostedAt!)) &&
              matchesDepartment(post) &&
              matchesYear(post);
          if (!downgrade) {
            if (isNewRepost) {
              _pendingRemotePosts.removeWhere((p) => p.id == post.id);
              _pendingRemotePosts.insert(0, post);
            } else {
              _posts[idx] = post;
            }
          }
        } else if (post.authorId == currentUser.id) {
          if (!_publishingPostTitles.containsKey(post.id)) {
            _posts.insert(0, post);
          }
        } else if (matchesDepartment(post) && matchesYear(post)) {
          if (!_pendingRemotePosts.any((p) => p.id == post.id)) {
            _pendingRemotePosts.insert(0, post);
          }
        } else {
          _posts.insert(0, post);
        }
        _posts.sort((a, b) => b.feedTimestamp.compareTo(a.feedTimestamp));

        // Respect the "notifications cleared" marker and audience targeting:
        // only INSERT events matching the user's department & year create a bell item.
        final cleared =
            _notificationsCleared &&
            _notificationsClearedAt != null &&
            post.timestamp.isBefore(_notificationsClearedAt!);
        if (eventType == PostgresChangeEvent.insert &&
            !cleared &&
            matchesDepartment(post) &&
            matchesYear(post) &&
            !_notifications.any((n) => n.relatedPostId == post.id)) {
          _notifications.insert(
            0,
            _postNotification(
              post,
              publishedByMe: post.authorId == currentUser.id,
            ),
          );
        }
        if (post.authorId == currentUser.id &&
            post.isEvent &&
            post.registeredUserIds.length > prevRegCount) {
          _addHostRegistrationCountNotification(post);
        }
        _reconcileCurrentUserFromPosts(onlyPostId: post.id);

        _invalidateDataCaches();
        notifyListeners();
        _scheduleLocalSave();
      } else if (eventType == PostgresChangeEvent.delete) {
        final oldRecord = payload.oldRecord;
        final deletedId = oldRecord['id']?.toString();
        if (deletedId != null && deletedId.isNotEmpty) {
          _posts.removeWhere((p) => p.id == deletedId);
          _serverKnownIds.remove(deletedId);
          _invalidateDataCaches();
          notifyListeners();
          _scheduleLocalSave();
        }
      }
    } catch (e) {
      debugPrint('StudentHub: error handling realtime payload: $e');
    }
  }

  RealtimeChannel? _profilesRealtimeChannel;

  /// Subscribes to DELETE events on the caller's own profile row so an admin
  /// panel deletion force-logs-out and wipes this device within seconds
  /// instead of waiting for the next periodic sync.
  void _subscribeRealtimeOwnProfile() {
    final client = _client;
    if (client == null || _profilesRealtimeChannel != null) return;
    if (currentUser.id.isEmpty) return;
    final userId = currentUser.id;
    try {
      _profilesRealtimeChannel = client
          .channel('public:profiles')
          .onPostgresChanges(
            event: PostgresChangeEvent.delete,
            schema: 'public',
            table: 'profiles',
            filter: PostgresChangeFilter(
              type: PostgresChangeFilterType.eq,
              column: 'user_id',
              value: userId,
            ),
            callback: (payload) {
              if (payload.oldRecord['user_id']?.toString() == userId) {
                debugPrint(
                    'StudentHub: own profile deleted on server — wiping device.');
                unawaited(_wipeAccountForDeletion());
              }
            },
          )
          .onPostgresChanges(
            event: PostgresChangeEvent.update,
            schema: 'public',
            table: 'profiles',
            filter: PostgresChangeFilter(
              type: PostgresChangeFilterType.eq,
              column: 'user_id',
              value: userId,
            ),
            callback: (payload) async {
              final newDev = payload.newRecord['active_device_id']?.toString() ?? '';
              if (newDev.isEmpty) return;
              final localDev = await LocalStoreService.instance.getDeviceId();
              if (newDev != localDev && !isLoggedOut) {
                unawaited(handleRemoteDeviceKick(newDev));
              }
            },
          )
          .subscribe();
      debugPrint('StudentHub: Realtime own-profile channel subscribed.');
    } catch (e) {
      debugPrint('StudentHub: Realtime own-profile subscription error: $e');
    }
  }

  /// Account permanently deleted on the server (admin panel). Force-log-out,
  /// clear the local snapshot and never offer the deleted account as a
  /// continue-as option again.
  Future<void> _wipeAccountForDeletion() async {
    if (isLoggedOut) return;
    await logout(
      reason: 'Your account was deleted by an administrator.',
      keepAsLastKnown: false,
    );
  }

  RealtimeChannel? _presenceChannel;

  /// Real live presence: joins the shared `online-students` channel so the
  /// admin panel shows who has the app open and logged in right now.
  /// Presence entries are tied to this socket and disappear automatically
  /// when it disconnects (app closed / network lost), so no false "online"
  /// states can accumulate and no periodic re-track timer is needed.
  void _subscribePresence() {
    final client = _client;
    if (client == null || _presenceChannel != null) return;
    if (isLoggedOut || currentUser.id.isEmpty) return;
    final channel = client.channel('online-students');
    try {
      channel.onPresenceSync((_) {}).subscribe((status, error) async {
        if (status == RealtimeSubscribeStatus.subscribed) {
          await _trackPresence();
        }
      });
      _presenceChannel = channel;
      debugPrint('StudentHub: Realtime presence subscribed.');
    } catch (e) {
      debugPrint('StudentHub: Realtime presence subscription error: $e');
    }
  }

  /// Publishes only the current user's ID as this socket's presence payload.
  /// The admin panel resolves profile details from the `profiles` table so no
  /// personal info (email, phone, student ID) is broadcast to other students.
  Future<void> _trackPresence() async {
    final channel = _presenceChannel;
    if (channel == null || isLoggedOut || currentUser.id.isEmpty) return;
    try {
      await channel.track({
        'user_id': currentUser.id,
      });
    } catch (e) {
      debugPrint('StudentHub: presence track failed: $e');
    }
  }

  void _untrackPresence() {
    try {
      _presenceChannel?.untrack();
    } catch (_) {}
    _presenceChannel?.unsubscribe();
    _presenceChannel = null;
  }

  Future<({bool success, bool changed})> _syncFromBackend({
    bool bufferNewPosts = false,
  }) async {
    final client = _client;
    if (client == null) {
      _recordReachability(false);
      return (success: false, changed: false);
    }
    _subscribeRealtimePosts();
    _subscribeRealtimeOwnProfile();
    _subscribePresence();

    var changed = false;
    try {
      final rows = await client
          .from('posts')
          .select()
          .order('created_at', ascending: false)
          .limit(100)
          .timeout(const Duration(seconds: 15));
      final fetched = rows
          .map(_postFromRow)
          .whereType<PostModel>()
          .toList();
      if (fetched.isEmpty) {
        // No remote posts
      } else {
        final remoteIds = fetched.map((p) => p.id).toSet();
        _serverKnownIds.addAll(remoteIds);

        // Posts this device once confirmed on the server but the server no
        // longer returns were deleted elsewhere — drop them from the local feed.
        final disappeared = _posts
            .where(
              (p) =>
                  _serverKnownIds.contains(p.id) && !remoteIds.contains(p.id),
            )
            .map((p) => p.id)
            .toSet();

        // Only posts never confirmed by the server (created offline / failed
        // write) count as "local only"; server-known posts must never be
        // re-uploaded from a stale copy, or deleted posts come back to life.
        final localOnly = _posts
            .where(
              (p) => !remoteIds.contains(p.id) && !_serverKnownIds.contains(p.id),
            )
            .toList();
        final newRemote = fetched
            .where(
              (p) =>
                  !_posts.any((local) => local.id == p.id) &&
                  !_pendingRemotePosts.any((pending) => pending.id == p.id),
            )
            .toList();

        // In-app notification for posts matching user's department & year.
        for (final post in fetched) {
          if (_notificationsCleared &&
              _notificationsClearedAt != null &&
              !post.timestamp.toUtc().isAfter(_notificationsClearedAt!.toUtc())) {
            continue;
          }
          if (_dismissedNotificationIds.contains(post.id)) {
            continue;
          }
          if (!matchesDepartment(post) || !matchesYear(post)) {
            continue;
          }
          if (!_notifications.any((n) => n.relatedPostId == post.id)) {
            _notifications.insert(
              0,
              _postNotification(
                post,
                publishedByMe: post.authorId == currentUser.id,
              ),
            );
            changed = true;
          }
          if (post.authorId == currentUser.id &&
              post.isEvent &&
              post.registeredUserIds.isNotEmpty) {
            if (_addHostRegistrationCountNotification(post)) {
              changed = true;
            }
          }
        }
        if (bufferNewPosts) {
          final localById = {for (final p in _posts) p.id: p};
          final updatedExisting = <PostModel>[];
          final repostedForPill = <PostModel>[];
          for (final p in fetched) {
            final local = localById[p.id];
            if (local == null) continue;
            final isNewRepost =
                p.authorId != currentUser.id &&
                p.repostedAt != null &&
                (local.repostedAt == null ||
                    p.repostedAt!.isAfter(local.repostedAt!)) &&
                matchesDepartment(p) &&
                matchesYear(p);
            if (isNewRepost) {
              updatedExisting.add(local);
              repostedForPill.add(p);
            } else {
              updatedExisting.add(p);
            }
          }
          final bufferedForPill = [
            ...newRemote.where(
              (p) =>
                  p.authorId != currentUser.id &&
                  matchesDepartment(p) &&
                  matchesYear(p),
            ),
            ...repostedForPill,
          ];
          final nonFeedNew = newRemote
              .where(
                (p) =>
                    p.authorId != currentUser.id &&
                    (!matchesDepartment(p) || !matchesYear(p)),
              )
              .toList();
          final ownNew = newRemote
              .where(
                (p) =>
                    p.authorId == currentUser.id &&
                    !_publishingPostTitles.containsKey(p.id),
              )
              .toList();
          if (bufferedForPill.isNotEmpty) {
            _pendingRemotePosts.insertAll(0, bufferedForPill);
          }
          _posts = [...localOnly, ...ownNew, ...nonFeedNew, ...updatedExisting];
        } else {
          _posts = [...localOnly, ...fetched];
        }
        _posts.sort((a, b) => b.feedTimestamp.compareTo(a.feedTimestamp));
        for (final post in localOnly) {
          _persistPost(post);
        }
        // Rows written by older builds (or after failed uploads) may still
        // carry `local://` device refs that other devices cannot resolve.
        // Only the author's device has the files, so re-persist those posts
        // to backfill the server row with real URLs.
        for (final post in _posts) {
          if (post.authorId == currentUser.id && _hasDeviceOnlySources(post)) {
            _persistPost(post);
          }
        }
        changed =
            changed ||
            disappeared.isNotEmpty ||
            localOnly.isNotEmpty ||
            newRemote.isNotEmpty;
      }
    } catch (e) {
      // Table missing / offline: keep the in-memory seeds.
      debugPrint('StudentHub: backend sync failed: $e');
      _recordReachability(false);
      return (success: false, changed: false);
    }

    // Profile (server-granted roles), forms, registrants, role requests and
    // broadcasts are best-effort extras: failures never block the posts sync.
    // They run concurrently so a full sync completes in ~1s instead of a
    // chain of sequential round-trips.
    final extras = await Future.wait<bool>([
      _syncOwnProfile(client).catchError((e) {
        debugPrint('StudentHub: profile sync failed: $e');
        return false;
      }),
      _syncFormSubmissions(client).catchError((e) {
        debugPrint('StudentHub: form submissions sync failed: $e');
        return false;
      }),
      _syncProfilesForRegistrants(client).catchError((e) {
        debugPrint('StudentHub: registrant profiles sync failed: $e');
        return false;
      }),
      _syncRoleRequests(client).catchError((e) {
        debugPrint('StudentHub: role request sync failed: $e');
        return false;
      }),
      _syncAdminBroadcasts(client).catchError((e) {
        debugPrint('StudentHub: broadcast sync failed: $e');
        return false;
      }),
      _syncAppUpdateNotification(client).catchError((e) {
        debugPrint('StudentHub: app update notif sync failed: $e');
        return false;
      }),
    ]);
    if (_deduplicateNotifications()) changed = true;
    if (_reconcileCurrentUserFromPosts()) {
      changed = true;
      unawaited(_syncUserInteractionListsToProfile());
    }
    if (extras.any((changedExtra) => changedExtra)) changed = true;
    if (changed) {
      _invalidateDataCaches();
      notifyListeners();
      _scheduleLocalSave();
      unawaited(flushLocalSave());
    }
    _recordReachability(true);
    return (success: true, changed: changed);
  }

  /// Pulls ADMIN broadcasts (sent from the admin panel) into the in-app
  /// notification bell only — they never appear in the campus feed. Each
  /// broadcast becomes an unread notification carrying the "By Admin" marker.
  Future<bool> _syncAdminBroadcasts(SupabaseClient client) async {
    try {
      final rows = await client
          .from('broadcasts')
          .select()
          .order('created_at', ascending: false)
          .limit(30)
          .timeout(const Duration(seconds: 15));
      var changed = false;
      final nowUtc = DateTime.now().toUtc();
      // For fresh installs or unrecorded clear timestamps, show broadcasts
      // from the last 14 days so students don't miss recent announcements
      // across app updates.
      final defaultCutoff = nowUtc.subtract(const Duration(days: 14));

      for (final row in rows) {
        final id = row['id']?.toString();
        if (id == null || id.isEmpty) continue;
        final branch = row['branch']?.toString() ?? 'ALL';
        final year = row['year']?.toString() ?? 'ALL';
        final targetUserIdCol = row['target_user_id']?.toString() ?? '';
        if (targetUserIdCol.isNotEmpty && targetUserIdCol != currentUser.id) {
          continue;
        }
        if (branch.startsWith('USER:')) {
          final targetUserId = branch.substring(5).trim();
          if (targetUserId.isNotEmpty && targetUserId != currentUser.id) {
            continue;
          }
        } else if (!_matchesBroadcastAudience(branch: branch, year: year)) {
          continue;
        }
        final title = row['title']?.toString() ?? '';
        if (title.isEmpty) continue;
        final broadcastNotifId = 'notif_admin_broadcast_$id';
        if (_dismissedNotificationIds.contains(id) ||
            _dismissedNotificationIds.contains(broadcastNotifId)) {
          continue;
        }

        final createdAt = _parseDate(row['created_at'])?.toUtc() ?? nowUtc;
        final isUpdate = id.startsWith('announcement_update_');

        if (!isUpdate) {
          if (_notificationsCleared && _notificationsClearedAt != null) {
            if (!createdAt.isAfter(_notificationsClearedAt!.toUtc())) {
              continue;
            }
          } else if (createdAt.isBefore(defaultCutoff)) {
            continue;
          }
        }

        final existingIndex = _notifications.indexWhere((n) {
          if (n.id == broadcastNotifId || n.id == id) return true;
          if (isUpdate) {
            final codeMatch = RegExp(r'update_(\d+)').firstMatch(id);
            if (codeMatch != null) {
              final code = codeMatch.group(1)!;
              if (n.id == 'notif_app_update_$code' ||
                  n.id == 'notif_admin_broadcast_announcement_update_$code' ||
                  n.id == 'announcement_update_$code') {
                return true;
              }
            }
          }
          return false;
        });
        if (existingIndex != -1) {
          // Retroactively update category & relatedPostId if stored from older builds
          if (isUpdate &&
              (_notifications[existingIndex].category != NotificationCategory.general ||
                  _notifications[existingIndex].relatedPostId != 'app_update' ||
                  _notifications[existingIndex].id != broadcastNotifId)) {
            _notifications[existingIndex] = _notifications[existingIndex].copyWith(
              id: broadcastNotifId,
              category: NotificationCategory.general,
              relatedPostId: 'app_update',
            );
            changed = true;
          }
          continue;
        }

        final displayTitle = title.startsWith('📢') ||
                title.startsWith('🚀') ||
                title.startsWith('⚠️')
            ? title
            : (isUpdate ? '🚀 $title' : '📢 $title');
        final rawBody = row['body']?.toString() ?? '';
        _notifications.insert(
          0,
          NotificationModel(
            id: broadcastNotifId,
            title: displayTitle,
            body: '$rawBody\n\nBy Admin',
            category: NotificationCategory.general,
            timestamp: createdAt.toLocal(),
            relatedPostId: isUpdate ? 'app_update' : null,
          ),
        );
        changed = true;
      }
      if (changed) {
        _deduplicateNotifications();
        _invalidateDataCaches();
        notifyListeners();
        _scheduleLocalSave();
        unawaited(flushLocalSave());
      }
      return changed;
    } catch (e) {
      debugPrint('StudentHub: _syncAdminBroadcasts failed: $e');
      return false;
    }
  }

  /// Ensures the latest app release from Supabase [app_updates] is present in the notification bell
  /// and never disappears upon pull-to-refresh or background sync.
  Future<bool> _syncAppUpdateNotification(SupabaseClient client) async {
    try {
      final res = await client
          .from('app_updates')
          .select()
          .order('version_code', ascending: false)
          .limit(1)
          .maybeSingle();
      if (res == null) return false;

      final versionCode = int.tryParse(res['version_code']?.toString() ?? '') ?? 0;
      final versionName = res['version_name']?.toString() ?? '';
      if (versionCode <= 0 || versionName.isEmpty) return false;

      final canonicalId = 'notif_admin_broadcast_announcement_update_$versionCode';
      final broadcastId = 'announcement_update_$versionCode';
      final altNotifId = 'notif_app_update_$versionCode';

      if (_dismissedNotificationIds.contains(canonicalId) ||
          _dismissedNotificationIds.contains(broadcastId) ||
          _dismissedNotificationIds.contains(altNotifId)) {
        return false;
      }

      final releaseNotes = res['release_notes']?.toString() ?? 'Bug fixes and performance improvements.';
      final isNewer = versionCode > UpdateService.currentVersionCode;
      // Fixed: Consistently use '🚀 App Update: v$versionName' so title never toggles
      // between update and installed on refreshes.
      final title = '🚀 App Update: v$versionName';
      final body = "What's new:\n$releaseNotes\n\nBy Admin";

      final createdAt = _parseDate(res['created_at']) ?? DateTime.now();

      final notif = NotificationModel(
        id: canonicalId,
        title: title,
        body: body,
        category: NotificationCategory.general,
        timestamp: createdAt,
        relatedPostId: 'app_update',
        isRead: !isNewer,
      );

      final existingIndex = _notifications.indexWhere((n) {
        if (n.id == canonicalId || n.id == broadcastId || n.id == altNotifId) return true;
        if (n.id == 'announcement_update_$versionCode' || n.id == 'notif_app_update_$versionCode') return true;
        if (n.relatedPostId == 'app_update') {
          if (n.id.endsWith('_$versionCode') || n.title.contains('v$versionName')) {
            return true;
          }
        }
        return false;
      });

      if (existingIndex != -1) {
        final existing = _notifications[existingIndex];
        if (existing.id != canonicalId || existing.title != title || existing.body != body) {
          _notifications[existingIndex] = existing.copyWith(
            id: canonicalId,
            title: title,
            body: body,
            category: NotificationCategory.general,
            relatedPostId: 'app_update',
          );
          return true;
        }
        return false;
      } else {
        _notifications.insert(0, notif);
        return true;
      }
    } catch (e) {
      debugPrint('StudentHub: _syncAppUpdateNotification error: $e');
      return false;
    }
  }

  /// Deduplicates notifications in memory and purges any duplicate update notifications
  /// that may have accumulated from previous refreshes or syncs.
  /// Also repairs any notifications that were mistakenly tagged with relatedPostId == 'app_update'.
  bool _deduplicateNotifications() {
    final seenIds = <String>{};
    final seenUpdateVersions = <String>{};
    final toKeep = <NotificationModel>[];

    for (var n in _notifications) {
      if (seenIds.contains(n.id)) continue;

      // Check whether this notification is legitimately an app update notification:
      final idLower = n.id.toLowerCase();
      final titleLower = n.title.toLowerCase();
      final isLegitUpdate = idLower.contains('announcement_update_') ||
          idLower.startsWith('notif_app_update_') ||
          idLower.startsWith('notif_admin_broadcast_announcement_update_') ||
          titleLower.startsWith('🚀 app update') ||
          titleLower.startsWith('app update:') ||
          (n.relatedPostId == 'app_update' &&
              (titleLower.contains('studenthub v') ||
                  titleLower.contains('update available')));

      // Sanitize mistakenly tagged notifications (e.g., admin broadcasts or role alerts):
      if (n.relatedPostId == 'app_update' && !isLegitUpdate) {
        n = n.copyWith(relatedPostId: null);
      }

      if (isLegitUpdate) {
        String? verKey;
        final semverMatch = RegExp(r'v?(\d+\.\d+(?:\.\d+)?)', caseSensitive: false)
            .firstMatch('${n.title} ${n.body}');
        if (semverMatch != null) {
          verKey = semverMatch.group(1);
        } else {
          final codeMatch = RegExp(r'update_(\d+)').firstMatch(n.id);
          if (codeMatch != null) {
            verKey = codeMatch.group(1);
          }
        }

        if (verKey != null && verKey.isNotEmpty) {
          if (seenUpdateVersions.contains(verKey)) {
            // Duplicate notification for this app update version: skip it
            continue;
          }
          seenUpdateVersions.add(verKey);
        }
      }

      seenIds.add(n.id);
      toKeep.add(n);
    }

    // Always keep notifications sorted newest-first so synced posts/events
    // never get buried below older items.
    toKeep.sort((a, b) => b.timestamp.compareTo(a.timestamp));

    if (toKeep.length != _notifications.length) {
      _notifications
        ..clear()
        ..addAll(toKeep);
      return true;
    }
    for (var i = 0; i < toKeep.length; i++) {
      if (toKeep[i].id != _notifications[i].id) {
        _notifications
          ..clear()
          ..addAll(toKeep);
        return true;
      }
    }
    return false;
  }

  /// Manually pulls recent admin broadcasts into the notification bell
  Future<void> syncBroadcasts() async {
    final client = _client;
    if (client == null) return;
    await _syncAdminBroadcasts(client);
  }

  Future<bool> checkBackendReachable() async {
    final client = _client;
    if (client == null) return false;
    final last = _lastReachabilityCheck;
    if (last != null) {
      final age = DateTime.now().difference(last);
      final window =
          _backendReachable ? _reachabilityOnlineWindow : _reachabilityOfflineWindow;
      if (age < window) return _backendReachable;
    }
    var reachable = false;
    try {
      await client
          .from('posts')
          .select('id')
          .limit(1)
          .timeout(const Duration(seconds: 3));
      reachable = true;
    } catch (_) {
      reachable = false;
    }
    _recordReachability(reachable);
    return reachable;
  }

  Future<bool> _syncOwnProfile(SupabaseClient client) async {
    if (isLoggedOut || currentUser.id.isEmpty) return false;
    final currentDeviceId = await LocalStoreService.instance.getDeviceId();
    final rows = await client
        .from('profiles')
        .select('user_id, roles, is_verified, active_device_id, has_password, has_completed_progressive_form, appreciated_by_user_ids, notifications_cleared_at, avatar_url, cancelled_event_ids, hidden_post_ids')
        .eq('user_id', currentUser.id)
        .limit(1)
        .timeout(const Duration(seconds: 12));
    if (rows.isEmpty) {
      // The server has no row for this identity: either a stale seed/phantom
      // stub (never had a server profile — ignore silently, never fabricate),
      // or a real account that was permanently deleted by an admin. Only the
      // latter wipes the device and force-logs-out.
      _syncedDeviceId = currentDeviceId;
      if (_hadServerProfile || _restoredCompletedSession) {
        debugPrint('StudentHub: own profile missing on server — account deleted.');
        await _wipeAccountForDeletion();
      }
      return false;
    }

    final row = rows.first;
    final serverActiveDeviceId = row['active_device_id']?.toString() ?? '';

    // Reconcile server notifications_cleared_at so clean installs don't reload cleared notifs
    if (row['notifications_cleared_at'] != null) {
      final serverCleared = _parseDate(row['notifications_cleared_at'])?.toUtc();
      if (serverCleared != null) {
        final nowUtc = DateTime.now().toUtc();
        final sanitizedCleared = serverCleared.isAfter(nowUtc) ? nowUtc : serverCleared;
        if (_notificationsClearedAt == null || sanitizedCleared.isAfter(_notificationsClearedAt!.toUtc())) {
          _notificationsClearedAt = sanitizedCleared;
          _notificationsCleared = true;
        }
      }
    }

    if (_notificationsCleared && _notificationsClearedAt != null) {
      final cutoff = _notificationsClearedAt!.toUtc();
      final beforeLen = _notifications.length;
      _notifications.removeWhere((n) {
        if (_dismissedNotificationIds.contains(n.id)) return true;
        if (n.relatedPostId != null &&
            n.relatedPostId != 'app_update' &&
            _dismissedNotificationIds.contains(n.relatedPostId)) {
          return true;
        }
        // App update notifications must NEVER be auto-purged on refresh or by cutoff!
        if (n.relatedPostId == 'app_update' || n.id.contains('update')) return false;
        return !n.timestamp.toUtc().isAfter(cutoff);
      });
      if (_notifications.length != beforeLen) {
        _invalidateDataCaches();
        notifyListeners();
        _scheduleLocalSave();
      }
    }

    if (serverActiveDeviceId.isNotEmpty && serverActiveDeviceId != currentDeviceId) {
      if (_syncedDeviceId != null &&
          _syncedDeviceId == currentDeviceId &&
          _kickedForDeviceId != serverActiveDeviceId) {
        unawaited(handleRemoteDeviceKick(serverActiveDeviceId));
        return true;
      } else {
        try {
          await client.from('profiles').update({
            'active_device_id': currentDeviceId,
            'updated_at': DateTime.now().toIso8601String(),
          }).eq('user_id', currentUser.id);
          _syncedDeviceId = currentDeviceId;
          currentUser = currentUser.copyWith(activeDeviceId: currentDeviceId);
        } catch (e) {
          debugPrint('StudentHub: active_device_id update failed: $e');
        }
      }
    } else if (serverActiveDeviceId == currentDeviceId) {
      _syncedDeviceId = currentDeviceId;
    }

    final serverRoles = ((row['roles'] as List?) ?? const [])
        .whereType<String>()
        .map(_roleFromName)
        .toList();
    final serverHasCompleted = row['has_completed_progressive_form'] as bool? ?? currentUser.hasCompletedProgressiveForm;

    final localSet = currentUser.roles.toSet();
    final serverSet = serverRoles.toSet();
    final rolesChanged =
        localSet.length != serverSet.length || !localSet.containsAll(serverSet);

    // Reconcile the authoritative appreciation count from the server (the
    // device-local count can drift when live broadcasts are missed).
    final ownAppreciatedBy =
        ((row['appreciated_by_user_ids'] as List?) ?? const [])
            .whereType<String>()
            .toList();
    final appreciationChanged =
        _profileLikes[currentUser.id] != ownAppreciatedBy.length;
    if (appreciationChanged) {
      _profileLikes[currentUser.id] = ownAppreciatedBy.length;
    }

    final serverAvatar = _sanitizeAvatarUrl(row['avatar_url']?.toString()) ?? '';
    final hasPendingLocalAvatar = currentUser.avatarUrl.startsWith('data:') ||
        _localStore.isLocalRef(currentUser.avatarUrl);
    final avatarChanged = serverAvatar.isNotEmpty &&
        serverAvatar != currentUser.avatarUrl &&
        !hasPendingLocalAvatar;

    final serverCancelled = ((row['cancelled_event_ids'] as List?) ?? const [])
        .whereType<String>()
        .toSet();
    final mergedCancelled = {
      ...currentUser.cancelledEventIds,
      ...serverCancelled,
    };
    final cancelledChanged =
        mergedCancelled.length != currentUser.cancelledEventIds.toSet().length;

    final serverHidden = ((row['hidden_post_ids'] as List?) ?? const [])
        .whereType<String>()
        .toSet();
    final hiddenChanged = serverHidden.length != _hiddenPostIds.length ||
        !_hiddenPostIds.containsAll(serverHidden);
    if (hiddenChanged) {
      _hiddenPostIds
        ..clear()
        ..addAll(serverHidden);
    }

    if (!rolesChanged &&
        serverHasCompleted == currentUser.hasCompletedProgressiveForm &&
        !appreciationChanged &&
        !avatarChanged &&
        !cancelledChanged &&
        !hiddenChanged) {
      return false;
    }

    // The server is the source of truth for granted roles: adopt it wholesale
    // (additions AND removals) so admin grants/revocations land on every
    // device without a re-login. An empty server list means "nothing granted
    // yet", so the local default (Student) survives for fresh profiles.
    final effectiveRoles = _normalizeRoles(
      serverRoles.isEmpty ? currentUser.roles : serverRoles,
    );
    final avatarToSet = (serverAvatar.isNotEmpty && !hasPendingLocalAvatar)
        ? serverAvatar
        : currentUser.avatarUrl;

    if (avatarToSet != currentUser.avatarUrl) {
      clearCachedImage(currentUser.avatarUrl);
      clearCachedImage(avatarToSet);
      _authorAvatarCache[currentUser.id] = avatarToSet;
      for (var i = 0; i < _posts.length; i++) {
        if (_posts[i].authorId == currentUser.id && _posts[i].authorAvatarUrl != avatarToSet) {
          _posts[i] = _posts[i].copyWith(authorAvatarUrl: avatarToSet);
        }
      }
    }

    currentUser = currentUser.copyWith(
      roles: effectiveRoles,
      avatarUrl: avatarToSet,
      isVerified: row['is_verified'] as bool? ?? currentUser.isVerified,
      hasCompletedProgressiveForm: serverHasCompleted,
      cancelledEventIds: mergedCancelled.toList(),
      interests: ((row['interests'] as List?) ?? currentUser.interests)
          .whereType<String>()
          .toList(),
    );
    if (avatarToSet.isNotEmpty) {
      _authorAvatarCache[currentUser.id] = avatarToSet;
    }
    if (currentUser.avatarUrl.isNotEmpty &&
        (currentUser.avatarUrl.startsWith('data:') || _localStore.isLocalRef(currentUser.avatarUrl))) {
      unawaited(_persistProfile());
    }
    if (!effectiveRoles.contains(activeRole)) {
      activeRole = _defaultActiveRoleFor(effectiveRoles);
    }
    _scheduleLocalSave();
    return true;
  }

  Future<void> _persistProfile() async {
    final client = _client;
    if (client == null) return;
    try {
      final oldAvatar = currentUser.avatarUrl;
      final avatar = await _uploadAvatarIfNeeded(client, currentUser.avatarUrl);
      if (avatar != currentUser.avatarUrl) {
        currentUser = currentUser.copyWith(avatarUrl: avatar);
        clearCachedImage(oldAvatar);
      }
      final deviceId = await LocalStoreService.instance.getDeviceId();
      final profilePayload = <String, dynamic>{
        'user_id': currentUser.id,
        'name': currentUser.name,
        'email': currentUser.email,
        'student_or_employee_id': currentUser.studentOrEmployeeId,
        'department': currentUser.department,
        'year': currentUser.year,
        'mobile_number': currentUser.mobileNumber,
        'avatar_url': avatar,
        'active_device_id': deviceId,
        'has_completed_progressive_form': currentUser.hasCompletedProgressiveForm,
        'interests': currentUser.interests,
        'saved_post_ids': currentUser.savedPostIds,
        'registered_event_ids': currentUser.registeredEventIds,
        'congratulated_post_ids': currentUser.congratulatedPostIds,
        'liked_post_ids': currentUser.likedPostIds,
        'is_verified': currentUser.isVerified,
        'updated_at': DateTime.now().toIso8601String(),
      };
      await client.from('profiles').upsert(profilePayload, onConflict: 'user_id');
      _syncedDeviceId = deviceId;

      // Update author_avatar_url on all posts authored by this user in Supabase
      try {
        await client.from('posts').update({
          'author_avatar_url': avatar,
        }).eq('author_id', currentUser.id);
      } catch (_) {}

      // Update authorAvatarUrl on all posts authored by this user locally
      _authorAvatarCache[currentUser.id] = avatar;
      for (var i = 0; i < _posts.length; i++) {
        if (_posts[i].authorId == currentUser.id && _posts[i].authorAvatarUrl != avatar) {
          _posts[i] = _posts[i].copyWith(authorAvatarUrl: avatar);
        }
      }
      clearCachedImage(avatar);
      _invalidateDataCaches();
      notifyListeners();
      _scheduleLocalSave();

      // Broadcast profile update to other active devices in real-time
      try {
        client.channel('public:posts').sendBroadcastMessage(
          event: 'profile_updated',
          payload: {
            'user_id': currentUser.id,
            'user_name': currentUser.name,
            'avatar_url': avatar,
          },
        );
      } catch (_) {}
    } catch (e) {
      debugPrint('StudentHub: profile not persisted: $e');
    }
  }

  Future<String> _uploadAvatarIfNeeded(
    SupabaseClient client,
    String url,
  ) async {
    if (url.isEmpty || (!url.startsWith('data:') && !_localStore.isLocalRef(url))) {
      return url;
    }
    try {
      final bytes = url.startsWith('data:')
          ? await compute(
              _decodeBase64Helper,
              url.substring(url.indexOf(',') + 1),
            )
          : await _localStore.readLocalBlob(url);
      if (bytes == null || bytes.isEmpty) return url;
      final ext = _extFromDataUri(url);
      final stamp = DateTime.now().millisecondsSinceEpoch;
      final path = 'avatars/${currentUser.id}_$stamp.$ext';
      final ok = await _uploadBinaryWithRetry(
        client,
        path,
        bytes,
        ext == 'png' ? 'image/png' : 'image/jpeg',
      );
      if (!ok) return url;
      final publicUrl = client.storage.from('documents').getPublicUrl(path);
      final stamped = '$publicUrl?v=$stamp';
      clearCachedImage(url);
      clearCachedImage(publicUrl);
      clearCachedImage(stamped);
      return stamped;
    } catch (_) {
      return url;
    }
  }

  Future<String?> _uploadAuthorAvatarIfNeeded(String? url, String authorId) async {
    final client = _client;
    if (client == null || url == null || url.isEmpty) return url;
    if (!url.startsWith('data:') && !_localStore.isLocalRef(url)) return url;

    try {
      final bytes = url.startsWith('data:')
          ? await compute(
              _decodeBase64Helper,
              url.substring(url.indexOf(',') + 1),
            )
          : await _localStore.readLocalBlob(url);
      if (bytes == null || bytes.isEmpty) return url;
      final ext = _extFromDataUri(url);
      final stamp = DateTime.now().millisecondsSinceEpoch;
      final path = 'avatars/${authorId}_$stamp.$ext';
      final ok = await _uploadBinaryWithRetry(
        client,
        path,
        bytes,
        ext == 'png' ? 'image/png' : 'image/jpeg',
      );
      if (!ok) return null;
      final publicUrl = client.storage.from('documents').getPublicUrl(path);
      final stamped = '$publicUrl?v=$stamp';
      clearCachedImage(url);
      clearCachedImage(publicUrl);
      clearCachedImage(stamped);
      return stamped;
    } catch (_) {
      return null;
    }
  }

  Map<String, dynamic> _roleRequestRow(RoleRequestModel r) => {
        'id': r.id,
        'user_id': r.userId,
        'user_name': r.userName,
        'user_email': r.userEmail,
        'department': r.department,
        'student_id': r.studentId,
        'requested_role': r.requestedRole.name,
        'reason': r.reason,
        'phone_number': r.phoneNumber,
        'status': r.status.name,
        'admin_notes': r.adminNotes,
        'is_limited_access': r.isLimitedAccess,
        'duration_days': r.durationDays,
        'submitted_at': r.submittedAt.toIso8601String(),
      };

  RoleRequestModel _roleRequestFromRow(Map<String, dynamic> m) =>
      RoleRequestModel(
        id: m['id']?.toString() ?? '',
        userId: m['user_id']?.toString() ?? '',
        userName: m['user_name']?.toString() ?? '',
        userEmail: m['user_email']?.toString() ?? '',
        department: m['department']?.toString() ?? '',
        studentId: m['student_id']?.toString() ?? '',
        requestedRole: _roleFromName(m['requested_role']?.toString() ?? ''),
        reason: m['reason']?.toString() ?? '',
        phoneNumber: m['phone_number']?.toString() ?? '',
        status: RoleRequestStatus.values.firstWhere(
          (s) => s.name == m['status'],
          orElse: () => RoleRequestStatus.pending,
        ),
        submittedAt:
            DateTime.tryParse(m['submitted_at']?.toString() ?? '') ??
            DateTime.now(),
        adminNotes: m['admin_notes'] as String?,
        isLimitedAccess: m['is_limited_access'] as bool? ?? false,
        durationDays: m['duration_days'] as int?,
      );

  Future<bool> _syncRoleRequests(SupabaseClient client) async {
    final rows = await client
        .from('role_requests')
        .select()
        .order('submitted_at', ascending: false)
        .limit(200)
        .timeout(const Duration(seconds: 10));
    final fetched = rows.map(_roleRequestFromRow).toList();
    if (fetched.isEmpty) {
      // Fresh backend: mirror the seeded requests once.
      for (final r in _roleRequests) {
        await _persistRoleRequest(r);
      }
      return false;
    }

    final remoteById = {for (final r in fetched) r.id: r};
    var changed = false;

    // Local-only requests (submitted offline) get pushed upstream.
    final localOnly = _roleRequests
        .where((r) => !remoteById.containsKey(r.id))
        .toList();
    for (final r in localOnly) {
      await _persistRoleRequest(r);
      changed = true;
    }

    final merged = <RoleRequestModel>[...localOnly];
    for (final remote in fetched) {
      RoleRequestModel? local;
      for (final l in _roleRequests) {
        if (l.id == remote.id) {
          local = l;
          break;
        }
      }
      // Adopt the server state as the source of truth.
      final effective = local == null
          ? remote
          : local.copyWith(
              status: remote.status,
              adminNotes: remote.adminNotes,
              isLimitedAccess: remote.isLimitedAccess,
              durationDays: remote.durationDays,
            );
      merged.add(effective);

      // A decision reached on another device for MY request: grant/reject
      // locally so the bell + roles update instantly.
      if (remote.userId == currentUser.id &&
          (local == null || local.status != remote.status)) {
        if (remote.status == RoleRequestStatus.approved) {
          if (_grantRoleFromRemote(remote)) {
            changed = true;
            unawaited(
              _pushRoleDecision(
                request: remote,
                status: RoleRequestStatus.approved,
                notes: remote.adminNotes,
              ),
            );
          }
        } else if (remote.status == RoleRequestStatus.rejected &&
            !_notifications.any((n) => n.relatedPostId == remote.id) &&
            !(_notificationsCleared &&
                _notificationsClearedAt != null &&
                remote.submittedAt.isBefore(_notificationsClearedAt!))) {
          final hasNote =
              remote.adminNotes != null && remote.adminNotes!.trim().isNotEmpty;
          _notifications.insert(
            0,
            NotificationModel(
              id: 'notif_${DateTime.now().microsecondsSinceEpoch}_${remote.id}_rev',
              title: 'Role Application Rejected',
              body: hasNote
                  ? 'Your application for ${remote.requestedRole.displayName} was rejected. Reason: ${remote.adminNotes}'
                  : 'Your application for ${remote.requestedRole.displayName} was rejected.',
              category: NotificationCategory.personal,
              timestamp: DateTime.now(),
              relatedPostId: remote.id,
            ),
          );
          changed = true;
          unawaited(
            _pushRoleDecision(
              request: remote,
              status: RoleRequestStatus.rejected,
              notes: remote.adminNotes,
            ),
          );
        }
      }
    }

    _roleRequests
      ..clear()
      ..addAll(merged);
    return changed;
  }

  /// Grants a server-approved role to the device user and emits the in-app
  /// "Role Approved" notification. Returns whether anything changed.
  bool _grantRoleFromRemote(RoleRequestModel req) {
    final wasGranted = !currentUser.roles.contains(req.requestedRole);
    if (wasGranted) {
      final updatedRoles = _normalizeRoles(
        List<UserRole>.from(currentUser.roles)..add(req.requestedRole),
      );
      final updatedExpirations = Map<UserRole, DateTime>.from(
        currentUser.roleExpirations,
      );
      if (req.isLimitedAccess && req.expiresAt != null) {
        updatedExpirations[req.requestedRole] = req.expiresAt!;
      }
      currentUser = currentUser.copyWith(
        roles: updatedRoles,
        roleExpirations: updatedExpirations,
      );
      if (!updatedRoles.contains(activeRole)) {
        activeRole = _defaultActiveRoleFor(updatedRoles);
      }
    }
    final alreadyShown = _notifications.any((n) => n.relatedPostId == req.id);
    final clearedBefore =
        _notificationsCleared &&
        _notificationsClearedAt != null &&
        req.submittedAt.isBefore(_notificationsClearedAt!);
    if (alreadyShown || clearedBefore) return wasGranted;
    final hasNote =
        req.adminNotes != null && req.adminNotes!.trim().isNotEmpty;
    _notifications.insert(
      0,
      NotificationModel(
        id: 'notif_${DateTime.now().microsecondsSinceEpoch}_${req.id}_appr',
        title: 'Role Approved! 🎖️',
        body: hasNote
            ? 'Congratulations! Your application for ${req.requestedRole.displayName} was approved. Message: ${req.adminNotes}'
            : req.isLimitedAccess && req.expiresAt != null
                ? 'Congratulations! Your temporary ${req.requestedRole.displayName} access is approved until ${_formatDate(req.expiresAt!)}.'
                : 'Congratulations! Your application for ${req.requestedRole.displayName} was approved.',
        category: NotificationCategory.personal,
        timestamp: DateTime.now(),
        relatedPostId: req.id,
      ),
    );
    _scheduleLocalSave();
    return true;
  }

  /// Upserts a role application to `role_requests` (offline-safe; retried via
  /// the next sync).
  Future<void> _persistRoleRequest(RoleRequestModel req) async {
    final client = _client;
    if (client == null) return;
    try {
      await client
          .from('role_requests')
          .upsert(_roleRequestRow(req), onConflict: 'id');
    } catch (e) {
      debugPrint('StudentHub: role request ${req.id} not persisted: $e');
    }
  }

  /// Server-side review of a role application via the `review-role-request`
  /// edge function (the caller must hold admin in `profiles`). Best-effort:
  /// a failure keeps the local decision and is retried on the next review.
  Future<void> _reviewRoleOnServer({
    required String requestId,
    required RoleRequestStatus status,
    String? notes,
  }) async {
    if (status == RoleRequestStatus.pending) return;
    final client = _client;
    if (client == null) return;
    if (SupabaseConfig.pushSecret.isEmpty) {
      // Server review unavailable without the secret: keep the local decision
      // (it is retried on the next review).
      debugPrint('StudentHub: review-role skipped (no PUSH_SECRET in build).');
      return;
    }
    try {
      final res = await http
          .post(
            Uri.parse(SupabaseConfig.reviewRoleFunctionUrl),
            headers: {
              'Content-Type': 'application/json',
              'X-Push-Secret': SupabaseConfig.pushSecret,
            },
            body: jsonEncode({
              'request_id': requestId,
              'admin_user_id': currentUser.id,
              'status': status.name,
              'notes': notes,
            }),
          )
          .timeout(const Duration(seconds: 8));
      if (res.statusCode >= 200 && res.statusCode < 300) {
        // The applicant (and every device) picks up the decision via sync.
        unawaited(syncNow());
        final req = _roleRequests.where((r) => r.id == requestId).toList();
        if (req.isNotEmpty) {
          _pushRoleDecision(
            request: req.first,
            status: status,
            notes: notes,
          );
        }
      } else {
        debugPrint(
          'StudentHub: role review rejected: ${res.statusCode} ${res.body}',
        );
      }
    } catch (e) {
      debugPrint('StudentHub: role review failed: $e');
    }
  }

  /// OS push to the applicant's device ("Role Approved / Rejected") via the
  /// send-push function, targeted by user id. Best-effort.
  Future<void> _pushRoleDecision({
    required RoleRequestModel request,
    required RoleRequestStatus status,
    String? notes,
  }) async {
    final client = _client;
    if (client == null) return;
    if (SupabaseConfig.pushSecret.isEmpty) return;
    try {
      final deviceId = await LocalStoreService.instance.getDeviceId();
      final approved = status == RoleRequestStatus.approved;
      final roleName = request.requestedRole.displayName;
      final hasNote = notes != null && notes.trim().isNotEmpty;
      final body = approved
          ? hasNote
              ? 'Congratulations! You are now $roleName.\nMessage: $notes'
              : 'Congratulations! You are now $roleName.'
          : hasNote
              ? 'Your application for $roleName was rejected.\nReason: $notes'
              : 'Your application for $roleName was rejected.';
      final res = await http
          .post(
            Uri.parse(SupabaseConfig.pushFunctionUrl),
            headers: {
              'Content-Type': 'application/json',
              'X-Push-Secret': SupabaseConfig.pushSecret,
            },
            body: jsonEncode({
              'type': 'role_update',
              'recipient_user_id': request.userId,
              'device_id': deviceId,
              'title': approved
                  ? '🎖️ Role Approved!'
                  : '⛔ Role Request Rejected',
              'body': body,
              'category': 'announcement',
            }),
          )
          .timeout(const Duration(seconds: 8));
      if (res.statusCode < 200 || res.statusCode >= 300) {
        debugPrint(
          'StudentHub: role push rejected: ${res.statusCode} ${res.body}',
        );
      }
    } catch (e) {
      debugPrint('StudentHub: role push failed: $e');
    }
  }

  PostModel? _postFromRow(Map<String, dynamic> row) {
    if (row['id'] == null) return null;
    final attachments = (row['attachments'] as List? ?? const [])
        .whereType<Map>()
        .map(
          (a) => PostAttachment(
            title: a['title']?.toString() ?? '',
            fileType: a['fileType']?.toString() ?? 'pdf',
            url: a['url']?.toString() ?? '',
            fileSize: a['fileSize']?.toString() ?? '',
          ),
        )
        .toList();
    // `links` and `form` are text columns holding JSON documents, so rows can
    // arrive as raw String (PostgREST) or already-decoded List/Map (local
    // cache) depending on the source.
    List<PostLink> links;
    final linksRaw = row['links'];
    if (linksRaw is List) {
      links = linksRaw
          .whereType<Map>()
          .map((l) => PostLink.fromJson(l.cast<String, dynamic>()))
          .toList();
    } else if (linksRaw is String && linksRaw.trim().isNotEmpty) {
      try {
        links = (jsonDecode(linksRaw) as List? ?? const [])
            .whereType<Map>()
            .map((l) => PostLink.fromJson(l.cast<String, dynamic>()))
            .toList();
      } catch (_) {
        links = const [];
      }
    } else {
      links = const [];
    }
    FormDefinition? form;
    final formRaw = row['form'];
    if (formRaw is Map) {
      final f = FormDefinition.fromJson(formRaw.cast<String, dynamic>());
      if (f != null && f.title.trim().isNotEmpty && f.fields.isNotEmpty) form = f;
    } else if (formRaw is String && formRaw.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(formRaw);
        if (decoded is Map) {
          final f = FormDefinition.fromJson(decoded.cast<String, dynamic>());
          if (f != null && f.title.trim().isNotEmpty && f.fields.isNotEmpty) form = f;
        }
      } catch (_) {
        form = null;
      }
    }
    final authorId = row['author_id']?.toString() ?? '';
    final authorAvatar = _sanitizeAvatarUrl(
      (row['author_avatar_url'] as String?)?.isNotEmpty == true
          ? (row['author_avatar_url'] as String)
          : _resolveAuthorAvatar(
              authorId,
              row['author_name']?.toString(),
            ),
    );
    if (authorId.isNotEmpty && authorAvatar != null && authorAvatar.isNotEmpty) {
      _authorAvatarCache[authorId] = authorAvatar;
    }

    return PostModel(
      id: row['id']!.toString(),
      title: row['title']?.toString() ?? '',
      description: row['description']?.toString() ?? '',
      category: PostCategory.values.firstWhere(
        (c) => c.name == row['category'],
        orElse: () => PostCategory.announcement,
      ),
      department: row['department']?.toString() ?? '',
      targetYear: (row['target_year'] == 'ALL') ? 'All' : row['target_year'] as String?,
      authorName: row['author_name']?.toString() ?? '',
      authorRole: UserRole.values.firstWhere(
        (r) => r.name == row['author_role'],
        orElse: () => UserRole.student,
      ),
      authorId: authorId,
      authorAvatarUrl: authorAvatar,
      timestamp: _parseDate(row['created_at']) ?? DateTime.now(),
      repostedAt: _parseDate(row['reposted_at']),
      imageUrl: (row['image_url'] is String && (row['image_url'] as String).trim().isNotEmpty)
          ? (row['image_url'] as String).trim()
          : null,
      originalImageUrl: (row['original_image_url'] is String &&
              (row['original_image_url'] as String).trim().isNotEmpty)
          ? (row['original_image_url'] as String).trim()
          : null,
      imageUrls: ((row['image_urls'] as List?) ?? const []).cast<String>(),
      attachments: attachments,
      links: links,
      form: form,
      isUrgent: row['is_urgent'] as bool? ?? false,
      isPinned: row['is_pinned'] as bool? ?? false,
      saveCount: row['save_count'] as int? ?? 0,
      congratulateCount: row['congratulate_count'] as int? ?? 0,
      likeCount: row['like_count'] as int? ?? 0,
      viewCount: row['view_count'] as int? ?? 0,
      notifiedLikeMilestone: row['notified_like_milestone'] as int? ?? 0,
      notifiedSaveMilestone: row['notified_save_milestone'] as int? ?? 0,
      congratulatedUserIds: ((row['congratulated_user_ids'] as List?) ??
              const [])
          .cast<String>(),
      likedUserIds: ((row['liked_user_ids'] as List?) ?? const []).cast<
          String>(),
      savedUserIds: ((row['saved_user_ids'] as List?) ?? const []).cast<
          String>(),
      viewedUserIds: ((row['viewed_user_ids'] as List?) ?? const []).cast<
          String>(),
      venue: row['venue'] as String?,
      eventDate: _parseDate(row['event_date']),
      registrationDeadline: _parseDate(row['registration_deadline']),
      maxParticipants: row['max_participants'] as int?,
      registeredUserIds: ((row['registered_user_ids'] as List?) ?? const [])
          .cast<String>(),
    );
  }

  String? _resolveAuthorAvatar(String? authorId, String? authorName) {
    if (authorId == null && authorName == null) return null;
    if (authorId == currentUser.id ||
        (authorName != null &&
            authorName.trim().isNotEmpty &&
            authorName.trim().toLowerCase() == currentUser.name.trim().toLowerCase())) {
      return _sanitizeAvatarUrl(currentUser.avatarUrl);
    }
    if (authorId != null && _authorAvatarCache.containsKey(authorId)) {
      final cached = _sanitizeAvatarUrl(_authorAvatarCache[authorId]);
      if (cached != null && cached.isNotEmpty) return cached;
    }
    if (authorName != null && authorName.trim().isNotEmpty) {
      for (final entry in _authorAvatarCache.entries) {
        if (authorName.toLowerCase().contains(entry.key.toLowerCase()) ||
            entry.key.toLowerCase().contains(authorName.toLowerCase())) {
          final cached = _sanitizeAvatarUrl(entry.value);
          if (cached != null && cached.isNotEmpty) return cached;
        }
      }
    }
    if (authorId != null && _knownProfiles.containsKey(authorId)) {
      final profileAvatar = _sanitizeAvatarUrl(_knownProfiles[authorId]?.avatarUrl);
      if (profileAvatar != null && profileAvatar.isNotEmpty) return profileAvatar;
    }
    for (final p in _posts) {
      if ((authorId != null && p.authorId == authorId) ||
          (authorName != null && p.authorName.toLowerCase() == authorName.toLowerCase())) {
        final sanitized = _sanitizeAvatarUrl(p.authorAvatarUrl);
        if (sanitized != null && sanitized.isNotEmpty) {
          return sanitized;
        }
      }
    }
    return null;
  }

  Map<String, dynamic> _rowFromPost(PostModel p) {
    // Device-only sources (picked photos, `data:` URIs, `local://` file refs)
    // must NEVER reach the server row: other devices cannot resolve them and
    // would render grey boxes. If an upload failed and the source is still
    // device-only, the row stores a neutral placeholder instead.
    const placeholder = _fallbackImageUrl;

    String? cleanUrl(String? url) {
      if (url == null || url.isEmpty) return null;
      if (url.startsWith('data:') ||
          url.startsWith(LocalStoreService.localPrefix)) {
        return null;
      }
      return url.trim();
    }

    String cleanAttachmentUrl(String url) {
      if (url.startsWith('data:') ||
          url.startsWith(LocalStoreService.localPrefix)) {
        return '';
      }
      return url;
    }

    final cleanGallery = p.imageUrls
        .map(
          (u) => u.startsWith('data:') ||
                  u.startsWith(LocalStoreService.localPrefix)
              ? placeholder
              : u,
        )
        .toList();

    return {
      'id': p.id,
      'title': p.title,
      'description': p.description,
      'category': p.category.name,
      'department': p.department,
      'target_year': p.targetYear ?? 'All',
      'author_name': p.authorName,
      'author_role': p.authorRole.name,
      'author_id': p.authorId,
      'author_avatar_url': cleanUrl(p.authorAvatarUrl) ?? '',
      'image_url': cleanUrl(p.imageUrl),
      'original_image_url': cleanUrl(p.originalImageUrl),
      'image_urls': cleanGallery,
      'is_urgent': p.isUrgent,
      'is_pinned': p.isPinned,
      'save_count': p.saveCount,
      'congratulate_count': p.congratulateCount,
      'like_count': p.likeCount,
      'view_count': p.viewCount,
      'notified_like_milestone': p.notifiedLikeMilestone,
      'notified_save_milestone': p.notifiedSaveMilestone,
      'congratulated_user_ids': p.congratulatedUserIds,
      'liked_user_ids': p.likedUserIds,
      'saved_user_ids': p.savedUserIds,
      'viewed_user_ids': p.viewedUserIds,
      'venue': p.venue,
      'event_date': p.eventDate?.toIso8601String(),
      'registration_deadline': p.registrationDeadline?.toIso8601String(),
      'max_participants': p.maxParticipants,
      'registered_user_ids': p.registeredUserIds,
      'links': jsonEncode(p.links.map((l) => l.toJson()).toList()),
      'form': jsonEncode(p.form?.toJson() ?? {}),
      'attachments': p.attachments
          .map(
            (a) => {
              'title': a.title,
              'fileType': a.fileType,
              'url': cleanAttachmentUrl(a.url),
              'fileSize': a.fileSize,
            },
          )
          .toList(),
      'created_at': p.timestamp.toUtc().toIso8601String(),
      'reposted_at': p.repostedAt?.toUtc().toIso8601String(),
    };
  }

  DateTime? _parseDate(dynamic value) {
    if (value is String && value.isNotEmpty) {
      final parsed = DateTime.tryParse(value);
      return parsed?.toUtc();
    }
    if (value is DateTime) return value.toUtc();
    return null;
  }

  /// Pushes a post to Postgres in the background, uploading any base64 PDF
  /// attachments (and post images) to Supabase Storage first. Device-only posts
  /// (created offline) are permanently exempt: they never reach the server.
  Future<void> _persistPost(PostModel post) async {
    if (_deviceOnlyPostIds.contains(post.id)) {
      _scheduleLocalSave();
      return;
    }
    final client = _client;
    if (client == null) {
      _scheduleLocalSave();
      return;
    }
    try {
      var stored = post;
      var changed = false;

      // Upload attachments, cover, gallery, and author avatar images in parallel
      final attachmentFuture = Future.wait(
        post.attachments.map(_uploadAttachmentIfNeeded),
      );
      final coverFuture = _uploadSinglePostImage(
        client,
        post.id,
        post.imageUrl,
        'cover',
      );
      final originalFuture = _uploadSinglePostImage(
        client,
        post.id,
        post.originalImageUrl,
        'original',
      );
      final galleryFuture = _uploadGalleryImagesIfNeeded(post);
      final avatarFuture = _uploadAuthorAvatarIfNeeded(post.authorAvatarUrl, post.authorId);
      final results = await Future.wait<Object?>(
        [attachmentFuture, coverFuture, originalFuture, galleryFuture, avatarFuture],
      );
      final attachments = List<PostAttachment>.from(
        results[0] as List<PostAttachment>,
      );
      final resolvedCover = results[1] as String?;
      final resolvedOriginal = results[2] as String?;
      final resolvedGallery = results[3] as PostModel;
      final resolvedAvatar = results[4] as String?;
      for (var i = 0; i < attachments.length; i++) {
        if (attachments[i].url != post.attachments[i].url) changed = true;
      }
      if (resolvedCover != post.imageUrl) changed = true;
      if (resolvedOriginal != post.originalImageUrl) changed = true;
      if (resolvedGallery.imageUrls != post.imageUrls) changed = true;
      if (resolvedAvatar != null && resolvedAvatar != post.authorAvatarUrl) {
        changed = true;
      }
      if (changed) {
        stored = post.copyWith(
          attachments: attachments,
          imageUrl: resolvedCover,
          originalImageUrl: resolvedOriginal,
          imageUrls: resolvedGallery.imageUrls,
          authorAvatarUrl: resolvedAvatar ?? post.authorAvatarUrl,
        );
      }
      final row = _rowFromPost(stored);
      try {
        await client.from('posts').upsert(row, onConflict: 'id');
      } on PostgrestException catch (e) {
        final msg = e.message.toLowerCase();
        if (msg.contains('view_count') ||
            msg.contains('viewed_user_ids') ||
            msg.contains('original_image_url')) {
          final fallbackRow = Map<String, dynamic>.from(row);
          if (msg.contains('view_count') || msg.contains('viewed_user_ids')) {
            fallbackRow
              ..remove('view_count')
              ..remove('viewed_user_ids');
          }
          if (msg.contains('original_image_url')) {
            fallbackRow.remove('original_image_url');
          }
          await client.from('posts').upsert(fallbackRow, onConflict: 'id');
        } else {
          rethrow;
        }
      }
      try {
        client.channel('public:posts').sendBroadcastMessage(
          event: 'post_sync',
          payload: {'record': row},
        );
      } catch (_) {}
      final idx = _posts.indexWhere((p) => p.id == post.id);
      if (idx != -1) {
        _posts[idx] = stored;
      } else {
        _posts.insert(0, stored);
      }
      _serverKnownIds.add(post.id);
      if (_hasDeviceOnlySources(stored)) _scheduleRepersist(stored);
    } catch (e) {
      debugPrint('StudentHub: post ${post.id} persistence failed: $e');
      if (!_posts.any((p) => p.id == post.id)) {
        _posts.insert(0, post);
      }
      _scheduleLocalSave();
    } finally {
      _publishingPostTitles.remove(post.id);
      _invalidateDataCaches();
      notifyListeners();
    }
  }
  /// Uploads a single post image ([url], data URI or local ref) to Supabase
  /// Storage under `posts/<postId>_<suffix>.<ext>` and returns the public URL.
  Future<String?> _uploadSinglePostImage(
    SupabaseClient client,
    String postId,
    String? url,
    String suffix,
  ) async {
    if (url == null || url.isEmpty) return url;
    if (!url.startsWith('data:') && !_localStore.isLocalRef(url)) return url;

    try {
      final bytes = url.startsWith('data:')
          ? await compute(
              _decodeBase64Helper,
              url.substring(url.indexOf(',') + 1),
            )
          : await _localStore.readLocalBlob(url);
      if (bytes == null || bytes.isEmpty) return url;

      final ext = _extFromDataUri(url);
      final path = 'posts/${postId}_$suffix.$ext';
      if (!await _uploadBinaryWithRetry(
        client,
        path,
        bytes,
        ext == 'png' ? 'image/png' : 'image/jpeg',
      )) {
        return null;
      }

      // Cache-busting query: re-uploading an edited cover keeps the same
      // storage path, so a `?v=` stamp forces every device to reload the new
      // bytes instead of the stale cached frame.
      final publicUrl = client.storage.from('documents').getPublicUrl(path);
      final stamped = '$publicUrl?v=${DateTime.now().millisecondsSinceEpoch}';
      clearCachedImage(url);
      clearCachedImage(publicUrl);
      return stamped;
    } catch (_) {
      return null;
    }
  }

  /// Uploads every gallery image (data URI or local file ref) to Supabase
  /// Storage as `posts/<id>_gallery_<index>.<ext>` and returns the post with
  /// all public URLs. Remote/empty images are left untouched. Uploads run in
  /// parallel waves (with per-image retries) so a full gallery reaches the
  /// server in ~1s like any other social app, instead of one sequential
  /// round-trip per photo. An image that still fails is dropped so unsynced
  /// local device blobs are never displayed on the feed.
  Future<PostModel> _uploadGalleryImagesIfNeeded(PostModel post) async {
    final client = _client;
    if (client == null || post.imageUrls.isEmpty) return post;

    final uploaded = List<String>.from(post.imageUrls);
    final stamp = DateTime.now().millisecondsSinceEpoch;

    // (index, bytes, ext) triples for every image that needs a real upload.
    final pending = <(int, Uint8List, String)>[];
    for (var i = 0; i < post.imageUrls.length; i++) {
      final url = post.imageUrls[i];
      if (url.isEmpty) continue;
      if (!url.startsWith('data:') && !_localStore.isLocalRef(url)) continue;
      try {
        final bytes = url.startsWith('data:')
            ? await compute(
                _decodeBase64Helper,
                url.substring(url.indexOf(',') + 1),
              )
            : await _localStore.readLocalBlob(url);
        if (bytes == null || bytes.isEmpty) continue;
        pending.add((i, bytes, _extFromDataUri(url)));
      } catch (_) {
        // Drop failed local blob
      }
    }
    if (pending.isEmpty) {
      final validRemoteOnly = post.imageUrls
          .where((u) => !u.startsWith('data:') && !_localStore.isLocalRef(u))
          .toList();
      return post.copyWith(imageUrls: validRemoteOnly);
    }

    // Upload up to 3 images concurrently; Supabase handles parallel uploads
    // well and this keeps memory spikes bounded on lower-end devices.
    const waveSize = 3;
    for (var start = 0; start < pending.length; start += waveSize) {
      final wave = pending.skip(start).take(waveSize).toList();
      final results = await Future.wait(
        wave.map((item) async {
          final (i, bytes, ext) = item;
          final path = 'posts/${post.id}_gallery_$i.$ext';
          final ok = await _uploadBinaryWithRetry(
            client,
            path,
            bytes,
            ext == 'png' ? 'image/png' : 'image/jpeg',
          );
          return (i, path, ok);
        }),
      );
      for (final (i, path, ok) in results) {
        if (!ok) continue;
        final publicUrl =
            client.storage.from('documents').getPublicUrl(path);
        clearCachedImage(uploaded[i]);
        uploaded[i] = '$publicUrl?v=$stamp';
      }
    }
    final validSyncedGallery = uploaded
        .where((u) => !u.startsWith('data:') && !_localStore.isLocalRef(u))
        .toList();
    return post.copyWith(imageUrls: validSyncedGallery);
  }

  /// Uploads [bytes] to Supabase Storage at [path], retrying transient
  /// failures with a short backoff. Returns whether the upload succeeded.
  Future<bool> _uploadBinaryWithRetry(
    SupabaseClient client,
    String path,
    Uint8List bytes,
    String contentType, {
    int attempts = 3,
  }) async {
    Object? lastError;
    for (var attempt = 0; attempt < attempts; attempt++) {
      try {
        await client.storage.from('documents').uploadBinary(
              path,
              bytes,
              fileOptions: FileOptions(
                contentType: contentType,
                upsert: true,
              ),
            );
        return true;
      } catch (e) {
        lastError = e;
        final errStr = e.toString().toLowerCase();
        // If the server rejects due to storage RLS policies (403 Unauthorized), fail fast
        if (errStr.contains('403') ||
            errStr.contains('row-level security') ||
            errStr.contains('unauthorized')) {
          break;
        }
        if (attempt < attempts - 1) {
          await Future.delayed(Duration(milliseconds: 300 * (attempt + 1)));
        }
      }
    }
    debugPrint('StudentHub: storage upload skipped/unauthorized for $path: $lastError');
    return false;
  }

  Future<PostAttachment> _uploadAttachmentIfNeeded(PostAttachment att) async {
    final client = _client;
    final url = att.url;
    if (client == null) return att;
    if (!url.startsWith('data:') && !_localStore.isLocalRef(url)) return att;
    try {
      final bytes = url.startsWith('data:')
          ? await compute(
              _decodeBase64Helper,
              url.substring(url.indexOf(',') + 1),
            )
          : await _localStore.readLocalBlob(url);
      if (bytes == null || bytes.isEmpty) return att;
      final safeName = att.title.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
      final path = 'docs/${DateTime.now().millisecondsSinceEpoch}_$safeName';
      final ok = await _uploadBinaryWithRetry(
        client,
        path,
        bytes,
        'application/pdf',
        attempts: 3,
      );
      if (!ok) return att;
      final publicUrl = client.storage.from('documents').getPublicUrl(path);
      return PostAttachment(
        title: att.title,
        fileType: att.fileType,
        url: publicUrl,
        fileSize: att.fileSize,
      );
    } catch (_) {
      return att;
    }
  }

  /// True when [p] still carries device-only image/attachment sources (data
  /// URIs or `local://` refs) after an upload attempt — i.e. the row needs a
  /// backfill upload later.
  bool _hasDeviceOnlySources(PostModel p) {
    for (final src in [p.imageUrl, p.originalImageUrl]) {
      if (src != null &&
          src.isNotEmpty &&
          (src.startsWith('data:') || _localStore.isLocalRef(src))) {
        return true;
      }
    }
    for (final u in p.imageUrls) {
      if (u.startsWith('data:') || _localStore.isLocalRef(u)) return true;
    }
    for (final a in p.attachments) {
      if (a.url.startsWith('data:') || _localStore.isLocalRef(a.url)) {
        return true;
      }
    }
    return false;
  }

  /// True when [p] carries at least one real, other-device-resolvable image or
  /// attachment URL (not a device-only source and not the neutral fallback).
  bool _hasUsableRemoteSource(PostModel p) {
    bool usable(String url) {
      if (url.isEmpty) return false;
      if (url.startsWith('data:') || _localStore.isLocalRef(url)) return false;
      if (url == _fallbackImageUrl) return false;
      return true;
    }

    for (final src in [p.imageUrl, p.originalImageUrl]) {
      if (src != null && src.isNotEmpty && usable(src)) return true;
    }
    for (final u in p.imageUrls) {
      if (usable(u)) return true;
    }
    for (final a in p.attachments) {
      if (usable(a.url)) return true;
    }
    return false;
  }

  final Set<String> _pendingRepersistIds = {};
  Timer? _repersistTimer;

  /// Re-runs [_persistPost] for posts whose images failed to upload earlier,
  /// so the server row gets backfilled with real URLs once the network is
  /// back. Only the author's own device has the local files, so only their
  /// posts are ever re-persisted.
  void _scheduleRepersist(PostModel post) {
    if (post.authorId != currentUser.id) return;
    _pendingRepersistIds.add(post.id);
    _repersistTimer ??= Timer(const Duration(seconds: 25), () {
      _repersistTimer = null;
      final ids = List<String>.from(_pendingRepersistIds);
      _pendingRepersistIds.clear();
      for (final id in ids) {
        final idx = _posts.indexWhere((p) => p.id == id);
        if (idx != -1) _persistPost(_posts[idx]);
      }
    });
  }

  // --- Feed & Priority Logic ---

  bool _showAllYearsFeed = false;

  /// When true, creators/managers (Event Host, Faculty, Admin) see posts from
  /// all academic years. When false (default), feed filters to their selected year.
  bool get showAllYearsFeed => _showAllYearsFeed;

  void setShowAllYearsFeed(bool value) {
    if (_showAllYearsFeed == value) return;
    _showAllYearsFeed = value;
    _invalidateDataCaches();
    notifyListeners();
    _scheduleLocalSave();
    unawaited(flushLocalSave());
  }

  static const Map<String, String> _branchAliases = {
    'agri': 'agricultural engineering',
    'aids': 'artificial intelligence and data science',
    'bsh': 'basic sciences and humanities',
    'civil': 'civil engineering',
    'csd': 'computer science and design',
    'cse': 'computer science and engineering',
    'ee': 'electrical engineering',
    'ece': 'electronics and computer engineering',
    'entc': 'electronics and telecommunication engineering',
    'mech': 'mechanical engineering',
    'mctr': 'mechatronics engineering',
    'ppe': 'plastic and polymer engineering',
  };

  static const Map<String, String> _yearAliases = {
    '1st year': 'first year',
    '2nd year': 'second year',
    '3rd year': 'third year',
    '4th year': 'final year',
  };

  /// Normalizes a department string so minor formatting differences (e.g.
  /// "&" vs "and", extra spaces, or branch codes like "CSE") compare equal.
  static String normalizeDepartment(String dept) {
    final cleaned = dept
        .trim()
        .toLowerCase()
        .replaceAll('&', ' and ')
        .replaceAll(RegExp(r'\s+'), ' ');
    return _branchAliases[cleaned] ?? cleaned;
  }

  static String _normalizeYear(String year) {
    final cleaned = year.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
    return _yearAliases[cleaned] ?? cleaned;
  }

  /// Returns true when [dept] targets all departments rather than a specific one.
  static bool isAllDepartments(String dept) {
    final normalized = dept.trim().toLowerCase();
    return normalized.isEmpty ||
        normalized == 'all' ||
        normalized == 'all departments' ||
        normalized == 'general' ||
        normalized == 'campus';
  }

  static bool _isAllYearsValue(String? year) {
    if (year == null) return true;
    final normalized = year.trim().toLowerCase();
    return normalized.isEmpty ||
        normalized == 'all' ||
        normalized == 'all academic years';
  }

  /// Determines whether [p] is targeted to [userDepartment] (defaults to
  /// [currentUser.department]). Returns true for the author's own posts,
  /// All Departments posts, or exact normalized department matches.
  bool matchesDepartment(PostModel p, [String? userDepartment]) {
    if (p.authorId.isNotEmpty && p.authorId == currentUser.id) {
      return true;
    }
    if (isAllDepartments(p.department)) {
      return true;
    }
    final uDept = userDepartment ?? currentUser.department;
    if (isAllDepartments(uDept)) {
      return true;
    }
    return normalizeDepartment(p.department) == normalizeDepartment(uDept);
  }

  bool _matchesBroadcastAudience({
    required String branch,
    required String year,
  }) {
    final branchOk =
        isAllDepartments(branch) ||
        isAllDepartments(currentUser.department) ||
        normalizeDepartment(branch) ==
            normalizeDepartment(currentUser.department);
    if (!branchOk) return false;

    if (_isAllYearsValue(year)) return true;
    final uYear = currentUser.year.trim().toLowerCase();
    if (uYear.isEmpty ||
        uYear == 'all' ||
        uYear == 'faculty' ||
        uYear == 'n/a') {
      return true;
    }
    return _normalizeYear(year) == _normalizeYear(currentUser.year);
  }

  /// Determines whether a post is targeted to the given user year (or the current
  /// user's year by default). Returns true for null, empty, 'All', 'ALL', exact year matches,
  /// or when the current user is the author or has enabled showAllYearsFeed.
  bool matchesYear(PostModel p, [String? userYear]) {
    // 1. Authors can always see their own posts on their own devices. Matched
    // strictly by user id — name comparison can't be used here (a substring
    // collision like "Aarav" matching "Aarav Gupta" would leak posts).
    if (p.authorId.isNotEmpty && p.authorId == currentUser.id) {
      return true;
    }

    // 2. Creator perspectives (Event Host, Faculty, Admin) see all years if chosen
    final bool isCreator = activeRole == UserRole.eventHost ||
        activeRole == UserRole.faculty ||
        activeRole == UserRole.admin;
    if (isCreator && _showAllYearsFeed) {
      return true;
    }

    final target = p.targetYear;
    if (_isAllYearsValue(target)) {
      return true;
    }
    final uYear = userYear ?? currentUser.year;
    if (uYear.isEmpty ||
        uYear.toLowerCase() == 'all' ||
        uYear.toLowerCase() == 'faculty' ||
        uYear.toLowerCase() == 'n/a') {
      return true;
    }
    return _normalizeYear(target!) == _normalizeYear(uYear);
  }

  List<PostModel> getPersonalizedFeed({
    String? categoryFilter,
    String? searchQuery,
    bool savedOnly = false,
    bool excludeEvents = false,
  }) {
    // Memoized: identical filter inputs at the same data version return the
    // cached result, so rebuilds triggered by unrelated changes (or typing in
    // search bars) don't re-copy/re-sort the feed.
    final key =
        '$savedOnly|$categoryFilter|$searchQuery|$excludeEvents|${currentUser.department}|${currentUser.year}|${activeRole.name}|$_showAllYearsFeed|$_dataVersion';
    final cached = _feedCacheValue;
    if (key == _feedCacheKey && cached != null) return cached;

    List<PostModel> list = _posts
        .where((p) => !_hiddenPostIds.contains(p.id))
        .toList();

    if (excludeEvents) {
      list = list.where((p) => !p.isEvent).toList();
    }

    if (savedOnly) {
      list = list
          .where((p) => currentUser.savedPostIds.contains(p.id))
          .toList();
    }

    // Hard department & year filter step: exclude non-matching posts
    list = list
        .where((p) => matchesDepartment(p) && matchesYear(p))
        .toList();

    if (categoryFilter != null && categoryFilter != 'All') {
      list = list
          .where(
            (p) =>
                p.category.displayName.toLowerCase() ==
                categoryFilter.toLowerCase(),
          )
          .toList();
    }

    if (searchQuery != null && searchQuery.trim().isNotEmpty) {
      final q = searchQuery.toLowerCase();
      list = list
          .where(
            (p) =>
                p.title.toLowerCase().contains(q) ||
                p.description.toLowerCase().contains(q) ||
                p.department.toLowerCase().contains(q) ||
                p.authorName.toLowerCase().contains(q),
          )
          .toList();
    }

    // Pure social-media stack order: newest (or most recently reposted) first.
    list.sort((a, b) => b.feedTimestamp.compareTo(a.feedTimestamp));

    _feedCacheKey = key;
    _feedCacheValue = list;
    return list;
  }

  static const List<int> engagementMilestones = [
    10,
    25,
    50,
    100,
    250,
    500,
    1000,
  ];

  static int? crossedEngagementMilestone(int count, int lastNotified) {
    int? highest;
    for (final m in engagementMilestones) {
      if (count >= m && m > lastNotified) {
        highest = m;
      }
    }
    return highest;
  }

  bool _isOwnPost(PostModel post) {
    return post.authorId == currentUser.id ||
        (post.authorName.trim().isNotEmpty &&
            post.authorName.trim().toLowerCase() ==
                currentUser.name.trim().toLowerCase());
  }

  void addPostMilestoneNotification({
    required String postId,
    required String title,
    required String body,
  }) {
    final post = _posts.where((p) => p.id == postId).toList();
    if (post.isNotEmpty && !_isOwnPost(post.first)) return;
    if (_notifications.any(
      (n) =>
          n.relatedPostId == postId &&
          n.title == title &&
          n.body == body,
    )) {
      return;
    }
    _notifications.insert(
      0,
      NotificationModel(
        id: 'notif_milestone_${DateTime.now().millisecondsSinceEpoch}',
        title: title,
        body: body,
        category: NotificationCategory.personal,
        timestamp: DateTime.now().toUtc(),
        relatedPostId: postId,
      ),
    );
    _invalidateDataCaches();
    notifyListeners();
    _scheduleLocalSave();
    unawaited(flushLocalSave());
  }

  void _notifyPostMilestone(
    PostModel post,
    int milestone, {
    required bool isLike,
  }) {
    if (_isOwnPost(post) || post.authorId.isEmpty) return;

    final type = isLike ? 'post_like_milestone' : 'post_save_milestone';
    final title = isLike ? '🔥 $milestone+ Likes!' : '🔖 $milestone+ Saves!';
    final body = isLike
        ? 'Your post "${post.title}" reached $milestone+ likes!'
        : 'Your post "${post.title}" reached $milestone+ saves!';

    unawaited(
      _pushBroadcast(
        post,
        type: type,
        title: title,
        body: body,
        recipientUserId: post.authorId,
        excludeUserId: currentUser.id,
        skipSenderDevice: false,
      ),
    );

    final client = _client;
    if (client != null) {
      try {
        client.channel('public:posts').sendBroadcastMessage(
          event: 'post_milestone',
          payload: {
            'target_author_id': post.authorId,
            'target_author_name': post.authorName,
            'actor_id': currentUser.id,
            'post_id': post.id,
            'title': title,
            'body': body,
            'milestone': milestone,
            'kind': isLike ? 'like' : 'save',
          },
        );
      } catch (_) {}
    }
  }

  // --- Post Actions ---
  Future<void> hidePost(String postId) async {
    if (_hiddenPostIds.add(postId)) {
      _invalidateDataCaches();
      notifyListeners();
      _scheduleLocalSave();
      _scheduleInteractionProfileSync();
    }
  }

  Future<void> unhidePost(String postId) async {
    if (_hiddenPostIds.remove(postId)) {
      _invalidateDataCaches();
      notifyListeners();
      _scheduleLocalSave();
      _scheduleInteractionProfileSync();
    }
  }

  Future<bool> reportPost(PostModel post, String reason) async {
    try {
      final client = _client;
      if (client == null) return false;
      final id = 'report_${DateTime.now().millisecondsSinceEpoch}_${post.id}';
      final content = post.title.isNotEmpty
          ? (post.description.isNotEmpty
              ? '${post.title}\n\n${post.description}'
              : post.title)
          : post.description;
      if (SupabaseConfig.pushSecret.isEmpty) return false;
      final res = await http
          .post(
            Uri.parse(SupabaseConfig.reportedPostsFunctionUrl),
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer ${SupabaseConfig.anonKey}',
              'apikey': SupabaseConfig.anonKey,
              'X-Push-Secret': SupabaseConfig.pushSecret,
            },
            body: jsonEncode({
              'action': 'submit',
              'id': id,
              'post_id': post.id,
              'post_content': content,
              'author_name': post.authorName,
              'author_id': post.authorId,
              'reporter_name': currentUser.name,
              'reporter_id': currentUser.id,
              'reason': reason,
              'created_at': DateTime.now().toUtc().toIso8601String(),
            }),
          )
          .timeout(const Duration(seconds: 12));
      return res.statusCode == 200;
    } catch (e) {
      debugPrint('StudentHub: reportPost failed: $e');
      return false;
    }
  }

  final Map<String, int> _likeToggleSeq = {};
  final Map<String, int> _saveToggleSeq = {};
  final Map<String, int> _congratToggleSeq = {};
  final Map<String, int> _regToggleSeq = {};
  final Set<String> _inFlightLikePostIds = {};
  final Set<String> _inFlightSavePostIds = {};
  final Set<String> _inFlightCongratPostIds = {};
  final Set<String> _inFlightRegPostIds = {};
  Timer? _interactionProfileSyncTimer;

  /// Reconciles `currentUser`'s `likedPostIds`, `savedPostIds`,
  /// `registeredEventIds`, and `congratulatedPostIds` against the
  /// authoritative per-post user ID lists in `_posts` so state always survives
  /// app restarts, updates, and multi-device logins.
  ///
  /// IDs for posts not currently present in `_posts` are preserved untouched.
  bool _reconcileCurrentUserFromPosts({String? onlyPostId}) {
    final uid = currentUser.id.trim();
    if (uid.isEmpty || _posts.isEmpty) return false;

    final liked = currentUser.likedPostIds.toSet();
    final saved = currentUser.savedPostIds.toSet();
    final registered = currentUser.registeredEventIds.toSet();
    final congratulated = currentUser.congratulatedPostIds.toSet();

    bool changed = false;
    final targets = onlyPostId != null
        ? _posts.where((p) => p.id == onlyPostId)
        : _posts;

    for (final post in targets) {
      if (!_inFlightLikePostIds.contains(post.id)) {
        final serverLiked = post.likedUserIds.contains(uid);
        if (serverLiked && liked.add(post.id)) {
          changed = true;
        } else if (!serverLiked && liked.remove(post.id)) {
          changed = true;
        }
      }
      if (!_inFlightSavePostIds.contains(post.id)) {
        final serverSaved = post.savedUserIds.contains(uid);
        if (serverSaved && saved.add(post.id)) {
          changed = true;
        } else if (!serverSaved && saved.remove(post.id)) {
          changed = true;
        }
      }
      if (post.isEvent && !_inFlightRegPostIds.contains(post.id)) {
        final serverReg = post.registeredUserIds.contains(uid);
        if (serverReg && registered.add(post.id)) {
          changed = true;
        } else if (!serverReg && registered.remove(post.id)) {
          changed = true;
        }
      }
      if (!_inFlightCongratPostIds.contains(post.id)) {
        final serverCongrat = post.congratulatedUserIds.contains(uid);
        if (serverCongrat && congratulated.add(post.id)) {
          changed = true;
        } else if (!serverCongrat && congratulated.remove(post.id)) {
          changed = true;
        }
      }
    }

    if (changed) {
      currentUser = currentUser.copyWith(
        likedPostIds: liked.toList(),
        savedPostIds: saved.toList(),
        registeredEventIds: registered.toList(),
        congratulatedPostIds: congratulated.toList(),
      );
    }
    return changed;
  }

  /// Mirrors `currentUser`'s interaction ID lists to `public.profiles` so the
  /// profile row stays in sync with the authoritative `posts.*_user_ids`
  /// arrays. Debounced to collapse rapid taps into one update.
  void _scheduleInteractionProfileSync() {
    _interactionProfileSyncTimer?.cancel();
    _interactionProfileSyncTimer = Timer(
      const Duration(milliseconds: 500),
      () => unawaited(_syncUserInteractionListsToProfile()),
    );
  }

  Future<void> _syncUserInteractionListsToProfile() async {
    final client = _client;
    if (client == null || currentUser.id.isEmpty || isLoggedOut) return;
    try {
      await client.from('profiles').update({
        'saved_post_ids': currentUser.savedPostIds.toSet().toList(),
        'liked_post_ids': currentUser.likedPostIds.toSet().toList(),
        'registered_event_ids': currentUser.registeredEventIds.toSet().toList(),
        'cancelled_event_ids': currentUser.cancelledEventIds.toSet().toList(),
        'congratulated_post_ids':
            currentUser.congratulatedPostIds.toSet().toList(),
        'hidden_post_ids': _hiddenPostIds.toList(),
        'updated_at': DateTime.now().toIso8601String(),
      }).eq('user_id', currentUser.id);
    } catch (e) {
      debugPrint('StudentHub: interaction profile sync failed: $e');
    }
  }

  void toggleSavePost(String postId) {
    final updatedSaved = List<String>.from(currentUser.savedPostIds);
    final postIndex = _posts.indexWhere((p) => p.id == postId);
    final post = postIndex != -1 ? _posts[postIndex] : null;
    final postSaved = List<String>.from(post?.savedUserIds ?? const []);
    final wasSaved =
        updatedSaved.contains(postId) || postSaved.contains(currentUser.id);
    final shouldSave = !wasSaved;
    int? crossedSaveMilestone;

    if (wasSaved) {
      updatedSaved.remove(postId);
      postSaved.remove(currentUser.id);
      if (post != null) {
        _posts[postIndex] = post.copyWith(
          savedUserIds: postSaved,
          saveCount: (post.saveCount > 0 ? post.saveCount - 1 : 0),
        );
      }
    } else {
      if (!updatedSaved.contains(postId)) updatedSaved.add(postId);
      if (!postSaved.contains(currentUser.id)) postSaved.add(currentUser.id);
      if (post != null) {
        final newSaveCount = post.saveCount + 1;
        crossedSaveMilestone = !_isOwnPost(post)
            ? crossedEngagementMilestone(
                newSaveCount,
                post.notifiedSaveMilestone,
              )
            : null;
        _posts[postIndex] = post.copyWith(
          savedUserIds: postSaved,
          saveCount: newSaveCount,
          notifiedSaveMilestone:
              crossedSaveMilestone ?? post.notifiedSaveMilestone,
        );
      }
    }

    currentUser = currentUser.copyWith(savedPostIds: updatedSaved);
    if (postIndex != -1) {
      unawaited(_syncPostSave(postId, shouldSave));
      if (crossedSaveMilestone != null) {
        _notifyPostMilestone(
          _posts[postIndex],
          crossedSaveMilestone,
          isLike: false,
        );
      }
    }
    _invalidateDataCaches();
    notifyListeners();
    _scheduleLocalSave();
    _scheduleInteractionProfileSync();
    unawaited(flushLocalSave());
  }

  Future<void> _syncPostSave(String postId, bool shouldSave) async {
    final client = _client;
    if (client == null || currentUser.id.isEmpty) return;
    final seq = (_saveToggleSeq[postId] ?? 0) + 1;
    _saveToggleSeq[postId] = seq;
    _inFlightSavePostIds.add(postId);
    try {
      final res = await client.rpc(
        'toggle_post_save',
        params: {
          'p_post_id': postId,
          'p_user_id': currentUser.id,
          'p_saved': shouldSave,
        },
      );
      if (_saveToggleSeq[postId] != seq) return;
      final row = res is List && res.isNotEmpty
          ? res.first as Map<String, dynamic>
          : (res is Map<String, dynamic> ? res : null);
      if (row == null) return;
      final idx = _posts.indexWhere((p) => p.id == postId);
      if (idx == -1) return;
      final serverCount = row['save_count'] as int? ?? _posts[idx].saveCount;
      final serverIds = ((row['saved_user_ids'] as List?) ?? const [])
          .whereType<String>()
          .toList();
      _posts[idx] = _posts[idx].copyWith(
        saveCount: serverCount,
        savedUserIds: serverIds,
      );
      _inFlightSavePostIds.remove(postId);
      _reconcileCurrentUserFromPosts(onlyPostId: postId);
      _invalidateDataCaches();
      notifyListeners();
      _scheduleLocalSave();
    } catch (e) {
      debugPrint('StudentHub: _syncPostSave failed: $e');
    } finally {
      if (_saveToggleSeq[postId] == seq) {
        _inFlightSavePostIds.remove(postId);
      }
    }
  }

  void toggleCongratulate(String postId) {
    int index = _posts.indexWhere((p) => p.id == postId);
    if (index == -1) return;

    PostModel post = _posts[index];
    List<String> postCongratulated = List.from(post.congratulatedUserIds);
    List<String> userCongratulated = List.from(
      currentUser.congratulatedPostIds,
    );
    final wasCongratulated = userCongratulated.contains(postId) || postCongratulated.contains(currentUser.id);
    int newCount = post.congratulateCount;

    if (wasCongratulated) {
      postCongratulated.remove(currentUser.id);
      userCongratulated.remove(postId);
      newCount = (newCount > 0 ? newCount - 1 : 0);
    } else {
      if (!postCongratulated.contains(currentUser.id)) {
        postCongratulated.add(currentUser.id);
      }
      if (!userCongratulated.contains(postId)) {
        userCongratulated.add(postId);
      }
      newCount = newCount + 1;

      // Broadcast congratulation to the creator's device only (never self-notify)
      if (post.authorId != currentUser.id &&
          post.authorName.trim().toLowerCase() !=
              currentUser.name.trim().toLowerCase()) {
        final client = _client;
        if (client != null) {
          try {
            client.channel('public:posts').sendBroadcastMessage(
              event: 'post_congratulated',
              payload: {
                'target_author_id': post.authorId,
                'target_author_name': post.authorName,
                'liker_id': currentUser.id,
                'liker_name': currentUser.name,
                'post_id': post.id,
                'post_title': post.title,
              },
            );
          } catch (_) {}
        }
      }
    }

    _posts[index] = post.copyWith(
      congratulatedUserIds: postCongratulated,
      congratulateCount: newCount,
    );
    currentUser = currentUser.copyWith(
      congratulatedPostIds: userCongratulated,
    );
    unawaited(_syncPostCongratulate(postId, !wasCongratulated));
    _invalidateDataCaches();
    notifyListeners();
    _scheduleLocalSave();
    _scheduleInteractionProfileSync();
    unawaited(flushLocalSave());
  }

  Future<void> _syncPostCongratulate(
    String postId,
    bool shouldCongratulate,
  ) async {
    final client = _client;
    if (client == null || currentUser.id.isEmpty) return;
    final seq = (_congratToggleSeq[postId] ?? 0) + 1;
    _congratToggleSeq[postId] = seq;
    _inFlightCongratPostIds.add(postId);
    try {
      final res = await client.rpc(
        'toggle_post_congratulate',
        params: {
          'p_post_id': postId,
          'p_user_id': currentUser.id,
          'p_congratulated': shouldCongratulate,
        },
      );
      if (_congratToggleSeq[postId] != seq) return;
      final row = res is List && res.isNotEmpty
          ? res.first as Map<String, dynamic>
          : (res is Map<String, dynamic> ? res : null);
      if (row == null) return;
      final idx = _posts.indexWhere((p) => p.id == postId);
      if (idx == -1) return;
      final serverCount =
          row['congratulate_count'] as int? ?? _posts[idx].congratulateCount;
      final serverIds = ((row['congratulated_user_ids'] as List?) ?? const [])
          .whereType<String>()
          .toList();
      _posts[idx] = _posts[idx].copyWith(
        congratulateCount: serverCount,
        congratulatedUserIds: serverIds,
      );
      _inFlightCongratPostIds.remove(postId);
      _reconcileCurrentUserFromPosts(onlyPostId: postId);
      _invalidateDataCaches();
      notifyListeners();
      _scheduleLocalSave();
    } catch (e) {
      debugPrint('StudentHub: _syncPostCongratulate failed: $e');
    } finally {
      if (_congratToggleSeq[postId] == seq) {
        _inFlightCongratPostIds.remove(postId);
      }
    }
  }

  Future<void> _syncPostRegistration(
    String postId,
    bool shouldRegister,
  ) async {
    final client = _client;
    if (client == null || currentUser.id.isEmpty) return;
    final seq = (_regToggleSeq[postId] ?? 0) + 1;
    _regToggleSeq[postId] = seq;
    _inFlightRegPostIds.add(postId);
    try {
      final res = await client.rpc(
        'toggle_post_registration',
        params: {
          'p_post_id': postId,
          'p_user_id': currentUser.id,
          'p_registered': shouldRegister,
        },
      );
      if (_regToggleSeq[postId] != seq) return;
      final row = res is List && res.isNotEmpty
          ? res.first as Map<String, dynamic>
          : (res is Map<String, dynamic> ? res : null);
      if (row == null) return;
      final idx = _posts.indexWhere((p) => p.id == postId);
      if (idx == -1) return;
      final serverIds = ((row['registered_user_ids'] as List?) ?? const [])
          .whereType<String>()
          .toList();
      _posts[idx] = _posts[idx].copyWith(registeredUserIds: serverIds);
      _inFlightRegPostIds.remove(postId);
      _reconcileCurrentUserFromPosts(onlyPostId: postId);
      _invalidateDataCaches();
      notifyListeners();
      _scheduleLocalSave();
    } catch (e) {
      debugPrint('StudentHub: _syncPostRegistration failed: $e');
    } finally {
      if (_regToggleSeq[postId] == seq) {
        _inFlightRegPostIds.remove(postId);
      }
    }
  }

  void toggleLikePost(String postId) {
    int index = _posts.indexWhere((p) => p.id == postId);
    if (index == -1) return;

    PostModel post = _posts[index];
    List<String> liked = List.from(post.likedUserIds);
    List<String> userLiked = List.from(currentUser.likedPostIds);
    final wasLiked = userLiked.contains(postId) || liked.contains(currentUser.id);
    int newCount = post.likeCount;

    int? crossedLikeMilestone;

    if (wasLiked) {
      liked.remove(currentUser.id);
      userLiked.remove(postId);
      newCount = (newCount > 0 ? newCount - 1 : 0);
    } else {
      if (!liked.contains(currentUser.id)) {
        liked.add(currentUser.id);
      }
      if (!userLiked.contains(postId)) {
        userLiked.add(postId);
      }
      newCount = newCount + 1;
      unawaited(
        AnalyticsService.instance.logEvent(
          'appreciate_post',
          parameters: {'post_id': postId, 'category': post.category.name},
        ),
      );

      if (!_isOwnPost(post)) {
        crossedLikeMilestone = crossedEngagementMilestone(
          newCount,
          post.notifiedLikeMilestone,
        );
      }
    }

    _posts[index] = post.copyWith(
      likedUserIds: liked,
      likeCount: newCount,
      notifiedLikeMilestone:
          crossedLikeMilestone ?? post.notifiedLikeMilestone,
    );
    currentUser = currentUser.copyWith(likedPostIds: userLiked);
    unawaited(_syncPostLike(postId, !wasLiked));
    if (crossedLikeMilestone != null) {
      _notifyPostMilestone(
        _posts[index],
        crossedLikeMilestone,
        isLike: true,
      );
    }
    _invalidateDataCaches();
    notifyListeners();
    _scheduleLocalSave();
    _scheduleInteractionProfileSync();
    unawaited(flushLocalSave());
  }

  Future<void> _syncPostLike(String postId, bool shouldLike) async {
    final client = _client;
    if (client == null || currentUser.id.isEmpty) return;
    final seq = (_likeToggleSeq[postId] ?? 0) + 1;
    _likeToggleSeq[postId] = seq;
    _inFlightLikePostIds.add(postId);
    try {
      final res = await client.rpc(
        'toggle_post_like',
        params: {
          'p_post_id': postId,
          'p_user_id': currentUser.id,
          'p_liked': shouldLike,
        },
      );
      if (_likeToggleSeq[postId] != seq) return;
      final row = res is List && res.isNotEmpty
          ? res.first as Map<String, dynamic>
          : (res is Map<String, dynamic> ? res : null);
      if (row == null) return;
      final idx = _posts.indexWhere((p) => p.id == postId);
      if (idx == -1) return;
      final serverCount = row['like_count'] as int? ?? _posts[idx].likeCount;
      final serverIds = ((row['liked_user_ids'] as List?) ?? const [])
          .whereType<String>()
          .toList();
      _posts[idx] = _posts[idx].copyWith(
        likeCount: serverCount,
        likedUserIds: serverIds,
      );
      _inFlightLikePostIds.remove(postId);
      _reconcileCurrentUserFromPosts(onlyPostId: postId);
      _invalidateDataCaches();
      notifyListeners();
      _scheduleLocalSave();
    } catch (e) {
      debugPrint('StudentHub: _syncPostLike failed: $e');
    } finally {
      if (_likeToggleSeq[postId] == seq) {
        _inFlightLikePostIds.remove(postId);
      }
    }
  }

  // --- Profile Likes (Creator Appreciations) ---
  int getProfileLikes(String authorId) {
    if (authorId.isEmpty) return 0;
    return _profileLikes[authorId] ?? 0;
  }

  bool isProfileLiked(String authorId) {
    if (authorId.isEmpty) return false;
    return _likedProfileAuthorIds.contains(authorId);
  }

  Future<void> toggleLikeProfile(String authorId, String authorName) async {
    if (authorId.isEmpty) return;
    if (authorId == currentUser.id ||
        (authorName.trim().isNotEmpty &&
            authorName.trim().toLowerCase() ==
                currentUser.name.trim().toLowerCase())) {
      return;
    }
    final isLiked = _likedProfileAuthorIds.contains(authorId);

    // Optimistic local toggle so the UI responds instantly.
    if (isLiked) {
      _likedProfileAuthorIds.remove(authorId);
      _profileLikes[authorId] = math.max(0, (_profileLikes[authorId] ?? 0) - 1);
    } else {
      _likedProfileAuthorIds.add(authorId);
      _profileLikes[authorId] = (_profileLikes[authorId] ?? 0) + 1;
    }
    _invalidateDataCaches();
    notifyListeners();
    _scheduleLocalSave();

    final client = _client;
    if (client == null) return;

    try {
      // Persist on the target profile server-side so every device (including
      // the creator's) converges on the same authoritative count.
      final count = await client.rpc(
        'toggle_profile_appreciation',
        params: {
          'p_target_user_id': authorId,
          'p_liker_user_id': currentUser.id,
        },
      );
      if (count != null) {
        final serverCount = count is num
            ? count.toInt()
            : int.tryParse(count.toString());
        if (serverCount != null) {
          _profileLikes[authorId] = math.max(0, serverCount);
        }
      }

      // Broadcast appreciation to the creator's device for a live notification
      // (best-effort; counts are now reconciled from the server on next sync).
      if (!isLiked && authorId != currentUser.id) {
        try {
          client.channel('public:posts').sendBroadcastMessage(
            event: 'profile_appreciated',
            payload: {
              'target_author_id': authorId,
              'liker_id': currentUser.id,
              'liker_name': currentUser.name,
            },
          );
        } catch (_) {}
      }
      _invalidateDataCaches();
      notifyListeners();
      _scheduleLocalSave();
    } catch (_) {
      // Server unreachable: the optimistic local toggle already applied and
      // the next sync/poll reconciles the count from the server.
    }
  }

  /// Fetches one profile's authoritative appreciation data from the server and
  /// hydrates the local count + "did I appreciate this?" state. Used when a
  /// creator profile is opened so the count is correct even if the live
  /// broadcast was missed (creator offline / app closed at that moment).
  Future<void> refreshProfileLikesFor(String authorId) async {
    final client = _client;
    if (client == null || authorId.isEmpty) return;
    try {
      final rows = await client
          .from('profiles')
          .select('user_id, appreciated_by_user_ids')
          .eq('user_id', authorId)
          .limit(1)
          .timeout(const Duration(seconds: 8));
      if (rows.isEmpty) return;
      final appreciatedBy = ((rows.first['appreciated_by_user_ids'] as List?) ??
              const [])
          .whereType<String>()
          .toList();
      var changed = false;
      if (appreciatedBy.isNotEmpty && _profileLikes[authorId] != appreciatedBy.length) {
        _profileLikes[authorId] = appreciatedBy.length;
        changed = true;
      }
      final meInList = appreciatedBy.contains(currentUser.id);
      if (meInList && !_likedProfileAuthorIds.contains(authorId)) {
        _likedProfileAuthorIds.add(authorId);
        changed = true;
      } else if (!meInList && _likedProfileAuthorIds.contains(authorId) && appreciatedBy.isNotEmpty) {
        _likedProfileAuthorIds.remove(authorId);
        changed = true;
      }
      if (changed) {
        _invalidateDataCaches();
        notifyListeners();
        _scheduleLocalSave();
      }
    } catch (_) {
      // Best-effort: the local state remains and the periodic sync retries.
    }
  }

  /// Searches known creators and user accounts across the campus directory
  /// by name, department, year, employee/student id, email, or role.
  List<UserModel> searchUsers(String query) {
    final clean = query.trim().toLowerCase();
    if (clean.isEmpty) return const [];
    final tokens = clean.split(' ').where((t) => t.isNotEmpty).toList();

    // Pool all known profiles, current user, and distinct authors from posts
    final Map<String, UserModel> pool = Map.from(_knownProfiles);
    pool[currentUser.id] = currentUser;

    for (final p in _posts) {
      final key = p.authorId.isNotEmpty ? p.authorId : p.authorName;
      if (!pool.containsKey(key) && p.authorName.trim().isNotEmpty) {
        pool[key] = UserModel(
          id: p.authorId,
          name: p.authorName,
          email: '',
          studentOrEmployeeId: '',
          department: p.department,
          year: '',
          mobileNumber: '',
          avatarUrl: p.authorAvatarUrl ?? '',
          roles: [p.authorRole],
          savedPostIds: const [],
          registeredEventIds: const [],
          congratulatedPostIds: const [],
          likedPostIds: const [],
          isVerified: true,
        );
      }
    }

    return pool.values.where((u) {
      final trimmedName = u.name.trim();
      if (trimmedName.isEmpty ||
          trimmedName.toUpperCase() == '[DELETED USER]') {
        return false;
      }
      final textToMatch =
          '${u.name} ${u.department} ${u.year} ${u.studentOrEmployeeId} ${u.email} ${u.roles.map((r) => r.displayName).join(" ")}'
              .toLowerCase();
      return tokens.every((token) => textToMatch.contains(token));
    }).toList();
  }

  /// Queries Supabase `public.profiles` directly for public directory matches
  /// across ALL departments, ALL academic years, and ALL roles.
  Future<List<UserModel>> searchProfilesRemote(String query) async {
    final client = _client;
    final clean = query.trim();
    if (client == null || clean.length < 2) return const [];

    // Strip characters that can break PostgREST `.or()` filter syntax.
    final safe = clean.replaceAll(RegExp(r'[,()%]'), ' ').trim();
    if (safe.length < 2) return const [];
    final pattern = '*$safe*';

    try {
      final rows = await client
          .from('profiles')
          .select(
            'user_id, name, department, year, student_or_employee_id, avatar_url, roles, is_verified',
          )
          .or(
            'name.ilike.$pattern,department.ilike.$pattern,year.ilike.$pattern,student_or_employee_id.ilike.$pattern',
          )
          .neq('name', '[DELETED USER]')
          .limit(25)
          .timeout(const Duration(seconds: 8));

      final results = <UserModel>[];
      for (final row in rows) {
        final uid = row['user_id']?.toString() ?? '';
        final name = row['name']?.toString().trim() ?? '';
        if (uid.isEmpty ||
            name.isEmpty ||
            name.toUpperCase() == '[DELETED USER]') {
          continue;
        }
        final avatar = _sanitizeAvatarUrl(row['avatar_url']?.toString()) ?? '';
        if (avatar.isNotEmpty) {
          _authorAvatarCache[uid] = avatar;
        }
        final serverRoles = ((row['roles'] as List?) ?? const [])
            .whereType<String>()
            .map(_roleFromName)
            .toList();
        final user = UserModel(
          id: uid,
          name: name,
          email: '',
          studentOrEmployeeId: row['student_or_employee_id']?.toString() ?? '',
          department: row['department']?.toString() ?? '',
          year: row['year']?.toString() ?? '',
          mobileNumber: '',
          avatarUrl: avatar,
          roles: _normalizeRoles(
            serverRoles.isEmpty ? const [UserRole.student] : serverRoles,
          ),
          savedPostIds: const [],
          registeredEventIds: const [],
          isVerified: row['is_verified'] as bool? ?? true,
        );
        // Preserve any richer local entry (e.g., host mobile number) if present.
        if (!_knownProfiles.containsKey(uid)) {
          _knownProfiles[uid] = user;
        } else {
          final existing = _knownProfiles[uid]!;
          _knownProfiles[uid] = existing.copyWith(
            name: name,
            department: user.department,
            year: user.year,
            studentOrEmployeeId: user.studentOrEmployeeId,
            avatarUrl: avatar.isNotEmpty ? avatar : existing.avatarUrl,
            roles: user.roles,
            isVerified: user.isVerified,
          );
        }
        results.add(_knownProfiles[uid]!);
      }
      return results;
    } catch (e) {
      debugPrint('StudentHub: searchProfilesRemote failed: $e');
      return const [];
    }
  }

  void toggleEventRegistration(String postId) {
    int index = _posts.indexWhere((p) => p.id == postId);
    if (index == -1) return;

    PostModel post = _posts[index];

    // Events with an attached registration form are handled by the form
    // flow (submitForm), never by the raw one-tap toggle.
    if (post.form != null) return;

    // Check if user previously cancelled and is permanently blocked
    if (currentUser.cancelledEventIds.contains(postId)) return;

    List<String> regUsers = List.from(post.registeredUserIds);
    List<String> userRegEvents = List.from(currentUser.registeredEventIds);

    if (regUsers.contains(currentUser.id)) {
      regUsers.removeWhere((id) => id == currentUser.id);
      userRegEvents.removeWhere((id) => id == postId);
      _formSubmissions.removeWhere(
        (s) => s.postId == postId && s.userId == currentUser.id,
      );
      unawaited(_deleteFormSubmission(postId, currentUser.id));
    } else {
      if (!_canRegister(post)) return;
      if (!regUsers.contains(currentUser.id)) {
        regUsers.add(currentUser.id);
      }
      if (!userRegEvents.contains(postId)) {
        userRegEvents.add(postId);
      }

      // Quick (no-form) registration records a submission entry with a
      // profile snapshot, so hosts see attendee data in Registration Stats.
      _formSubmissions.removeWhere(
        (s) => s.postId == postId && s.userId == currentUser.id,
      );
      final quickSubmission = FormSubmission(
        id: 'sub_${postId}_${currentUser.id}',
        postId: postId,
        formId: '',
        userId: currentUser.id,
        name: currentUser.name,
        studentOrEmployeeId: currentUser.studentOrEmployeeId,
        department: currentUser.department,
        year: currentUser.year,
        mobileNumber: currentUser.mobileNumber,
        submittedAt: DateTime.now(),
      );
      _formSubmissions.add(quickSubmission);
      unawaited(_persistFormSubmission(quickSubmission));

      // Add event registration notification
      _notifications.insert(
        0,
        NotificationModel(
          id: 'notif_${DateTime.now().millisecondsSinceEpoch}',
          title: 'Registration Confirmed! 🎉',
          body:
              'You have registered for "${post.title}". Keep an eye on updates.',
          category: NotificationCategory.events,
          timestamp: DateTime.now(),
          relatedPostId: post.id,
        ),
      );

      // Confirmation to the registrant's own devices.
      _pushBroadcast(
        post,
        type: 'registration_confirmed',
        title: '🎉 Registration Confirmed!',
        body: 'You have registered for "${post.title}". Keep an eye on updates.',
        recipientUserId: currentUser.id,
        skipSenderDevice: false,
      );

      // Let only the event host know via push ("X registered for Event").
      _pushBroadcast(
        post,
        type: 'event_registration',
        title: '🎟️ New event registration',
        body: '${currentUser.name} registered for "${post.title}"',
        registrantName: currentUser.name,
        recipientUserId: post.authorId,
      );

      // When the last seat gets taken, tell everyone registration closed.
      final uniqueRegCount = regUsers.toSet().length;
      if (post.maxParticipants != null &&
          uniqueRegCount >= post.maxParticipants!) {
        _pushBroadcast(
          post,
          type: 'registrations_closed',
          title: '⛔ Registrations closed',
          body: 'The event "${post.title}" is now full.',
        );
      }
    }

    final finalRegUsers = regUsers.toSet().toList();
    final isNowRegistered = finalRegUsers.contains(currentUser.id);
    _posts[index] = post.copyWith(registeredUserIds: finalRegUsers);
    currentUser = currentUser.copyWith(registeredEventIds: userRegEvents.toSet().toList());
    unawaited(_syncPostRegistration(postId, isNowRegistered));
    _invalidateDataCaches();
    notifyListeners();
    _scheduleLocalSave();
    _scheduleInteractionProfileSync();
    unawaited(flushLocalSave());
  }

  /// Cancels registration permanently for an event and blocks future re-registration.
  void cancelRegistrationPermanently(String postId) {
    final idx = _posts.indexWhere((p) => p.id == postId);
    if (idx == -1) return;
    final post = _posts[idx];

    final regUsers = List<String>.from(post.registeredUserIds)..removeWhere((id) => id == currentUser.id);
    final userRegEvents = List<String>.from(currentUser.registeredEventIds)..removeWhere((id) => id == postId);
    final cancelledEvents = Set<String>.from(currentUser.cancelledEventIds)..add(postId);

    _formSubmissions.removeWhere(
      (s) => s.postId == postId && s.userId == currentUser.id,
    );
    unawaited(_deleteFormSubmission(postId, currentUser.id));

    _posts[idx] = post.copyWith(registeredUserIds: regUsers.toSet().toList());
    currentUser = currentUser.copyWith(
      registeredEventIds: userRegEvents.toSet().toList(),
      cancelledEventIds: cancelledEvents.toList(),
    );
    unawaited(_syncPostRegistration(postId, false));
    _invalidateDataCaches();
    notifyListeners();
    _scheduleLocalSave();
    _scheduleInteractionProfileSync();
    unawaited(flushLocalSave());
  }

  /// Whether the event/workshop still accepts registrations: not past the
  /// deadline and not full.
  bool _canRegister(PostModel post) {
    final deadline = post.registrationDeadline;
    if (deadline != null && DateTime.now().isAfter(deadline)) return false;
    if (post.maxParticipants != null &&
        post.registeredUserIds.length >= post.maxParticipants!) {
      return false;
    }
    return true;
  }

  /// Human-readable reason a student can no longer register (button helper).
  /// Returns null when registration is still open.
  String? registrationBlockReason(PostModel post) {
    if (post.maxParticipants != null &&
        post.registeredUserIds.length >= post.maxParticipants!) {
      return 'Registrations closed (seats full)';
    }
    final deadline = post.registrationDeadline;
    if (deadline != null && DateTime.now().isAfter(deadline)) {
      return 'Registration closed (deadline passed)';
    }
    return null;
  }

  /// Submits a filled form. For events this *is* the registration: the user is
  /// added to [registeredUserIds] with the same confirmations + host pushes as
  /// the quick toggle. For posts it just records the submission and alerts the
  /// author. Returns false when submission is rejected (duplicate, full,
  /// closed, or offline-host rules).
  Future<bool> submitForm({
    required PostModel post,
    required Map<String, dynamic> answers,
  }) async {
    final isEvent = post.isEvent;
    if (isEvent && currentUser.cancelledEventIds.contains(post.id)) return false;
    if (isEvent && !_canRegister(post)) return false;
    if (isEvent &&
        (post.registeredUserIds.contains(currentUser.id) ||
            currentUser.registeredEventIds.contains(post.id))) {
      // Already registered (quick toggle or a previous form submit): treat the
      // repeat submission as an idempotent success instead of adding the user
      // a second time to registeredUserIds / registeredEventIds.
      return true;
    }
    if (!isEvent && post.form?.allowResubmit == false) {
      final existing = _formSubmissions.any(
        (s) =>
            s.postId == post.id &&
            s.userId == currentUser.id &&
            s.formId == post.form?.id,
      );
      if (existing) return false;
    }

    final submission = FormSubmission(
      id: 'sub_${DateTime.now().microsecondsSinceEpoch}',
      postId: post.id,
      formId: post.form?.id,
      userId: currentUser.id,
      name: currentUser.name,
      studentOrEmployeeId: currentUser.studentOrEmployeeId,
      department: currentUser.department,
      year: currentUser.year,
      mobileNumber: currentUser.mobileNumber,
      answers: answers,
      submittedAt: DateTime.now(),
    );
    _formSubmissions.add(submission);

    if (isEvent) {
      final regUsers = List<String>.from(post.registeredUserIds);
      final userRegEvents = List<String>.from(currentUser.registeredEventIds);
      regUsers.add(currentUser.id);
      if (!userRegEvents.contains(post.id)) {
        userRegEvents.add(post.id);
      }
      // One submission row per event+user (same rule as the quick toggle):
      // drop any previous rows for this event+user, keep the fresh one.
      _formSubmissions.removeWhere(
        (s) =>
            s.postId == post.id &&
            s.userId == currentUser.id &&
            s.id != submission.id,
      );

      _notifications.insert(
        0,
        NotificationModel(
          id: 'notif_${DateTime.now().microsecondsSinceEpoch}',
          title: 'Registration Confirmed! 🎉',
          body:
              'You have registered for "${post.title}". Keep an eye on updates.',
          category: NotificationCategory.events,
          timestamp: DateTime.now(),
          relatedPostId: post.id,
        ),
      );
      _pushBroadcast(
        post,
        type: 'registration_confirmed',
        title: '🎉 Registration Confirmed!',
        body: 'You have registered for "${post.title}". Keep an eye on updates.',
        recipientUserId: currentUser.id,
        skipSenderDevice: false,
      );
      _pushBroadcast(
        post,
        type: 'event_registration',
        title: '🎟️ New event registration',
        body: '${currentUser.name} registered for "${post.title}"',
        registrantName: currentUser.name,
        recipientUserId: post.authorId,
      );
      if (regUsers.length >= (post.maxParticipants ?? regUsers.length + 1)) {
        _pushBroadcast(
          post,
          type: 'registrations_closed',
          title: '⛔ Registrations closed',
          body: 'The event "${post.title}" is now full.',
        );
      }

      final idx = _posts.indexWhere((p) => p.id == post.id);
      if (idx != -1) {
        _posts[idx] = _posts[idx].copyWith(registeredUserIds: regUsers.toSet().toList());
        unawaited(_syncPostRegistration(post.id, true));
      }
      currentUser = currentUser.copyWith(registeredEventIds: userRegEvents.toSet().toList());
    } else {
      _pushBroadcast(
        post,
        type: 'form_submission',
        title: '📝 New form response',
        body: '${currentUser.name} filled "${post.form?.title ?? 'your form'}"',
        registrantName: currentUser.name,
        recipientUserId: post.authorId,
      );
    }

    _invalidateDataCaches();
    notifyListeners();
    _scheduleLocalSave();
    _scheduleInteractionProfileSync();
    unawaited(_persistFormSubmission(submission));
    unawaited(
      AnalyticsService.instance.logEvent(
        'submit_form',
        parameters: {'post_id': post.id, 'is_event': isEvent ? 1 : 0},
      ),
    );
    return true;
  }

  /// Rewrites this user's submission for a post (used when a form allows
  /// resubmission/editing).
  void updateMySubmission({
    required String postId,
    required Map<String, dynamic> answers,
  }) {
    final idx = _formSubmissions.indexWhere(
      (s) => s.postId == postId && s.userId == currentUser.id,
    );
    if (idx == -1) return;
    _formSubmissions[idx] = _formSubmissions[idx].copyWith(answers: answers);
    _invalidateDataCaches();
    notifyListeners();
    _scheduleLocalSave();
    unawaited(_persistFormSubmission(_formSubmissions[idx]));
  }

  /// Withdraws the current user's registration + form submission for an event.
  void withdrawRegistration(String postId) {
    final idx = _posts.indexWhere((p) => p.id == postId);
    if (idx == -1) return;
    final post = _posts[idx];
    final regUsers = List<String>.from(post.registeredUserIds)
      ..remove(currentUser.id);
    final userRegEvents = List<String>.from(currentUser.registeredEventIds)
      ..remove(postId);
    _formSubmissions.removeWhere(
      (s) => s.postId == postId && s.userId == currentUser.id,
    );
    unawaited(_deleteFormSubmission(postId, currentUser.id));
    _posts[idx] = post.copyWith(registeredUserIds: regUsers);
    currentUser = currentUser.copyWith(registeredEventIds: userRegEvents);
    unawaited(_syncPostRegistration(postId, false));
    _invalidateDataCaches();
    notifyListeners();
    _scheduleLocalSave();
    _scheduleInteractionProfileSync();
    unawaited(flushLocalSave());
  }

  /// All submissions for a post, newest first, deduplicated by user ID. For events,
  /// guarantees every user in [registeredUserIds] is included so stats and registrant
  /// lists always display complete attendee data.
  List<FormSubmission> submissionsForPost(String postId) {
    final postList = _posts.where((p) => p.id == postId).toList();
    final post = postList.isNotEmpty ? postList.first : null;

    final list = _formSubmissions
        .where((s) => s.postId == postId)
        .toList()
      ..sort((a, b) => b.submittedAt.compareTo(a.submittedAt));
    final seen = <String>{};
    final deduplicated = <FormSubmission>[];
    for (final sub in list) {
      if (seen.add(sub.userId)) {
        final known = _knownProfiles[sub.userId];
        final enriched = (known != null && (sub.mobileNumber.isEmpty || sub.mobileNumber == 'N/A' || sub.name.startsWith('Registered Student')))
            ? sub.copyWith(
                name: known.name.isNotEmpty ? known.name : sub.name,
                studentOrEmployeeId: known.studentOrEmployeeId.isNotEmpty ? known.studentOrEmployeeId : sub.studentOrEmployeeId,
                department: known.department.isNotEmpty ? known.department : sub.department,
                year: known.year.isNotEmpty ? known.year : sub.year,
                mobileNumber: known.mobileNumber.isNotEmpty ? known.mobileNumber : sub.mobileNumber,
              )
            : sub;
        deduplicated.add(enriched);
      }
    }

    if (post != null && post.isEvent) {
      for (final uid in post.registeredUserIds) {
        if (seen.add(uid)) {
          final isMe = uid == currentUser.id;
          final known = _knownProfiles[uid];
          final name = isMe
              ? currentUser.name
              : (known != null && known.name.isNotEmpty
                  ? known.name
                  : 'Registered Student ($uid)');
          final sid = isMe
              ? currentUser.studentOrEmployeeId
              : (known != null && known.studentOrEmployeeId.isNotEmpty
                  ? known.studentOrEmployeeId
                  : uid);
          final dept = isMe
              ? currentUser.department
              : (known != null && known.department.isNotEmpty
                  ? known.department
                  : post.department);
          final yr = isMe
              ? currentUser.year
              : (known != null && known.year.isNotEmpty
                  ? known.year
                  : 'Student');
          final phone = isMe
              ? currentUser.mobileNumber
              : (known != null && known.mobileNumber.isNotEmpty
                  ? known.mobileNumber
                  : 'N/A');

          deduplicated.add(
            FormSubmission(
              id: 'sub_synced_${postId}_$uid',
              postId: postId,
              userId: uid,
              name: name,
              studentOrEmployeeId: sid,
              department: dept,
              year: yr,
              mobileNumber: phone,
              submittedAt: post.timestamp,
            ),
          );
        }
      }
    }

    return deduplicated;
  }

  /// One-click broadcast (OS push + in-app bell) to everyone registered /
  /// who filled a form for this post. Includes sender and event details.
  Future<void> sendMessageToRegistrants({
    required PostModel post,
    required String title,
    required String body,
  }) async {
    final userIds = <String>{
      ...post.registeredUserIds,
      ..._formSubmissions
          .where((s) => s.postId == post.id)
          .map((s) => s.userId),
    }.where((id) => id.isNotEmpty).toList();

    final authorRole = currentUser.roles.isNotEmpty ? currentUser.roles.first.displayName : 'Host';
    final notifTitle = title.trim().isEmpty
        ? '📢 Update for ${post.title}'
        : '📢 ${title.trim()} - ${post.title}';
    final notifBody = body.trim().isEmpty
        ? 'A new update was sent for "${post.title}".\n(Sent by ${currentUser.name} [$authorRole])'
        : '${body.trim()}\n\n(Sent by ${currentUser.name} [$authorRole] for "${post.title}")';

    for (final uid in userIds) {
      // In-app bell notification entry for every target user
      _notifications.insert(
        0,
        NotificationModel(
          id: 'notif_${DateTime.now().microsecondsSinceEpoch}_${uid.substring(0, math.min(4, uid.length))}',
          title: notifTitle,
          body: notifBody,
          category: post.isEvent
              ? NotificationCategory.events
              : NotificationCategory.general,
          timestamp: DateTime.now(),
          relatedPostId: post.id,
        ),
      );

      // Push notification broadcast if not current user
      if (uid != currentUser.id) {
        _pushBroadcast(
          post,
          type: 'registrant_message',
          title: notifTitle,
          body: notifBody,
          recipientUserId: uid,
        );
      }
    }
    _invalidateDataCaches();
    notifyListeners();
    _scheduleLocalSave();
    unawaited(flushLocalSave());
  }

  /// Best-effort mirror of a form submission row to the backend. Offline or
  /// missing-table failures are ignored; the local record is authoritative.
  Future<void> _persistFormSubmission(FormSubmission s) async {
    final client = _client;
    if (client == null) return;
    if (SupabaseConfig.pushSecret.isEmpty) return;
    try {
      final res = await http
          .post(
            Uri.parse(SupabaseConfig.formSubmissionsFunctionUrl),
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer ${SupabaseConfig.anonKey}',
              'apikey': SupabaseConfig.anonKey,
              'X-Push-Secret': SupabaseConfig.pushSecret,
            },
            body: jsonEncode({
              'action': 'upsert',
              'id': s.id.isEmpty ? 'sub_${s.postId}_${s.userId}' : s.id,
              'post_id': s.postId,
              'form_id': s.formId ?? '',
              'user_id': s.userId,
              'name': s.name,
              'student_or_employee_id': s.studentOrEmployeeId,
              'department': s.department,
              'year': s.year,
              'mobile_number': s.mobileNumber,
              'answers': s.answers,
              'submitted_at': s.submittedAt.toIso8601String(),
            }),
          )
          .timeout(const Duration(seconds: 12));
      if (res.statusCode != 200) {
        debugPrint('StudentHub: submission ${s.id} rejected: ${res.statusCode}');
      }
    } catch (e) {
      debugPrint('StudentHub: submission ${s.id} not persisted: $e');
    }
  }

  /// Removes a form submission row from backend (e.g., when a student unregisters).
  Future<void> _deleteFormSubmission(String postId, String userId) async {
    final client = _client;
    if (client == null || SupabaseConfig.pushSecret.isEmpty) return;
    try {
      await http
          .post(
            Uri.parse(SupabaseConfig.formSubmissionsFunctionUrl),
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer ${SupabaseConfig.anonKey}',
              'apikey': SupabaseConfig.anonKey,
              'X-Push-Secret': SupabaseConfig.pushSecret,
            },
            body: jsonEncode({
              'action': 'delete',
              'post_id': postId,
              'user_id': userId,
            }),
          )
          .timeout(const Duration(seconds: 10));
    } catch (e) {
      debugPrint('StudentHub: submission deletion failed: $e');
    }
  }

  void addPost(PostModel newPost) {
    if (newPost.authorAvatarUrl == null || newPost.authorAvatarUrl!.isEmpty) {
      newPost = newPost.copyWith(authorAvatarUrl: currentUser.avatarUrl);
    }
    _notifications.insert(0, _postNotification(newPost, publishedByMe: true));
    unawaited(
      AnalyticsService.instance.logEvent(
        newPost.isEvent ? 'create_event' : 'create_post',
        parameters: {'category': newPost.category.name},
      ),
    );
    if (_client == null) {
      // No backend reachable at publish time: insert immediately as device-only.
      _posts.insert(0, newPost);
      _deviceOnlyPostIds.add(newPost.id);
      _invalidateDataCaches();
      notifyListeners();
    } else {
      // Show the compact "Publishing..." strip while uploading; the finished
      // post appears in _posts once _persistPost completes.
      _publishingPostTitles[newPost.id] = newPost.title;
      _invalidateDataCaches();
      notifyListeners();
      _persistPost(newPost);
      final isEvent = newPost.isEvent;
      final isGallery = newPost.category == PostCategory.gallery;

      // Everyone else (never the publisher device) sees the "new post" push.
      _pushBroadcast(
        newPost,
        title: isEvent
            ? '🎉 New event posted'
            : isGallery
                ? '📸 New gallery posted'
                : '📢 New announcement posted',
        body: _truncateWords(newPost.title),
        skipSenderDevice: true,
      );
      // Note: Publisher's live confirmation is added only to the in-app
      // notification center above (_postNotification(..., publishedByMe: true)),
      // never dispatched as an OTA/push notification to the publisher.
    }
    _scheduleLocalSave();
    unawaited(flushLocalSave());
  }

  String _truncateWords(String text, {int maxWords = 8}) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return '';
    final words = trimmed.split(RegExp(r'\s+'));
    if (words.length <= maxWords) return trimmed;
    return '${words.take(maxWords).join(' ')}...';
  }

  /// Builds the in-app bell notification for a post. Used for posts this
  /// device published (publishedByMe) and for posts synced from other devices.
  NotificationModel _postNotification(
    PostModel post, {
    bool publishedByMe = false,
  }) {
    final isEvent = post.isEvent;
    final category = isEvent
        ? NotificationCategory.events
        : post.category == PostCategory.urgent
            ? NotificationCategory.academic
            : NotificationCategory.general;
    final shortTitle = _truncateWords(post.title);
    return NotificationModel(
      id: 'notif_${DateTime.now().microsecondsSinceEpoch}_${post.id}',
      title: shortTitle,
      body: '',
      category: category,
      timestamp: post.timestamp,
      relatedPostId: post.id,
    );
  }

  void recordPostView(String postId) {
    final idx = _posts.indexWhere((p) => p.id == postId);
    if (idx == -1) return;
    final post = _posts[idx];
    final uid = currentUser.id.trim();
    if (uid.isEmpty || post.authorId == uid) return;
    if (post.viewedUserIds.contains(uid)) return;

    final updatedIds = List<String>.from(post.viewedUserIds)..add(uid);
    final updatedCount = math.max(post.viewCount + 1, updatedIds.length);
    final updated = post.copyWith(
      viewCount: updatedCount,
      viewedUserIds: updatedIds,
    );
    _posts[idx] = updated;
    notifyListeners();
    unawaited(_syncPostView(postId));
    _scheduleLocalSave();
    unawaited(flushLocalSave());
  }

  Future<void> _syncPostView(String postId) async {
    final client = _client;
    if (client == null || currentUser.id.isEmpty) return;
    try {
      final res = await client.rpc(
        'record_post_view',
        params: {
          'p_post_id': postId,
          'p_user_id': currentUser.id,
        },
      );
      final row = res is List && res.isNotEmpty
          ? res.first as Map<String, dynamic>
          : (res is Map<String, dynamic> ? res : null);
      if (row == null) return;
      final idx = _posts.indexWhere((p) => p.id == postId);
      if (idx == -1) return;
      final serverCount = row['view_count'] as int? ?? _posts[idx].viewCount;
      final serverIds = ((row['viewed_user_ids'] as List?) ?? const [])
          .whereType<String>()
          .toList();
      _posts[idx] = _posts[idx].copyWith(
        viewCount: serverCount,
        viewedUserIds: serverIds,
      );
      _invalidateDataCaches();
      notifyListeners();
      _scheduleLocalSave();
    } catch (e) {
      debugPrint('StudentHub: _syncPostView failed: $e');
    }
  }

  void updatePost(PostModel updatedPost) {
    final idx = _posts.indexWhere((p) => p.id == updatedPost.id);
    if (idx != -1) {
      _posts[idx] = updatedPost;
      _invalidateDataCaches();
      notifyListeners();
      _persistPost(updatedPost);
      _scheduleLocalSave();
    }
  }

  /// Deletes a post from this device AND the server. The server refuses unless
  /// the caller is the post's author, so a user can never delete a post they
  /// did not publish. Returns false when the server delete failed (local state
  /// is rolled back so the feed stays truthful).
  Future<bool> deletePost(String postId) async {
    final index = _posts.indexWhere((p) => p.id == postId);
    if (index == -1) return true;
    final removed = _posts[index];

    var serverDeleted = true;
    final client = _client;
    // Posts that failed to persist are device-only: the server never had them,
    // so there is nothing to delete remotely — skip the (rejected) server call.
    final neverOnServer = _deviceOnlyPostIds.contains(postId);
    if (client != null && !neverOnServer) {
      try {
        final res = await http
            .post(
              Uri.parse(SupabaseConfig.deleteFunctionUrl),
              headers: {
                'Content-Type': 'application/json',
                'X-Push-Secret': SupabaseConfig.pushSecret,
              },
              body: jsonEncode({
                'post_id': postId,
                'author_id': currentUser.id,
                // Admins may moderate any post; the edge function verifies the
                // admin role before falling back to the author-only check.
                if (currentUser.hasRole(UserRole.admin))
                  'admin_user_id': currentUser.id,
              }),
            )
            .timeout(const Duration(seconds: 8));
        serverDeleted = res.statusCode >= 200 && res.statusCode < 300;
        if (!serverDeleted) {
          debugPrint(
            'StudentHub: server delete rejected: ${res.statusCode} ${res.body}',
          );
        }
      } catch (e) {
        debugPrint('StudentHub: server delete failed: $e');
        serverDeleted = false;
      }
    }

    if (!serverDeleted) {
      // Keep the post locally; the next refresh would resurrect it anyway.
      return false;
    }

    _posts.removeWhere((p) => p.id == postId);
    // Remember the deletion: even if this app is killed before the snapshot
    // write, the id can never be re-pushed or resurrected by this device.
    _serverKnownIds.add(postId);
    _deviceOnlyPostIds.remove(postId);
    _localStore.deleteLocalBlob(removed.imageUrl);
    _localStore.deleteLocalBlob(removed.originalImageUrl);
    for (final img in removed.imageUrls) {
      _localStore.deleteLocalBlob(img);
    }
    for (final att in removed.attachments) {
      _localStore.deleteLocalBlob(att.url);
    }
    _invalidateDataCaches();
    notifyListeners();
    _scheduleLocalSave();
    await flushLocalSave();
    return true;
  }

  /// Pulls the latest data from the backend. Network is mandatory: when the
  /// backend cannot be reached this returns false so the caller can prompt the
  /// user instead of showing stale content.
  Future<bool> refreshFeed() async {
    final result = await _syncFromBackend();
    _invalidateDataCaches();
    notifyListeners();
    _scheduleLocalSave();
    return result.success;
  }

  /// Registers this device's FCM token so the backend can broadcast pushes to
  /// it. Best-effort: the token is simply retried on the next launch when the
  /// backend is unreachable.
  Future<void> registerDeviceToken(String token) async {
    final client = _client;
    if (client == null) return;
    try {
      final deviceId = await LocalStoreService.instance.getDeviceId();
      await client.from('device_tokens').upsert({
        'token': token,
        'user_id': currentUser.id,
        'device_id': deviceId,
        'platform': 'android',
        'updated_at': DateTime.now().toIso8601String(),
      }, onConflict: 'token');
    } catch (_) {
      // Backend offline: retried implicitly on next launch/token refresh.
    }
  }

  /// Sends a push via the send-push Edge Function. By default it broadcasts
  /// to every registered device except this one (used for new posts, event
  /// registrations and registration-closed updates). Pass [recipientUserId]
  /// to target only one user's devices (e.g. the event host, or the
  /// registrant's own confirmation), [recipientUserIds] to target a batch of
  /// users (e.g. every registrant of an event), [excludeUserId] to exclude an
  /// entire user's devices (e.g. the publisher), and [skipSenderDevice] =
  /// false to also deliver to this device.
  Future<void> _pushBroadcast(
    PostModel post, {
    String type = 'new_post',
    String? title,
    String? body,
    String? registrantName,
    String? recipientUserId,
    List<String>? recipientUserIds,
    String? excludeUserId,
    bool skipSenderDevice = true,
  }) async {
    final client = _client;
    if (client == null) return;
    if (SupabaseConfig.pushSecret.isEmpty) return;
    try {
      final deviceId = await LocalStoreService.instance.getDeviceId();
      final res = await http
          .post(
            Uri.parse(SupabaseConfig.pushFunctionUrl),
            headers: {
              'Content-Type': 'application/json',
              'X-Push-Secret': SupabaseConfig.pushSecret,
            },
            body: jsonEncode({
              'post_id': post.id,
              'title': title ?? post.title,
              'body': body ?? post.description,
              'category': post.category.name,
              'author_id': post.authorId,
              'device_id': deviceId,
              'type': type,
              'registrant_name': ?registrantName,
              'recipient_user_id': recipientUserId,
              'recipient_user_ids': recipientUserIds,
              'exclude_user_id': excludeUserId,
              'skip_sender_device': skipSenderDevice,
              if (recipientUserId == null &&
                  (recipientUserIds == null || recipientUserIds.isEmpty)) ...{
                'target_branch':
                    isAllDepartments(post.department) ? 'ALL' : post.department,
                'target_year':
                    _isAllYearsValue(post.targetYear) ? 'ALL' : post.targetYear,
              },
            }),
          )
          .timeout(const Duration(seconds: 8));
      if (res.statusCode < 200 || res.statusCode >= 300) {
        debugPrint(
          'StudentHub: push broadcast rejected: ${res.statusCode} ${res.body}',
        );
      }
    } catch (e) {
      // Push is best-effort; a failed broadcast never blocks publishing.
      debugPrint('StudentHub: push broadcast failed: $e');
    }
  }

  /// In-app bell entry for the event host when someone registers for their
  /// event. Called from the push handler so it appears the moment the
  /// registration happens, without waiting for a poll.
  void addHostRegistrationNotification({
    required String postId,
    required String registrantName,
  }) {
    final post = _posts.where((p) => p.id == postId).toList();
    if (post.isEmpty || post.first.authorId != currentUser.id) return;
    final title = '🎟️ New registration';
    final body = '$registrantName registered for "${post.first.title}"';
    if (_notifications.any(
      (n) =>
          n.relatedPostId == postId &&
          n.title == title &&
          n.body == body,
    )) {
      return;
    }
    // Remove any generic count summary card for this event so the host does
    // not get two separate notifications for the same registration.
    _notifications.removeWhere(
      (n) => n.id.startsWith('notif_host_reg_${postId}_'),
    );
    _notifications.insert(
      0,
      NotificationModel(
        id: 'notif_${DateTime.now().microsecondsSinceEpoch}_${postId}_reg',
        title: title,
        body: body,
        category: NotificationCategory.events,
        timestamp: DateTime.now(),
        relatedPostId: postId,
      ),
    );
    _invalidateDataCaches();
    notifyListeners();
    _scheduleLocalSave();
    unawaited(flushLocalSave());
  }

  bool _addHostRegistrationCountNotification(PostModel post) {
    if (post.authorId != currentUser.id || !post.isEvent) return false;
    final count = post.registeredUserIds.length;
    if (count <= 0) return false;
    final notifId = 'notif_host_reg_${post.id}_$count';
    if (_dismissedNotificationIds.contains(notifId) ||
        _notifications.any((n) => n.id == notifId)) {
      return false;
    }
    // If a named registration notification already exists for this event,
    // skip creating a duplicate generic count notification.
    if (_notifications.any(
      (n) => n.relatedPostId == post.id && n.id.endsWith('_${post.id}_reg'),
    )) {
      return false;
    }
    _notifications.removeWhere(
      (n) => n.id.startsWith('notif_host_reg_${post.id}_'),
    );
    final label = count == 1 ? '1 person' : '$count people';
    _notifications.insert(
      0,
      NotificationModel(
        id: notifId,
        title: '🎟️ New event registration',
        body: '$label registered for "${post.title}"',
        category: NotificationCategory.events,
        timestamp: DateTime.now(),
        relatedPostId: post.id,
      ),
    );
    return true;
  }

  Future<void> updateUserProfile({
    required String name,
    required String department,
    required String year,
    String? studentOrEmployeeId,
    String? avatarUrl,
    String? mobileNumber,
  }) async {
    bool hasChanged = currentUser.hasChangedUniqueId;
    String finalId = currentUser.studentOrEmployeeId;

    if (studentOrEmployeeId != null &&
        studentOrEmployeeId.trim().isNotEmpty &&
        studentOrEmployeeId.trim() != currentUser.studentOrEmployeeId) {
      final trimmedId = studentOrEmployeeId.trim();
      final available = await isMitIdAvailable(
        trimmedId,
        excludeUserId: currentUser.id,
      );
      if (!available) {
        throw Exception(
          'MIT ID "$trimmedId" is already registered to another account on the server. Please enter your unique MIT ID.',
        );
      }
      if (!hasChanged) {
        finalId = trimmedId;
        hasChanged = true;
      }
    }

    final prevDepartment = currentUser.department;
    final prevYear = currentUser.year;

    currentUser = currentUser.copyWith(
      name: name.trim(),
      department: department,
      year: year,
      studentOrEmployeeId: finalId,
      hasChangedUniqueId: hasChanged,
      mobileNumber: (mobileNumber != null && mobileNumber.trim().isNotEmpty)
          ? mobileNumber.trim()
          : currentUser.mobileNumber,
      avatarUrl: avatarUrl != null
          ? avatarUrl.trim()
          : currentUser.avatarUrl,
    );

    if (normalizeDepartment(prevDepartment) != normalizeDepartment(department) ||
        _normalizeYear(prevYear) != _normalizeYear(year)) {
      _syncPostNotificationsForAudience();
    }

    _invalidateDataCaches();
    notifyListeners();
    _scheduleLocalSave();
    await _persistProfile();
  }

  /// Brings an author's existing post/event/gallery back to the top of the
  /// chronological feed while preserving its original date, likes, saves, and
  /// registrations — without firing any OS or in-app notifications.
  Future<bool> repostPost(String postId) async {
    final idx = _posts.indexWhere((p) => p.id == postId);
    if (idx == -1) return false;
    final post = _posts[idx];
    if (post.authorId != currentUser.id) return false;

    final now = DateTime.now().toUtc();
    _posts[idx] = post.copyWith(repostedAt: now);
    _posts.sort((a, b) => b.feedTimestamp.compareTo(a.feedTimestamp));
    _invalidateDataCaches();
    notifyListeners();
    _scheduleLocalSave();
    unawaited(flushLocalSave());

    final client = _client;
    if (client != null && !_deviceOnlyPostIds.contains(postId)) {
      try {
        await client
            .from('posts')
            .update({'reposted_at': now.toIso8601String()})
            .eq('id', postId)
            .timeout(const Duration(seconds: 8));
      } catch (e) {
        debugPrint('StudentHub: repostPost remote update failed: $e');
      }
    }
    return true;
  }

  void _syncPostNotificationsForAudience() {
    final postsById = {for (final p in _posts) p.id: p};
    _notifications.removeWhere((n) {
      final pid = n.relatedPostId;
      if (pid == null || pid.isEmpty || pid == 'app_update') return false;
      final post = postsById[pid];
      if (post == null) return false;
      return !matchesDepartment(post) || !matchesYear(post);
    });
    for (final post in _posts) {
      if (_notificationsCleared &&
          _notificationsClearedAt != null &&
          !post.timestamp.toUtc().isAfter(_notificationsClearedAt!.toUtc())) {
        continue;
      }
      if (_dismissedNotificationIds.contains(post.id)) continue;
      if (!matchesDepartment(post) || !matchesYear(post)) continue;
      if (!_notifications.any((n) => n.relatedPostId == post.id)) {
        _notifications.insert(
          0,
          _postNotification(
            post,
            publishedByMe: post.authorId == currentUser.id,
          ),
        );
      }
    }
    _deduplicateNotifications();
  }

  Future<bool> refreshUserProfile() async {
    final client = _client;
    if (client == null) return false;
    try {
      final rows = await client
          .from('profiles')
          .select()
          .eq('user_id', currentUser.id)
          .limit(1);

      if (rows.isNotEmpty) {
        final r = rows.first;
        final serverRoles = ((r['roles'] as List?) ?? const ['student'])
            .whereType<String>()
            .map(_roleFromName)
            .toList();

        final normalizedRoles = _normalizeRoles(serverRoles);

        currentUser = currentUser.copyWith(
          name: (r['name']?.toString() ?? '').isNotEmpty ? r['name'].toString() : currentUser.name,
          roles: normalizedRoles,
          isVerified: r['is_verified'] as bool? ?? currentUser.isVerified,
        );

        if (!currentUser.roles.contains(activeRole)) {
          activeRole = _defaultActiveRoleFor(currentUser.roles);
        }

        _invalidateDataCaches();
        notifyListeners();
        _scheduleLocalSave();
        return true;
      }
    } catch (e) {
      debugPrint('StudentHub: refresh profile error: $e');
    }
    return false;
  }

  // --- Role Request Actions ---
  void submitRoleRequest({
    required UserRole requestedRole,
    required String reason,
    required String phoneNumber,
    bool isLimitedAccess = false,
    int? durationDays,
  }) {
    final newReq = RoleRequestModel(
      id: 'req_${DateTime.now().millisecondsSinceEpoch}',
      userId: currentUser.id,
      userName: currentUser.name,
      userEmail: currentUser.email,
      department: currentUser.department,
      studentId: currentUser.studentOrEmployeeId,
      requestedRole: requestedRole,
      reason: reason,
      phoneNumber: phoneNumber,
      submittedAt: DateTime.now(),
      isLimitedAccess: isLimitedAccess,
      durationDays: durationDays,
    );

    _roleRequests.insert(0, newReq);

    // Add notification for user
    _notifications.insert(
      0,
      NotificationModel(
        id: 'notif_${DateTime.now().millisecondsSinceEpoch}',
        title: 'Role Application Submitted',
        body: isLimitedAccess
            ? (newReq.expiresAt != null
                ? 'Your request for ${requestedRole.displayName} status (temporary, until ${_formatDate(newReq.expiresAt!)}) has been sent to Admin for review.'
                : 'Your request for ${requestedRole.displayName} status (temporary) has been sent to Admin for review.')
            : 'Your request for ${requestedRole.displayName} status has been sent to Admin for review.',
        category: NotificationCategory.personal,
        timestamp: DateTime.now(),
      ),
    );

    _invalidateDataCaches();
    notifyListeners();
    _scheduleLocalSave();
    unawaited(_persistRoleRequest(newReq));
  }

  void updateRoleRequestStatus(
    String requestId,
    RoleRequestStatus status,
    String? notes,
  ) {
    int idx = _roleRequests.indexWhere((r) => r.id == requestId);
    if (idx == -1) return;

    RoleRequestModel req = _roleRequests[idx];
    _roleRequests[idx] = req.copyWith(status: status, adminNotes: notes);

    if (status == RoleRequestStatus.approved) {
      if (req.userId == currentUser.id) {
        final updatedExpirations = Map<UserRole, DateTime>.from(
          currentUser.roleExpirations,
        );
        if (!currentUser.roles.contains(req.requestedRole)) {
          final updatedRoles = _normalizeRoles(
            List<UserRole>.from(currentUser.roles)..add(req.requestedRole),
          );
          if (req.isLimitedAccess && req.expiresAt != null) {
            updatedExpirations[req.requestedRole] = req.expiresAt!;
          }
          currentUser = currentUser.copyWith(
            roles: updatedRoles,
            roleExpirations: updatedExpirations,
          );
          if (!updatedRoles.contains(activeRole)) {
            activeRole = _defaultActiveRoleFor(updatedRoles);
          }
        }
      }
      _notifications.insert(
        0,
        NotificationModel(
          id: 'notif_${DateTime.now().millisecondsSinceEpoch}',
          title: 'Role Approved! 🎖️',
          body: notes != null && notes.trim().isNotEmpty
              ? 'Congratulations! Your application for ${req.requestedRole.displayName} was approved. Message: $notes'
              : req.isLimitedAccess && req.expiresAt != null
                  ? 'Congratulations! Your temporary ${req.requestedRole.displayName} access is approved until ${_formatDate(req.expiresAt!)}.'
                  : 'Congratulations! Your application for ${req.requestedRole.displayName} was approved.',
          category: NotificationCategory.personal,
          timestamp: DateTime.now(),
          relatedPostId: req.id,
        ),
      );
    } else if (status == RoleRequestStatus.rejected) {
      _notifications.insert(
        0,
        NotificationModel(
          id: 'notif_${DateTime.now().millisecondsSinceEpoch}',
          title: 'Role Application Rejected',
          body: notes != null && notes.trim().isNotEmpty
              ? 'Your application for ${req.requestedRole.displayName} was rejected. Reason: $notes'
              : 'Your application for ${req.requestedRole.displayName} was rejected.',
          category: NotificationCategory.personal,
          timestamp: DateTime.now(),
          relatedPostId: req.id,
        ),
      );
    }

    _invalidateDataCaches();
    notifyListeners();
    _scheduleLocalSave();
    unawaited(
      _reviewRoleOnServer(
        requestId: requestId,
        status: status,
        notes: notes,
      ),
    );
  }

  void markNotificationRead(String notifId) {
    int idx = _notifications.indexWhere((n) => n.id == notifId);
    if (idx != -1) {
      _notifications[idx] = _notifications[idx].copyWith(isRead: true);
      _invalidateDataCaches();
      notifyListeners();
      _scheduleLocalSave();
    }
  }

  void markAllNotificationsRead() {
    _notifications = _notifications
        .map((n) => n.copyWith(isRead: true))
        .toList();
    _invalidateDataCaches();
    notifyListeners();
    _scheduleLocalSave();
    unawaited(flushLocalSave());
  }

  void deleteNotification(String notifId) {
    final idx = _notifications.indexWhere((n) => n.id == notifId);
    if (idx != -1) {
      final notif = _notifications[idx];
      _dismissedNotificationIds.add(notif.id);
      if (notif.relatedPostId != null &&
          notif.relatedPostId!.isNotEmpty &&
          notif.relatedPostId != 'app_update') {
        _dismissedNotificationIds.add(notif.relatedPostId!);
      }
      _notifications.removeAt(idx);
      _invalidateDataCaches();
      notifyListeners();
      _scheduleLocalSave();
    }
  }

  void clearAllNotifications() {
    _notificationsCleared = true;
    final nowUtc = DateTime.now().toUtc();
    _notificationsClearedAt = nowUtc;
    for (final n in _notifications) {
      _dismissedNotificationIds.add(n.id);
      if (n.relatedPostId != null &&
          n.relatedPostId!.isNotEmpty &&
          n.relatedPostId != 'app_update') {
        _dismissedNotificationIds.add(n.relatedPostId!);
      }
    }
    _notifications.clear();
    _invalidateDataCaches();
    notifyListeners();
    _scheduleLocalSave();

    // Persist clear-all state to Supabase profile so clean installs don't reload cleared notifs
    final client = _client;
    if (client != null && currentUser.id.isNotEmpty) {
      unawaited(
        client
            .from('profiles')
            .update({'notifications_cleared_at': nowUtc.toIso8601String()})
            .eq('user_id', currentUser.id)
            .catchError((_) {}),
      );
    }
  }

  void checkForExpiredRoles() {
    final expirations = currentUser.roleExpirations;
    if (expirations.isEmpty) return;

    final now = DateTime.now();
    final expiredRoles = expirations.entries
        .where((e) => e.value.isBefore(now))
        .map((e) => e.key)
        .toList();

    if (expiredRoles.isEmpty) return;

    List<UserRole> updatedRoles = List.from(currentUser.roles)
      ..removeWhere(expiredRoles.contains);
    if (updatedRoles.isEmpty) {
      updatedRoles.add(UserRole.student);
    }
    Map<UserRole, DateTime> updatedExpirations = Map.from(expirations)
      ..removeWhere((role, _) => expiredRoles.contains(role));

    currentUser = currentUser.copyWith(
      roles: updatedRoles,
      roleExpirations: updatedExpirations,
    );

    if (expiredRoles.contains(activeRole) ||
        !currentUser.roles.contains(activeRole)) {
      activeRole = _defaultActiveRoleFor(currentUser.roles);
    }

    for (final role in expiredRoles) {
      if (_notificationsCleared &&
          _notificationsClearedAt != null &&
          !expirations[role]!.toUtc().isAfter(_notificationsClearedAt!.toUtc())) {
        continue;
      }
      _notifications.insert(
        0,
        NotificationModel(
          id: 'notif_${DateTime.now().millisecondsSinceEpoch}',
          title: '${role.displayName} Access Expired ⏳',
          body:
              'Your temporary ${role.displayName} access period has ended. You are now back to Student view. Your hosted events remain on the campus feed.',
          category: NotificationCategory.personal,
          timestamp: now,
        ),
      );
    }

    _invalidateDataCaches();
    notifyListeners();
    _scheduleLocalSave();
    unawaited(flushLocalSave());
  }

  String _formatDate(DateTime dt) {
    return '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}/${dt.year}';
  }

  // --- Initial Mock Data Generators ---
  List<PostModel> _samplePostsList() {
    final now = DateTime.now();
    return [
      // 1. URGENT SCHOLARSHIP NOTICE (From User Image/Notice)
      PostModel(
        id: 'pst_scholarship_nsp_2026',
        title: '🚨 URGENT NOTICE: Post-Matric Scholarship Scheme 2026-27 (Mandatory NSP Application)',
        description:
            '''Gramaudyogik Shikshan Mandal's MAHARASHTRA INSTITUTE OF TECHNOLOGY, Chhatrapati Sambhajinagar
(An Autonomous Institute | DTE Code: 2113 | AISHE: C-34399)
Ref. No.: MIT/A/2026/526 | Date: 19-10-2026

### ⚠️ :महत्वाची सूचना : (Important Notice)

शैक्षणिक वर्ष 2026–27 या प्रथम वर्षात (FE / First Year Fresh) नविन प्रवेशित इतर मागास प्रवर्ग, विमुक्त भटक्या जमाती व विशेष मागास प्रवर्ग प्रवर्गातील (OBC, SBC, VJNT, OBC-GIRLS) विद्यार्थ्यांना सूचित करण्यात येते की, नॅशनल स्कॉलरशिप पोर्टल (National Scholarship Portal - NSP) या प्रणालीवर मॅट्रिकोत्तर शिष्यवृत्ती योजनांचे ऑनलाईन अर्ज भरण्याची प्रक्रिया सुरू झाली आहे.

📌 Eligible Schemes Under PM YASASVI:
1. इमाव (OBC) Post Matric Scholarship
2. विमाप्र (SBC) Post Matric Scholarship
3. विजाभज (VJNT) Post Matric Scholarship
4. व्यावसायिक अभ्यासक्रमांमध्ये प्रवेश घेणाऱ्या इतर मागासवर्गिय मुलींसाठी (OBC-GIRLS) मॅट्रिकोत्तर शिष्यवृत्ती

⚠️ अतिशय महत्वाचे बदल (Crucial Change):
वरील चार योजनांसाठी फ्रेश अर्ज केवळ NSP पोर्टलवरच करावेत. यासाठी नवीन अर्ज करण्याची सुविधा MahaDBT पोर्टलवर असणार नाही याची गांभीर्याने नोंद घ्यावी!

🔑 Mandatory Pre-requisites:
• कौटुंबिक वार्षिक उत्पन्न रु. 2.50/- लाख रुपयांपेक्षा कमी असावे.
• विद्यार्थ्याचा आधार नंबर बँक खात्याशी आणि मोबाईल नंबरशी जोडलेला असणे अनिवार्य आहे.
• बँकेत जाऊन NPCI Mapping (DBT Active) करणे अत्यावश्यक आहे, अन्यथा शिष्यवृत्तीचा लाभ मिळणार नाही!''',
        category: PostCategory.urgent,
        department: 'All Departments',
        targetYear: 'All',
        authorName: 'Dr. Nilesh Patil (Director & Principal)',
        authorRole: UserRole.admin,
        authorId: 'fac_director_mit',
        authorAvatarUrl: 'assets/images/avatars/dr_nilesh_patil.png',
        imageUrl: 'assets/images/scholarship_cover.jpg',
        timestamp: now.subtract(const Duration(hours: 1)),
        isUrgent: true,
        isPinned: true,
        saveCount: 420,
        likeCount: 685,
        attachments: [
          PostAttachment(
            title: 'MIT_Scholarship_Notice_526_NSP.pdf',
            fileType: 'pdf',
            url: 'assets/pdfs/nsp_scholarship_notice_2026.pdf',
            fileSize: '416 KB',
          ),
        ],
        links: const [
          PostLink(label: 'National Scholarship Portal (NSP)', url: 'https://scholarships.gov.in'),
          PostLink(label: 'Check Aadhaar-NPCI Bank Seeding', url: 'https://myaadhaar.uidai.gov.in'),
        ],
      ),

      // 2. TECHयुग 2K26 (From User Image 1)
      PostModel(
        id: 'pst_techyug_2026',
        title: '🚀 TECHयुग 2K26: State-Level Project Exhibition & Competition (Hybrid Mode)',
        description:
            '''G.S. Mandal's Maharashtra Institute of Technology (Autonomous), Chh. Sambhajinagar, Department of Computer Science & Engineering presents TECHयुग 2K26 - New Technological Era!

⚡ Competition Themes:
• AI & Data Science
• Cyber Security & Ethical Hacking
• IoT & Embedded Systems
• Cloud Computing & DevOps
• Emerging Technologies (Web3, AR/VR)

👥 Team Size: 1–4 Members
🏆 Exciting Cash Prizes, Trophies & Industry Mentorship from EduDiagno & SYMETRIQUE!
📍 Note: Participants from CSN must participate in Offline mode.

📞 Student Coordinators:
• Vedant Tawade: +91 75885 83192
• Shon Ambekar: +91 75880 89780

🏛️ Faculty Coordinator: Dr. Bharati Chaudhari | HOD CSE: Dr. Smita Kasar | Director: Dr. Nilesh Patil''',
        category: PostCategory.event,
        department: 'Computer Science & Engineering',
        targetYear: 'All',
        authorName: 'Vedant Tawade (CSI Student Chapter Lead)',
        authorRole: UserRole.eventHost,
        authorId: 'usr_vedant_tawade',
        authorAvatarUrl: 'assets/images/avatars/vedant_tawade.png',
        imageUrl: 'assets/images/techyug_2k26.jpg',
        timestamp: now.subtract(const Duration(hours: 4)),
        isUrgent: false,
        isPinned: true,
        saveCount: 184,
        likeCount: 312,
        venue: 'MIT CSN Campus, Chh. Sambhajinagar (Hybrid for outside participants)',
        eventDate: DateTime(2026, 11, 24, 10, 0),
        registrationDeadline: DateTime(2026, 11, 20, 23, 59),
        maxParticipants: 120,
        registeredUserIds: const ['usr_101', 'usr_102', 'usr_105'],
        links: const [
          PostLink(label: 'Official Guidelines Brochure', url: 'https://mit.asia/cse/techyug2k26'),
          PostLink(label: 'Registration Extended Portal', url: 'https://forms.gle/techyug2k26'),
        ],
        form: const FormDefinition(
          id: 'frm_techyug_2026',
          title: 'TECHयुग 2K26 Project Registration',
          headerText: 'Register your project team for TECHयुग 2K26 State Level Exhibition',
          fields: [
            FormFieldSpec(
              id: 'fld_techyug_project_title',
              label: 'Project Title / Topic',
              type: FormFieldType.shortText,
              required: true,
              hint: 'e.g. Smart Traffic Management using Edge AI',
            ),
            FormFieldSpec(
              id: 'fld_techyug_theme',
              label: 'Competition Domain / Theme',
              type: FormFieldType.dropdown,
              required: true,
              options: [
                'AI & Data Science',
                'Cyber Security & Ethical Hacking',
                'IoT & Embedded System',
                'Cloud Computing',
                'Emerging Technologies',
              ],
            ),
            FormFieldSpec(
              id: 'fld_techyug_team_size',
              label: 'Number of Team Members',
              type: FormFieldType.singleChoice,
              required: true,
              options: ['1 (Solo)', '2 Members', '3 Members', '4 Members'],
            ),
            FormFieldSpec(
              id: 'fld_techyug_team_lead',
              label: 'Team Leader Name & Roll / MIT ID',
              type: FormFieldType.shortText,
              required: true,
              hint: 'Full name and MIT ID',
            ),
            FormFieldSpec(
              id: 'fld_techyug_mode',
              label: 'Mode of Participation',
              type: FormFieldType.singleChoice,
              required: true,
              options: ['Offline (CSN Students Mandatory)', 'Online / Hybrid (Outside CSN only)'],
            ),
            FormFieldSpec(
              id: 'fld_techyug_contact',
              label: 'Leader WhatsApp Contact Number',
              type: FormFieldType.phone,
              required: true,
            ),
            FormFieldSpec(
              id: 'fld_techyug_abstract',
              label: 'Brief Abstract / GitHub Repo Link',
              type: FormFieldType.longText,
              hint: 'Outline problem statement, tech stack, and working demo link...',
            ),
          ],
        ),
      ),

      // 3. OPENFORGE HACKATHON (From User Image 3)
      PostModel(
        id: 'pst_openforge_hackathon',
        title: '⚡ OPENFORGE HACKATHON: 10-Hour Live Build at JNEC Campus',
        description:
            '''Jawaharlal Nehru Engineering College (JNEC) & MGM University, Swayambhu 2026 presents OPENFORGE HACKATHON!

🔥 Tagline: BUILD FAST. BUILD REAL. BUILD OPEN.
⏱️ Format: 10-Hour Live Sprint Build
👥 Team Size: 1–4 Members
💰 Registration Fee: ₹200 / Team (Capacity: 40 Teams / ~150 Participants)

🏆 Competition Tracks & Prize Pool (₹20,000 Total):
• Track 1: Open Weight AI & Open Source Tools — ₹10,000 Winner Prize
• Track 2: Play Lab (Game Dev & Creative Tech) — ₹10,000 Winner Prize
🎁 Exclusive swags & vouchers from GDAI and DomAiyn Labs!

📞 Student POCs:
• Abhishek Chavan: +91 88880 99011
• Joel Anthony: +91 70307 23724
• Syed Umair: +91 98235 16789''',
        category: PostCategory.event,
        department: 'Computer Science & Engineering',
        targetYear: 'All',
        authorName: 'Abhishek Chavan (JNEC Tech Club Organizers)',
        authorRole: UserRole.eventHost,
        authorId: 'usr_abhishek_chavan',
        authorAvatarUrl: 'assets/images/avatars/abhishek_chavan.png',
        imageUrl: 'assets/images/openforge_hackathon.jpg',
        timestamp: now.subtract(const Duration(hours: 12)),
        isUrgent: false,
        isPinned: false,
        saveCount: 198,
        likeCount: 375,
        venue: 'JNEC Campus, Department Computer Labs & Computing Centres, Chh. Sambhajinagar',
        eventDate: DateTime(2026, 11, 18, 7, 30),
        registrationDeadline: DateTime(2026, 11, 15, 23, 59),
        maxParticipants: 160,
        registeredUserIds: const ['usr_101', 'usr_103'],
        links: const [
          PostLink(label: 'Register Team (JNEC Portal)', url: 'https://swayambhu.mgmu.ac.in/openforge'),
          PostLink(label: 'Track Problem Statements', url: 'https://github.com/openforge-hackathon/tracks-2026'),
        ],
      ),

      // 4. SEVA FIRST INNOVATION CHALLENGE (From User Image 2)
      PostModel(
        id: 'pst_seva_first_2026',
        title: '💡 Seva First Innovation Challenge 2026 (₹5 Crore Financial Support Pool)',
        description:
            '''Government of Maharashtra, Department of Skills, Employment, Entrepreneurship & Innovation in partnership with Maharashtra State Skills University announces the SEVA FIRST INNOVATION CHALLENGE 2026!

"This is an era of creativity, investment and innovation. The youth power of the new era will play a crucial role in laying the foundation for a Viksit Bharat." — Hon. Prime Minister Narendra Modi

💰 FINANCIAL SUPPORT OF ₹5 CRORE FOR WINNERS!

🎯 10 Thrust Sectors (5 Sub-Themes each):
1. Agriculture & Agritech
2. Law and Order
3. Women and Child Welfare
4. Urban Development & Smart Cities
5. Health and Medical Technologies
6. Defence & Security
7. Sustainability (Energy, Climate & Clean Tech)
8. Infrastructure and Mobility
9. Emerging Technologies (AI, Blockchain, Quantum)
10. Education and Employability

Submit your concept note and pitch deck before the submission deadline!''',
        category: PostCategory.event,
        department: 'All Departments',
        targetYear: 'All',
        authorName: 'Prof. Rajesh Deshmukh (Nodal Officer, Innovation Cell)',
        authorRole: UserRole.faculty,
        authorId: 'fac_rajesh_deshmukh',
        authorAvatarUrl: 'assets/images/avatars/prof_rajesh_deshmukh.png',
        imageUrl: 'assets/images/seva_first_challenge.jpg',
        timestamp: now.subtract(const Duration(days: 1)),
        isUrgent: false,
        isPinned: false,
        saveCount: 265,
        likeCount: 428,
        venue: 'Maharashtra State Innovation Society / Online Portal',
        eventDate: DateTime(2026, 11, 28, 18, 0),
        registrationDeadline: DateTime(2026, 11, 25, 23, 59),
        maxParticipants: 500,
        links: const [
          PostLink(label: 'Seva Challenge Portal', url: 'http://sevainnovationchallenge.in/'),
          PostLink(label: 'Concept Submission Guidelines', url: 'http://sevainnovationchallenge.in/rules'),
        ],
      ),

      // 5. TCS DIGITAL & NINJA PLACEMENT DRIVE
      PostModel(
        id: 'pst_placement_tcs_2026',
        title: '💼 Campus Placement Drive 2026: TCS Digital (₹9.0 LPA) & Ninja (₹4.5 LPA)',
        description:
            '''The Training & Placement Cell is pleased to announce the on-campus recruitment drive for Tata Consultancy Services (TCS) for batch 2026–27.

🎯 Offered Profiles:
• TCS Digital: ₹9.0 LPA to ₹11.5 LPA (Advanced Coding & System Architecture)
• TCS Ninja: ₹3.8 LPA to ₹4.5 LPA (Core Engineering & Software Roles)

📋 Eligibility Criteria:
• B.Tech Final Year (CSE, IT, E&TC, Mechanical, Electrical)
• Minimum 60.0% or 6.5 CGPA throughout 10th, 12th/Diploma, and undergraduate degree.
• Maximum 1 active backlog permitted at the time of online assessment.

🗓️ National Qualifier Test (NQT): Scheduled from 8th November 2026 in the campus online testing center (Lab 401 & 402).''',
        category: PostCategory.placement,
        department: 'Computer Science & Engineering',
        targetYear: 'Final Year',
        authorName: 'Prof. Sanjay Kulkarni (Head, Training & Placement Cell)',
        authorRole: UserRole.faculty,
        authorId: 'fac_tpo_sanjay',
        authorAvatarUrl: 'assets/images/avatars/prof_sanjay_kulkarni.png',
        timestamp: now.subtract(const Duration(days: 1, hours: 2)),
        isUrgent: false,
        isPinned: false,
        saveCount: 340,
        likeCount: 512,
        venue: 'Lab 401 & 402, Academic Block B',
        eventDate: DateTime(2026, 11, 8, 9, 0),
        registrationDeadline: DateTime(2026, 11, 2, 23, 59),
        maxParticipants: 250,
        attachments: [
          PostAttachment(
            title: 'TCS_Campus_Hiring_Guidelines_2026.pdf',
            fileType: 'pdf',
            url: 'assets/pdfs/placement_eligibility.pdf',
            fileSize: '890 KB',
          ),
        ],
        links: const [
          PostLink(label: 'TCS NextStep Portal Register', url: 'https://nextstep.tcs.com'),
          PostLink(label: 'TPO Internal Hall Ticket Form', url: 'https://mit.asia/tpo/tcs-drive-2026'),
        ],
      ),

      // 6. ROBOCLASH 2026 (Robotics Competition)
      PostModel(
        id: 'pst_roboclash_2026',
        title: '🤖 RoboClash 2026: Annual Inter-College Line Follower & Robo-Wars Championship',
        description:
            '''The Robotics & Mechatronics Society invites all engineering enthusiasts to compete in the biggest robot combat arena in the region: RoboClash 2026!

⚡ Championship Categories:
1. Robo-Wars (15kg & 30kg Weight Class): High-torque spinners, lifters, and wedge bots in a reinforced poly-carbonate cage.
2. Fastest Line Follower (Autonomous): PID tuned speed runs through sharp curves, bridges, and dead ends.
3. Robo Soccer (Manual Wireless Control): 2 vs 2 bot soccer showdown with custom mechanical kicking modules.

💰 Prize Pool: ₹35,000 cash prizes + certificates accredited by Robotics Society of India.

Register your bot and team roster below!''',
        category: PostCategory.event,
        department: 'Electronics & Communication',
        targetYear: 'All',
        authorName: 'Rohan Deshpande (President, Robotics & Mechatronics Society)',
        authorRole: UserRole.eventHost,
        authorId: 'host_rohan_deshpande',
        authorAvatarUrl: 'assets/images/avatars/rohan_deshpande.png',
        imageUrl: 'https://images.unsplash.com/photo-1485827404703-89b55fcc595e?auto=format&fit=crop&q=80&w=800',
        timestamp: now.subtract(const Duration(days: 1, hours: 8)),
        isUrgent: false,
        isPinned: false,
        saveCount: 155,
        likeCount: 289,
        venue: 'Central Quadrangle Arena & OAT, MIT Campus',
        eventDate: DateTime(2026, 12, 5, 9, 30),
        registrationDeadline: DateTime(2026, 11, 30, 23, 59),
        maxParticipants: 80,
        links: const [
          PostLink(label: 'Robot Arena Specifications PDF', url: 'https://mit.asia/robotics/roboclash2026-rulebook'),
        ],
        form: const FormDefinition(
          id: 'frm_roboclash_2026',
          title: 'RoboClash 2026 Battle Registration',
          headerText: 'Submit your robot technical specifications and team roster',
          fields: [
            FormFieldSpec(
              id: 'fld_bot_name',
              label: 'Robot Name',
              type: FormFieldType.shortText,
              required: true,
              hint: 'e.g. ThunderBolt v2',
            ),
            FormFieldSpec(
              id: 'fld_bot_category',
              label: 'Fight Category',
              type: FormFieldType.singleChoice,
              required: true,
              options: [
                'Robo-Wars (15kg Class)',
                'Robo-Wars (30kg Heavyweight)',
                'Fastest Line Follower (Autonomous)',
                'Robo Soccer (2v2 Wireless)',
              ],
            ),
            FormFieldSpec(
              id: 'fld_bot_weight',
              label: 'Measured Weight (in kg)',
              type: FormFieldType.number,
              required: true,
              hint: 'e.g. 14.8',
            ),
            FormFieldSpec(
              id: 'fld_bot_rf',
              label: 'Radio Frequency / Remote Type',
              type: FormFieldType.shortText,
              required: true,
              hint: 'e.g. 2.4 GHz DSMX / FlySky FS-i6',
            ),
          ],
        ),
      ),

      // 7. LAB PRACTICAL EXAM TIMETABLE
      PostModel(
        id: 'pst_lab_exam_timetable_2026',
        title: '📑 Academic Circular: Winter 2026 End-Semester Lab Practical Exam Timetable',
        description:
            '''All Third Year (TE CSE) students are informed that the End-Semester Practical & Oral Examinations for Winter 2026 have been scheduled between 10th November and 18th November 2026.

📝 Subjects Covered:
• Database Management Systems Lab (DBMS)
• Computer Networks & Security Lab (CNS)
• Full-Stack Web Development & Cloud Lab
• Mini-Project 2B Review (Phase II Evaluation)

⚠️ Mandatory Guidelines:
1. Certified journals with signatures of respective batch mentors must be presented before entering the examination hall.
2. Late entry beyond 15 minutes of the assigned batch reporting time will strictly not be entertained.
3. External university examiners will be present for oral examinations.''',
        category: PostCategory.academic,
        department: 'Computer Science & Engineering',
        targetYear: 'Third Year',
        authorName: 'Dr. Smita Kasar (HOD, Computer Science & Engineering)',
        authorRole: UserRole.faculty,
        authorId: 'fac_hod_smita',
        authorAvatarUrl: 'assets/images/avatars/dr_smita_kasar.png',
        timestamp: now.subtract(const Duration(days: 1, hours: 14)),
        isUrgent: false,
        isPinned: false,
        saveCount: 290,
        likeCount: 195,
        venue: 'CSE Department Computer Labs 1 to 4',
        eventDate: DateTime(2026, 11, 10, 9, 0),
        attachments: [
          PostAttachment(
            title: 'CS_TE_Lab_Exam_Timetable_Winter2026.pdf',
            fileType: 'pdf',
            url: 'assets/pdfs/mid_sem_exam_schedule.pdf',
            fileSize: '1.2 MB',
          ),
        ],
        links: const [
          PostLink(label: 'Download Batch-wise Roll List', url: 'https://mit.asia/cse/batch-allotment-winter26'),
        ],
      ),

      // 8. CULTURAL FEST GALLERY
      PostModel(
        id: 'pst_aura_fest_gallery_2026',
        title: '🎭 Campus Highlights: Reliving the Magic of Aura 2026 Annual Cultural Fest!',
        description:
            '''What a phenomenal 3 days of music, dance, theatre, and non-stop energy! ✨

From the mind-blowing Battle of the Bands on Day 1, to the stunning Traditional Fashion Walk on Day 2, and the unforgettable DJ Night that closed out the festival — Aura 2026 witnessed over 4,500 students from 30+ colleges celebrating together!

A huge round of applause to all student volunteers, event heads, and faculty mentors who worked day and night to make this year's cultural extravaganza the biggest one in our college's history! Check out the photo highlights carousel above! 📸🎉''',
        category: PostCategory.gallery,
        department: 'All Departments',
        targetYear: 'All',
        authorName: 'Ananya Joshi (Cultural Secretary, Student Council)',
        authorRole: UserRole.student,
        authorId: 'usr_ananya_joshi',
        authorAvatarUrl: 'assets/images/avatars/ananya_joshi.png',
        timestamp: now.subtract(const Duration(days: 2)),
        imageUrl: 'https://images.unsplash.com/photo-1514525253161-7a46d19cd819?auto=format&fit=crop&q=80&w=800',
        imageUrls: const [
          'https://images.unsplash.com/photo-1514525253161-7a46d19cd819?auto=format&fit=crop&q=80&w=800',
          'https://images.unsplash.com/photo-1492684223066-81342ee5ff30?auto=format&fit=crop&q=80&w=800',
          'https://images.unsplash.com/photo-1470225620780-dba8ba36b745?auto=format&fit=crop&q=80&w=800',
          'https://images.unsplash.com/photo-1501386761578-eac5c94b800a?auto=format&fit=crop&q=80&w=800',
        ],
        isUrgent: false,
        isPinned: false,
        saveCount: 420,
        likeCount: 950,
        congratulateCount: 84,
        venue: 'Campus Open Amphitheatre',
        links: const [
          PostLink(label: 'Full Drive Photo Album (HD)', url: 'https://photos.app.goo.gl/aura2026highlights'),
        ],
      ),

      // 9. SMART INDIA HACKATHON WINNERS
      PostModel(
        id: 'pst_sih_winners_2026',
        title: '🏆 Grand Achievement: Team Garud Wins 1st Prize (₹1,00,000) at SIH 2026!',
        description:
            '''Huge moment of pride for our institution! 🇮🇳✨

Team Garud, consisting of 6 students from the Department of Computer Science & Engineering, has bagged the 1st Prize of ₹1,00,000 at the Grand Finale of Smart India Hackathon 2026 (Hardware & Software Edition) organized by the Ministry of Education, Government of India!

🌟 Team Members:
• Pooja Gaikwad (Team Lead, TE CSE)
• Omkar Kulkarni (TE CSE)
• Shreya Deshmukh (TE IT)
• Tanmay Shinde (BE CSE)
• Sahil Pathan (BE E&TC)
• Neha Jadhav (TE CSE)
• Faculty Mentor: Dr. Bharati Chaudhari

🛠️ Winning Solution: An Edge AI-powered Real-time Pothole Detection and Road Quality Severity Index system integrated with drone imagery for municipal corporations.''',
        category: PostCategory.achievement,
        department: 'Computer Science & Engineering',
        targetYear: 'All',
        authorName: 'Pooja Gaikwad (AI & Data Science Student Lead)',
        authorRole: UserRole.student,
        authorId: 'usr_pooja_gaikwad',
        authorAvatarUrl: 'assets/images/avatars/pooja_gaikwad.png',
        imageUrl: 'https://images.unsplash.com/photo-1531482615713-2afd69097998?auto=format&fit=crop&q=80&w=800',
        timestamp: now.subtract(const Duration(days: 2, hours: 4)),
        isUrgent: false,
        isPinned: false,
        saveCount: 275,
        likeCount: 820,
        congratulateCount: 264,
        links: const [
          PostLink(label: 'Press Release & Project Demo', url: 'https://sih.gov.in/final-results-2026'),
        ],
      ),

      // 10. GENERATIVE AI & GEMINI 3.8 WORKSHOP
      PostModel(
        id: 'pst_gemini_ai_workshop_2026',
        title: '🤖 Hands-on Workshop: Building Agentic Workflows with Google Gemini 3.8 & Flutter',
        description:
            '''Ready to go beyond basic prompt engineering and build real, autonomous AI coding agents? 🚀

GDG On-Campus brings an intensive 4-hour hands-on coding workshop on Google Gemini 3.8 & Agentic Architecture!

💻 What You Will Build:
• Multi-turn tool calling with Gemini Function Calling API
• Live streaming reasoning models with multi-modal inputs
• Connecting Gemini with Flutter apps for conversational campus assistance
• Local embeddings search & RAG pipeline

🎒 Prerequisites: Bring your laptop with Flutter & VS Code/Android Studio installed. Free Gemini API credits provided to all registered attendees!''',
        category: PostCategory.workshop,
        department: 'Computer Science & Engineering',
        targetYear: 'All',
        authorName: 'Aditya Shinde (Google Developer Group On-Campus Lead)',
        authorRole: UserRole.eventHost,
        authorId: 'usr_aditya_shinde',
        authorAvatarUrl: 'assets/images/avatars/aditya_shinde.png',
        imageUrl: 'https://images.unsplash.com/photo-1618005182384-a83a8bd57fbe?auto=format&fit=crop&q=80&w=800',
        timestamp: now.subtract(const Duration(days: 2, hours: 10)),
        isUrgent: false,
        isPinned: false,
        saveCount: 310,
        likeCount: 460,
        venue: 'Turing Auditorium & Computer Lab 304, CS Block',
        eventDate: DateTime(2026, 11, 22, 14, 0),
        registrationDeadline: DateTime(2026, 11, 18, 18, 0),
        maxParticipants: 90,
        links: const [
          PostLink(label: 'GDG Workshop GitHub Repository', url: 'https://github.com/gdg-mit/gemini-agent-workshop'),
          PostLink(label: 'Prerequisite Installation Checklist', url: 'https://flutter.dev/docs/get-started'),
        ],
        form: const FormDefinition(
          id: 'frm_gemini_workshop_2026',
          title: 'GDG Gemini 3.8 Workshop Seat Reservation',
          headerText: 'Confirm your hands-on coding workstation and prerequisites',
          fields: [
            FormFieldSpec(
              id: 'fld_gdg_experience',
              label: 'Experience with Flutter or Python',
              type: FormFieldType.singleChoice,
              required: true,
              options: [
                'Beginner (Curious to learn)',
                'Intermediate (Built sample apps/scripts)',
                'Advanced (Deploying models/APIs)',
              ],
            ),
            FormFieldSpec(
              id: 'fld_gdg_laptop',
              label: 'Will you bring your own laptop?',
              type: FormFieldType.singleChoice,
              required: true,
              options: [
                'Yes, bringing laptop with Flutter installed',
                'No, allocate desktop in Lab 304',
              ],
            ),
            FormFieldSpec(
              id: 'fld_gdg_github',
              label: 'GitHub or LinkedIn Profile URL',
              type: FormFieldType.shortText,
              hint: 'https://github.com/username',
            ),
          ],
        ),
      ),
    ];
  }

  void _generateMockPosts() {
    _posts = _samplePostsList();
  }

  void _generateMockRoleRequests() {
    _roleRequests = [
      RoleRequestModel(
        id: 'req_101',
        userId: 'usr_vedant_tawade',
        userName: 'Vedant Tawade',
        userEmail: 'vedant.tawade@csn.mit.asia',
        department: 'Computer Science & Engineering',
        studentId: 'MIT23-A-04-UG-CSE-089',
        requestedRole: UserRole.eventHost,
        reason:
            'Leading the CSI Student Chapter to organize state-level TECHयुग 2K26 exhibition and upcoming coding competitions.',
        phoneNumber: '+91 75885 83192',
        submittedAt: DateTime.now().subtract(const Duration(days: 1)),
      ),
      RoleRequestModel(
        id: 'req_102',
        userId: 'host_rohan_deshpande',
        userName: 'Rohan Deshpande',
        userEmail: 'rohan.deshpande@studenthub.edu',
        department: 'Electronics & Communication',
        studentId: 'MIT24-B-02-UG-ETC-033',
        requestedRole: UserRole.eventHost,
        reason:
            'President of Robotics Society. Need permissions to organize RoboClash 2026 arena and manage bot specifications.',
        phoneNumber: '+91 97654 32109',
        submittedAt: DateTime.now().subtract(const Duration(hours: 14)),
      ),
      RoleRequestModel(
        id: 'req_103',
        userId: 'fac_hod_smita',
        userName: 'Dr. Smita Kasar',
        userEmail: 'hod.cse@mit.asia',
        department: 'Computer Science & Engineering',
        studentId: 'MIT-EMP-CSE-102',
        requestedRole: UserRole.faculty,
        reason:
            'Head of Department (CSE). Require faculty credentials to broadcast official university circulars, exam timetables, and notices.',
        phoneNumber: '+91 94222 18765',
        submittedAt: DateTime.now().subtract(const Duration(hours: 6)),
      ),
    ];
  }

  void _generateMockNotifications() {
    final now = DateTime.now();
    _notifications = [
      NotificationModel(
        id: 'notif_scholarship_01',
        title: '🚨 URGENT: Post-Matric Scholarship 2026-27',
        body: 'Fresh applications for OBC, SBC, VJNT open on National Scholarship Portal (NSP). Mandatory Aadhaar & NPCI mapping required.',
        category: NotificationCategory.academic,
        timestamp: now.subtract(const Duration(minutes: 45)),
        relatedPostId: 'pst_scholarship_nsp_2026',
      ),
      NotificationModel(
        id: 'notif_techyug_02',
        title: '🚀 TECHयुग 2K26 Registration Extended!',
        body: 'State-Level Project Competition deadline extended to 21 October. Register your team now!',
        category: NotificationCategory.events,
        timestamp: now.subtract(const Duration(hours: 3)),
        relatedPostId: 'pst_techyug_2026',
      ),
      NotificationModel(
        id: 'notif_openforge_03',
        title: '⚡ OpenForge Hackathon Shortlist Announced',
        body: 'Final build day scheduled for 16th October at JNEC Campus computing labs.',
        category: NotificationCategory.events,
        timestamp: now.subtract(const Duration(hours: 10)),
        relatedPostId: 'pst_openforge_hackathon',
      ),
      NotificationModel(
        id: 'notif_tcs_04',
        title: '💼 TCS Digital & Ninja 2026 Recruitment Drive',
        body: 'Final year CSE, IT, E&TC eligibility circular published. NQT starts 8th Nov.',
        category: NotificationCategory.academic,
        timestamp: now.subtract(const Duration(days: 1)),
        relatedPostId: 'pst_placement_tcs_2026',
      ),
      NotificationModel(
        id: 'notif_sih_05',
        title: '🏆 Grand Achievement: Team Garud Wins SIH 2026!',
        body: 'Our CSE students bagged 1st prize (₹1,00,000) at Smart India Hackathon Grand Finale!',
        category: NotificationCategory.general,
        timestamp: now.subtract(const Duration(days: 2)),
        relatedPostId: 'pst_sih_winners_2026',
      ),
    ];
  }

  /// Seeds registration/submission entries for the mock registered users so
  /// the host-side Registration Stats screen has data out of the box.
  void _generateMockSubmissions() {
    final now = DateTime.now();
    _formSubmissions = [
      FormSubmission(
        id: 'sub_techyug_01',
        postId: 'pst_techyug_2026',
        userId: 'usr_101',
        name: 'Aarav Sharma',
        studentOrEmployeeId: 'MIT23-A-01-UG-CSE-101',
        department: 'Computer Science & Engineering',
        year: 'Third Year',
        mobileNumber: '+91 98765 43210',
        answers: {
          'fld_techyug_project_title': 'Smart Campus Energy Optimization using LoRaWAN',
          'fld_techyug_theme': 'IoT & Embedded System',
          'fld_techyug_team_size': '3 Members',
          'fld_techyug_team_lead': 'Aarav Sharma (MIT23-A-01-UG-CSE-101)',
          'fld_techyug_mode': 'Offline (CSN Students Mandatory)',
          'fld_techyug_contact': '+91 98765 43210',
          'fld_techyug_abstract': 'Real-time power monitoring across campus labs using custom ESP32 LoRa nodes and dashboard analytics.',
        },
        submittedAt: now.subtract(const Duration(hours: 3)),
      ),
      FormSubmission(
        id: 'sub_techyug_02',
        postId: 'pst_techyug_2026',
        userId: 'usr_102',
        name: 'Sneha Kulkarni',
        studentOrEmployeeId: 'MIT23-A-02-UG-CSE-071',
        department: 'Computer Science & Engineering',
        year: 'Third Year',
        mobileNumber: '+91 97788 12340',
        answers: {
          'fld_techyug_project_title': 'Automated Crop Disease Diagnosis via Mobile Vision',
          'fld_techyug_theme': 'AI & Data Science',
          'fld_techyug_team_size': '2 Members',
          'fld_techyug_team_lead': 'Sneha Kulkarni (MIT23-A-02-UG-CSE-071)',
          'fld_techyug_mode': 'Offline (CSN Students Mandatory)',
          'fld_techyug_contact': '+91 97788 12340',
          'fld_techyug_abstract': 'On-device TFLite model running inside Flutter for instantaneous leaf blight identification.',
        },
        submittedAt: now.subtract(const Duration(hours: 5)),
      ),
      FormSubmission(
        id: 'sub_roboclash_01',
        postId: 'pst_roboclash_2026',
        userId: 'usr_105',
        name: 'Arjun Nair',
        studentOrEmployeeId: 'MIT24-B-01-UG-ETC-056',
        department: 'Electronics & Communication',
        year: 'Second Year',
        mobileNumber: '+91 96655 43210',
        answers: {
          'fld_bot_name': 'Inferno Crusher v3',
          'fld_bot_category': 'Robo-Wars (15kg Class)',
          'fld_bot_weight': '14.6',
          'fld_bot_rf': '2.4 GHz FlySky FS-i6X Dual Transmitter',
        },
        submittedAt: now.subtract(const Duration(days: 1)),
      ),
    ];
  }
}

/// Snapshot of everything that must be restored from the device between app
/// sessions.
class _LocalState {
  _LocalState({
    required this.currentUser,
    required this.activeRole,
    required this.posts,
    required this.notifications,
    required this.roleRequests,
    required this.formSubmissions,
    required this.serverKnownIds,
    required this.deviceOnlyPostIds,
    this.showAllYearsFeed = false,
    this.profileLikes = const {},
    this.likedProfileAuthorIds = const {},
    this.hadServerProfile = false,
    this.notificationsCleared = false,
    this.notificationsClearedAt,
    this.dismissedNotificationIds = const {},
    this.hiddenPostIds = const {},
  });

  final UserModel currentUser;
  final UserRole? activeRole;
  final List<PostModel> posts;
  final List<NotificationModel> notifications;
  final List<RoleRequestModel> roleRequests;
  final List<FormSubmission> formSubmissions;
  final Set<String> serverKnownIds;
  final Set<String> deviceOnlyPostIds;
  final bool showAllYearsFeed;
  final Map<String, int> profileLikes;
  final Set<String> likedProfileAuthorIds;
  final bool hadServerProfile;
  final bool notificationsCleared;
  final DateTime? notificationsClearedAt;
  final Set<String> dismissedNotificationIds;
  final Set<String> hiddenPostIds;
}

Uint8List _decodeBase64Helper(String base64) => base64Decode(base64);

Map<String, dynamic>? _parseJsonHelper(String raw) {
  try {
    return jsonDecode(raw) as Map<String, dynamic>?;
  } catch (_) {
    return null;
  }
}
