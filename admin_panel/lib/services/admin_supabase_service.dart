import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/supabase_config.dart';
import '../models/admin_user_model.dart';
import '../models/role_request_model.dart';
import '../models/reported_content_model.dart';

class AdminSupabaseService extends ChangeNotifier {
  final SupabaseClient _client = Supabase.instance.client;

  /// Verified server-side by the verify-admin edge function during login.
  /// Attached to admin-only edge function calls so the server can re-check
  /// the admin role on every sensitive operation.
  String adminUserId = '';

  bool _isLoading = false;
  bool get isLoading => _isLoading;

  List<AdminUserModel> _allUsers = [];
  List<AdminUserModel> get allUsers => _allUsers;

  List<AdminUserModel> _admins = [];
  List<AdminUserModel> get admins => _admins;

  List<AdminUserModel> _onlineUsers = [];
  List<AdminUserModel> get onlineUsers => _onlineUsers;

  List<RoleRequestModel> _roleRequests = [];
  List<RoleRequestModel> get roleRequests => _roleRequests;

  List<ReportedContentModel> _reportedPosts = [];
  List<ReportedContentModel> get reportedPosts => _reportedPosts;

  AdminAnalyticsSummary? _analyticsSummary;
  AdminAnalyticsSummary? get analyticsSummary => _analyticsSummary;
  bool _isLoadingAnalytics = false;
  bool get isLoadingAnalytics => _isLoadingAnalytics;

  // Persistent set of deleted user IDs to prevent re-appearance
  final Set<String> _deletedUserIds = {};
  final Map<String, AdminUserModel> _presenceProfileCache = {};
  final Set<String> _pendingPresenceLookups = {};

  RealtimeChannel? _presenceChannel;
  RealtimeChannel? _broadcastChannel;

  AdminSupabaseService() {
    _initPresenceTracker();
    _initBroadcastChannel();
  }

  void _initBroadcastChannel() {
    try {
      _broadcastChannel = _client.channel('public:posts')..subscribe();
    } catch (e) {
      debugPrint('Broadcast channel init warning: $e');
    }
  }

  void _setLoading(bool loading) {
    _isLoading = loading;
    notifyListeners();
  }

  /// Posts to an admin-only edge function with the shared secret. Sensitive
  /// operations verify the caller's admin role server-side (adminUserId).
  Future<http.Response> _callAdminFunction(
    String url,
    Map<String, dynamic> body,
  ) async {
    return http
        .post(
          Uri.parse(url),
          headers: {
            'Content-Type': 'application/json',
            'apikey': SupabaseConfig.anonKey,
            'Authorization': 'Bearer ${SupabaseConfig.anonKey}',
            if (SupabaseConfig.pushSecret.isNotEmpty)
              'X-Push-Secret': SupabaseConfig.pushSecret,
          },
          body: jsonEncode(body),
        )
        .timeout(const Duration(seconds: 15));
  }

  // --- 1. Realtime Online Presence Tracker ---
  void _initPresenceTracker() {
    try {
      _presenceChannel = _client.channel('online-students');
      _presenceChannel?.onPresenceSync((_) {
        refreshOnlinePresence();
      }).subscribe();
    } catch (e) {
      debugPrint('Presence tracking init warning: $e');
    }
  }

  void refreshOnlinePresence() {
    if (_presenceChannel == null) return;
    try {
      final state = _presenceChannel!.presenceState();
      final List<AdminUserModel> active = [];
      final Set<String> seenIds = {};
      final List<String> missingIds = [];

      // Each entry is one connected socket; new app builds publish only
      // `user_id` so private profile fields aren't broadcast to other students.
      // Deduplicate by `user_id` so quick close/reopen overlaps or multiple
      // tabs never show duplicate cards or inflated online counts.
      for (final entry in state) {
        for (final presence in entry.presences) {
          final payload = Map<String, dynamic>.from(presence.payload);
          final rawId = (payload['user_id'] ?? payload['id'])?.toString().trim() ?? '';
          if (rawId.isEmpty || _deletedUserIds.contains(rawId) || !seenIds.add(rawId)) {
            continue;
          }

          final resolved = _findCachedUser(rawId);
          if (resolved != null) {
            if (!resolved.isDeleted) {
              active.add(resolved);
            }
            continue;
          }

          final fallback = AdminUserModel.fromMap(payload);
          if (!fallback.isDeleted) {
            active.add(fallback);
          }

          // Only fetch if we don't already have profile details and aren't fetching it.
          final hasDetails = payload.containsKey('email') && payload.containsKey('name');
          if (!hasDetails &&
              !_pendingPresenceLookups.contains(rawId) &&
              !missingIds.contains(rawId)) {
            missingIds.add(rawId);
          }
        }
      }

      _onlineUsers = active;
      notifyListeners();

      if (missingIds.isNotEmpty) {
        _fetchMissingPresenceProfiles(missingIds);
      }
    } catch (e) {
      debugPrint('Sync presence error: $e');
    }
  }

  AdminUserModel? _findCachedUser(String userId) {
    final cached = _presenceProfileCache[userId];
    if (cached != null) return cached;
    for (final u in _allUsers) {
      if (u.id == userId) {
        _presenceProfileCache[userId] = u;
        return u;
      }
    }
    for (final u in _admins) {
      if (u.id == userId) {
        _presenceProfileCache[userId] = u;
        return u;
      }
    }
    return null;
  }

  Future<void> _fetchMissingPresenceProfiles(List<String> userIds) async {
    _pendingPresenceLookups.addAll(userIds);
    try {
      final response = await _client
          .from('profiles')
          .select()
          .inFilter('user_id', userIds)
          .timeout(const Duration(seconds: 10));

      final rows = response as List<dynamic>;
      bool updated = false;
      for (final row in rows) {
        if (row is Map<String, dynamic>) {
          final user = AdminUserModel.fromMap(row);
          if (user.id.isNotEmpty && !_deletedUserIds.contains(user.id)) {
            _presenceProfileCache[user.id] = user;
            updated = true;
          }
        }
      }

      if (updated && _presenceChannel != null) {
        refreshOnlinePresence();
      }
    } catch (e) {
      debugPrint('Fetch missing presence profiles error: $e');
    } finally {
      _pendingPresenceLookups.removeAll(userIds);
    }
  }

  // --- 2. User & Student Lookup Management ---
  Future<void> fetchUsers({String? searchQuery}) async {
    _setLoading(true);
    try {
      var query = _client.from('profiles').select();
      if (searchQuery != null && searchQuery.isNotEmpty) {
        query = query.or('name.ilike.%$searchQuery%,email.ilike.%$searchQuery%,student_or_employee_id.ilike.%$searchQuery%');
      }

      dynamic response;
      try {
        response = await query
            .order('updated_at', ascending: false)
            .timeout(const Duration(seconds: 12));
      } catch (_) {
        response = await query
            .timeout(const Duration(seconds: 12));
      }

      final List<dynamic> data = response as List<dynamic>;

      _allUsers = data
          .map((json) => AdminUserModel.fromMap(json))
          .where((u) =>
              !_deletedUserIds.contains(u.id) &&
              !u.isDeleted &&
              u.role != 'deleted' &&
              !u.roles.contains('admin'))
          .toList();
    } catch (e) {
      debugPrint('Fetch users error: $e');
    } finally {
      _setLoading(false);
    }
  }

  /// Admin accounts (profiles carrying the `admin` role) — shown in the
  /// dedicated Admins tab instead of the user directory.
  Future<void> fetchAdmins() async {
    try {
      final response = await _client
          .from('profiles')
          .select()
          .contains('roles', ['admin'])
          .order('updated_at', ascending: false)
          .timeout(const Duration(seconds: 12));

      final List<dynamic> data = response as List<dynamic>;
      _admins = data
          .map((json) => AdminUserModel.fromMap(json))
          .where((u) => !_deletedUserIds.contains(u.id) && !u.isDeleted)
          .toList();
      notifyListeners();
    } catch (e) {
      debugPrint('Fetch admins error: $e');
      _admins = [];
      notifyListeners();
    }
  }

  Future<bool> toggleVerifyStudent(String userId, bool currentStatus) async {
    try {
      // Server-side with admin verification; anon clients cannot flip
      // verification flags directly anymore.
      final res = await _callAdminFunction(
        SupabaseConfig.adminActionsFunctionUrl,
        {
          'admin_user_id': adminUserId,
          'action': 'verify_student',
          'user_id': userId,
        },
      );
      if (res.statusCode != 200) {
        debugPrint('Toggle verify rejected: ${res.statusCode} ${res.body}');
        return false;
      }

      await fetchUsers();
      return true;
    } catch (e) {
      debugPrint('Toggle verify student error: $e');
      return false;
    }
  }

  Future<bool> updateUserRole(String userId, String newRole) async {
    try {
      final roleKey = newRole.toLowerCase();
      List<String> targetRoles = ['student'];
      if (roleKey == 'host' || roleKey == 'eventhost' || roleKey == 'event_host') {
        targetRoles = ['host'];
      } else if (roleKey == 'faculty') {
        targetRoles = ['faculty'];
      }

      // Server-side: the function re-verifies the caller's admin role before
      // granting anything. Anon clients can no longer mutate roles at all
      // (see guard_profiles_roles trigger).
      final res = await _callAdminFunction(
        SupabaseConfig.adminActionsFunctionUrl,
        {
          'admin_user_id': adminUserId,
          'action': 'set_roles',
          'user_id': userId,
          'roles': targetRoles,
        },
      );
      if (res.statusCode != 200) {
        debugPrint('Update user role rejected: ${res.statusCode} ${res.body}');
        return false;
      }

      await fetchUsers();
      return true;
    } catch (e) {
      debugPrint('Update user role error: $e');
      return false;
    }
  }

  Future<bool> removeUserRoleWithNotice(String userId, String userName) async {
    try {
      // 1. Revert user role to student — server-side with admin verification.
      final res = await _callAdminFunction(
        SupabaseConfig.adminActionsFunctionUrl,
        {
          'admin_user_id': adminUserId,
          'action': 'set_roles',
          'user_id': userId,
          'roles': ['student'],
        },
      );
      if (res.statusCode != 200) {
        debugPrint('Remove user role rejected: ${res.statusCode} ${res.body}');
        return false;
      }

      // 2. Dispatch push notification to user
      try {
        final push = await http.post(
          Uri.parse(SupabaseConfig.pushFunctionUrl),
          headers: {
            'Content-Type': 'application/json',
            'apikey': SupabaseConfig.anonKey,
            'Authorization': 'Bearer ${SupabaseConfig.anonKey}',
            if (SupabaseConfig.pushSecret.isNotEmpty)
              'X-Push-Secret': SupabaseConfig.pushSecret,
          },
          body: jsonEncode({
            'post_id': 'role_removal_${DateTime.now().millisecondsSinceEpoch}',
            'title': 'Role Status Updated',
            'body': 'Your role has been removed, you can contact if you have any query.',
            'recipient_user_id': userId,
            'category': 'personal',
            'type': 'role_removal',
          }),
        );
        if (push.statusCode < 200 || push.statusCode >= 300) {
          debugPrint('Role removal push failed: ${push.statusCode} ${push.body}');
        }
      } catch (e) {
        debugPrint('Push role removal notice error: $e');
      }

      await fetchUsers();
      return true;
    } catch (e) {
      debugPrint('Remove user role error: $e');
      return false;
    }
  }

  Future<bool> toggleBanUser(String userId, bool targetBannedState) async {
    try {
      // Server-side ban/unban: the function re-verifies the caller's admin
      // role before touching roles (guard_profiles_roles trigger blocks anon
      // writes entirely).
      final res = await _callAdminFunction(
        SupabaseConfig.adminActionsFunctionUrl,
        {
          'admin_user_id': adminUserId,
          'action': targetBannedState ? 'ban' : 'unban',
          'user_id': userId,
        },
      );
      if (res.statusCode != 200) {
        debugPrint('Toggle ban rejected: ${res.statusCode} ${res.body}');
        return false;
      }

      if (targetBannedState) {
        // Dispatch Ban push notification
        try {
          final push = await http.post(
            Uri.parse(SupabaseConfig.pushFunctionUrl),
            headers: {
              'Content-Type': 'application/json',
              if (SupabaseConfig.pushSecret.isNotEmpty)
                'X-Push-Secret': SupabaseConfig.pushSecret,
            },
            body: jsonEncode({
              'post_id': 'ban_${DateTime.now().millisecondsSinceEpoch}',
              'title': 'Account Suspended 🚫',
              'body': 'Your account has been suspended by Administrator. You cannot access features until resolved.',
              'recipient_user_id': userId,
              'category': 'personal',
              'type': 'account_ban',
            }),
          );
          if (push.statusCode < 200 || push.statusCode >= 300) {
            debugPrint('Ban push failed: ${push.statusCode} ${push.body}');
          }
        } catch (e) {
          debugPrint('Push ban notice error: $e');
        }
      } else {
        // Dispatch Unban push notification
        try {
          final push = await http.post(
            Uri.parse(SupabaseConfig.pushFunctionUrl),
            headers: {
              'Content-Type': 'application/json',
              if (SupabaseConfig.pushSecret.isNotEmpty)
                'X-Push-Secret': SupabaseConfig.pushSecret,
            },
            body: jsonEncode({
              'post_id': 'unban_${DateTime.now().millisecondsSinceEpoch}',
              'title': 'Account Restored! 🎉',
              'body': 'Your account has been unbanned by Administrator. You now have full access to StudentHub.',
              'recipient_user_id': userId,
              'category': 'personal',
              'type': 'account_unban',
            }),
          );
          if (push.statusCode < 200 || push.statusCode >= 300) {
            debugPrint('Unban push failed: ${push.statusCode} ${push.body}');
          }
        } catch (e) {
          debugPrint('Push unban notice error: $e');
        }
      }

      // Update local state immediately
      final index = _allUsers.indexWhere((u) => u.id == userId);
      if (index != -1) {
        final old = _allUsers[index];
        _allUsers[index] = AdminUserModel(
          id: old.id,
          email: old.email,
          fullName: old.fullName,
          avatarUrl: old.avatarUrl,
          role: targetBannedState ? 'banned' : 'student',
          studentId: old.studentId,
          branch: old.branch,
          year: old.year,
          mobileNumber: old.mobileNumber,
          isVerifiedStudent: old.isVerifiedStudent,
          isBanned: targetBannedState,
          isDeleted: old.isDeleted,
          lastSeen: old.lastSeen,
          createdAt: old.createdAt,
        );
        notifyListeners();
      }

      await fetchUsers();
      return true;
    } catch (e) {
      debugPrint('Toggle ban user error: $e');
      return false;
    }
  }

  Future<bool> deleteUser(String userId) async {
    // Permanent server-side deletion runs through the delete-user Edge
    // Function (service role): it removes device tokens, form submissions,
    // role requests, the user's posts, push log entries, reports and finally
    // the profile row (cascading password credentials). The function now also
    // verifies the caller's admin role before deleting. The local UI list is
    // only updated AFTER the server confirms.
    try {
      final res = await _callAdminFunction(
        SupabaseConfig.deleteUserFunctionUrl,
        {
          'user_id': userId,
          'admin_user_id': adminUserId,
        },
      );

      if (res.statusCode != 200) {
        debugPrint('Delete user rejected: ${res.statusCode} ${res.body}');
        return false;
      }

      _deletedUserIds.add(userId);
      _allUsers.removeWhere((u) => u.id == userId);
      _presenceProfileCache.remove(userId);
      _onlineUsers.removeWhere((u) => u.id == userId);
      notifyListeners();
      await fetchUsers();
      return true;
    } catch (e) {
      debugPrint('Delete user error: $e');
      return false;
    }
  }

  // --- 3. Role Approval Requests Queue ---
  Future<void> fetchRoleRequests() async {
    _setLoading(true);
    try {
      final response = await _client
          .from('role_requests')
          .select()
          .order('submitted_at', ascending: false)
          .timeout(const Duration(seconds: 12));

      final List<dynamic> data = response as List<dynamic>;
      _roleRequests = data
          .map((json) => RoleRequestModel.fromMap(json))
          .where((r) => !_deletedUserIds.contains(r.userId))
          .toList();
    } catch (e) {
      debugPrint('Fetch role requests error: $e');
      _roleRequests = [];
    } finally {
      _setLoading(false);
    }
  }

  Future<bool> reviewRoleRequest({
    required String requestId,
    required String userId,
    required String targetRole,
    required bool approve,
    String? note,
  }) async {
    try {
      // Server-side review: the function verifies the caller's admin role,
      // updates the request status, and seeds the granted role into the
      // applicant's profiles row (creating it if the applicant has none).
      final res = await _callAdminFunction(
        SupabaseConfig.reviewRoleFunctionUrl,
        {
          'request_id': requestId,
          'admin_user_id': adminUserId,
          'status': approve ? 'approved' : 'rejected',
          'notes': note,
        },
      );
      if (res.statusCode != 200) {
        debugPrint('Review role request rejected: ${res.statusCode} ${res.body}');
        return false;
      }

      await fetchRoleRequests();
      await fetchUsers();
      return true;
    } catch (e) {
      debugPrint('Review role request error: $e');
      return false;
    }
  }

  // --- 4. Content Moderation & Announcements ---
  Future<void> fetchReportedContent() async {
    _setLoading(true);
    try {
      final res = await _callAdminFunction(
        SupabaseConfig.reportedPostsFunctionUrl,
        {
          'action': 'list',
          'admin_user_id': adminUserId,
        },
      );
      if (res.statusCode != 200) {
        debugPrint('Fetch reported content rejected: ${res.statusCode} ${res.body}');
        _reportedPosts = [];
        return;
      }

      final decoded = jsonDecode(res.body) as Map<String, dynamic>;
      final List<dynamic> data = (decoded['reports'] as List?) ?? const [];
      _reportedPosts = data
          .whereType<Map>()
          .map((json) => ReportedContentModel.fromMap(Map<String, dynamic>.from(json)))
          .toList();
    } catch (e) {
      debugPrint('Fetch reported content error: $e');
      _reportedPosts = [];
    } finally {
      _setLoading(false);
    }
  }

  Future<bool> _updateReportStatus(String reportId, String status) async {
    final res = await _callAdminFunction(
      SupabaseConfig.reportedPostsFunctionUrl,
      {
        'action': 'update_status',
        'admin_user_id': adminUserId,
        'report_id': reportId,
        'status': status,
      },
    );
    if (res.statusCode != 200) {
      debugPrint('Report status update rejected: ${res.statusCode} ${res.body}');
      return false;
    }
    return true;
  }

  Future<bool> deletePost(String postId, String reportId) async {
    try {
      // Server-side moderation delete: the function verifies the caller's
      // admin role before deleting (anon clients cannot delete posts directly
      // via the client anymore).
      final res = await _callAdminFunction(
        SupabaseConfig.deleteFunctionUrl,
        {
          'post_id': postId,
          'admin_user_id': adminUserId,
        },
      );
      if (res.statusCode != 200) {
        debugPrint('Moderation delete rejected: ${res.statusCode} ${res.body}');
        return false;
      }

      await _updateReportStatus(reportId, 'resolved');
      await fetchReportedContent();
      return true;
    } catch (e) {
      debugPrint('Delete post error: $e');
      return false;
    }
  }

  Future<bool> dismissReport(String reportId) async {
    try {
      final ok = await _updateReportStatus(reportId, 'dismissed');
      if (!ok) return false;
      await fetchReportedContent();
      return true;
    } catch (e) {
      debugPrint('Dismiss report error: $e');
      return false;
    }
  }

  Future<bool> warnAuthor({
    required String authorId,
    required String authorName,
    required String reportId,
    required String warningMessage,
    bool markResolved = false,
  }) async {
    try {
      final notifId = 'warn_${DateTime.now().millisecondsSinceEpoch}';
      final title = '⚠️ Moderation Warning';

      if (authorId.trim().isNotEmpty) {
        try {
          await _client.from('broadcasts').upsert({
            'id': notifId,
            'title': title,
            'body': warningMessage,
            'branch': 'USER:$authorId',
            'year': 'ALL',
            'author_name': 'Admin',
            'created_at': DateTime.now().toUtc().toIso8601String(),
          });
        } catch (dbErr) {
          debugPrint('Saving warning to broadcasts error: $dbErr');
        }

        try {
          final channel =
              _broadcastChannel ?? (_client.channel('public:posts')..subscribe());
          await channel.sendBroadcastMessage(
            event: 'admin_broadcast',
            payload: {
              'id': notifId,
              'title': title,
              'body': warningMessage,
              'category': 'announcement',
              'target_user_id': authorId,
              'created_at': DateTime.now().toUtc().toIso8601String(),
            },
          );
        } catch (rtErr) {
          debugPrint('Realtime warning broadcast error: $rtErr');
        }

        try {
          await http
              .post(
                Uri.parse(SupabaseConfig.pushFunctionUrl),
                headers: {
                  'Content-Type': 'application/json',
                  if (SupabaseConfig.pushSecret.isNotEmpty)
                    'X-Push-Secret': SupabaseConfig.pushSecret,
                },
                body: jsonEncode({
                  'post_id': notifId,
                  'title': title,
                  'body': warningMessage,
                  'category': 'announcement',
                  'author_id': 'admin_official',
                  'device_id': 'admin_panel',
                  'type': 'moderation_warning',
                  'recipient_user_id': authorId,
                  'skip_sender_device': false,
                }),
              )
              .timeout(const Duration(seconds: 10));
        } catch (pushErr) {
          debugPrint('Warning push error: $pushErr');
        }
      }

      await _updateReportStatus(reportId, markResolved ? 'resolved' : 'warned');
      await fetchReportedContent();
      return true;
    } catch (e) {
      debugPrint('Warn author error: $e');
      return false;
    }
  }

  Future<bool> warnAndDeletePost({
    required String postId,
    required String reportId,
    required String authorId,
    required String authorName,
    required String warningMessage,
  }) async {
    final warned = await warnAuthor(
      authorId: authorId,
      authorName: authorName,
      reportId: reportId,
      warningMessage: warningMessage,
      markResolved: true,
    );
    final deleted = await deletePost(postId, reportId);
    return warned && deleted;
  }

  // --- 5. Broadcast Push Announcements (Push Notification & In-App Bell) ---
  Future<bool> sendBroadcastAnnouncement({
    required String title,
    required String body,
    String? targetBranch,
    String? targetYear,
    String? customId,
  }) async {
    try {
      final notifId = customId ?? 'announcement_${DateTime.now().millisecondsSinceEpoch}';

      // 1. Directly insert into Supabase 'broadcasts' table so in-app bell notification always has it!
      try {
        await _client.from('broadcasts').upsert({
          'id': notifId,
          'title': title,
          'body': body,
          'branch': targetBranch ?? 'ALL',
          'year': targetYear ?? 'ALL',
          'author_name': 'Admin',
          'created_at': DateTime.now().toUtc().toIso8601String(),
        });
      } catch (dbErr) {
        debugPrint('Saving broadcast to database error: $dbErr');
      }

      // 2. Send instant Realtime broadcast so active mobile apps show it in the notification bell immediately
      try {
        final channel = _broadcastChannel ?? (_client.channel('public:posts')..subscribe());
        await channel.sendBroadcastMessage(
          event: 'admin_broadcast',
          payload: {
            'id': notifId,
            'title': title,
            'body': body,
            'branch': targetBranch ?? 'ALL',
            'year': targetYear ?? 'ALL',
            'category': 'announcement',
            'created_at': DateTime.now().toUtc().toIso8601String(),
          },
        );
      } catch (rtErr) {
        debugPrint('Realtime broadcast error: $rtErr');
      }

      // 3. Send push notification via Supabase Edge Function without posting to feed
      final res = await http.post(
        Uri.parse(SupabaseConfig.pushFunctionUrl),
        headers: {
          'Content-Type': 'application/json',
          if (SupabaseConfig.pushSecret.isNotEmpty)
            'X-Push-Secret': SupabaseConfig.pushSecret,
        },
        body: jsonEncode({
          'post_id': notifId,
          'title': title,
          'body': body,
          'category': 'announcement',
          'author_id': 'admin_official',
          'device_id': 'admin_panel',
          'type': notifId.startsWith('announcement_update_') ? 'app_update' : 'announcement',
          'skip_sender_device': false,
          'target_branch': targetBranch ?? 'ALL',
          'target_year': targetYear ?? 'ALL',
        }),
      ).timeout(const Duration(seconds: 10));

      debugPrint('Push Edge Function status: ${res.statusCode} ${res.body}');
      if (res.statusCode < 200 || res.statusCode >= 300) {
        // Even if edge push had an issue, database insertion succeeded
        return true;
      }
      return true;
    } catch (e) {
      debugPrint('Broadcast notification error: $e');
      return false;
    }
  }

  // --- 6. Admin Password Reset / Wipe ---
  Future<({bool success, String message})> adminResetUserPassword({
    required String email,
    String? userId,
    String? newPassword,
    bool clearPassword = false,
  }) async {
    try {
      final action = clearPassword ? 'admin_clear_password' : 'admin_reset_password';
      final res = await _callAdminFunction(
        SupabaseConfig.accountCredentialsFunctionUrl,
        {
          'action': action,
          'email': email,
          if (userId != null && userId.isNotEmpty) 'user_id': userId,
          'password': newPassword ?? '123456',
          'device_id': 'admin_panel',
        },
      );

      if (res.statusCode >= 200 && res.statusCode < 300) {
        final data = jsonDecode(res.body);
        return (
          success: true,
          message: data['message']?.toString() ?? 'Password updated successfully.',
        );
      } else {
        String serverMsg = 'Server responded with code ${res.statusCode}';
        try {
          final data = jsonDecode(res.body);
          if (data['error'] != null) serverMsg = data['error'].toString();
        } catch (_) {}
        return (
          success: false,
          message: serverMsg,
        );
      }
    } catch (e) {
      debugPrint('adminResetUserPassword error: $e');
      return (success: false, message: e.toString());
    }
  }

  /// Aggregates post, appreciation, and form submission metrics from Supabase
  /// for the Analytics tab. User demographic breakdowns are derived from
  /// [allUsers] in memory.
  Future<void> fetchAnalytics() async {
    _isLoadingAnalytics = true;
    notifyListeners();
    try {
      List<Map<String, dynamic>> postsList = [];
      try {
        final postsRes = await _client
            .from('posts')
            .select('id, category, like_count, created_at');
        postsList =
            (postsRes as List<dynamic>).cast<Map<String, dynamic>>();
      } catch (e) {
        debugPrint('fetchAnalytics posts error: $e');
      }

      List<Map<String, dynamic>> subsList = [];
      try {
        final submissionsRes = await _callAdminFunction(
          SupabaseConfig.formSubmissionsFunctionUrl,
          {
            'action': 'analytics',
            'admin_user_id': adminUserId,
          },
        );
        if (submissionsRes.statusCode == 200) {
          final decoded = jsonDecode(submissionsRes.body) as Map<String, dynamic>;
          subsList = ((decoded['submissions'] as List?) ?? const [])
              .whereType<Map>()
              .map((r) => Map<String, dynamic>.from(r))
              .toList();
        }
      } catch (e) {
        debugPrint('fetchAnalytics submissions error: $e');
      }

      int totalLikes = 0;
      final Map<String, int> postsByCategory = {};
      final Map<String, int> dailyPosts = {};
      final now = DateTime.now();

      for (int i = 6; i >= 0; i--) {
        final d = now.subtract(Duration(days: i));
        final key = '${d.month.toString().padLeft(2, '0')}/${d.day.toString().padLeft(2, '0')}';
        dailyPosts[key] = 0;
      }

      final List<AnalyticsPostRecord> postRecords = [];
      final List<DateTime> submissionTimestamps = [];

      for (final p in postsList) {
        final likes = (p['like_count'] as num?)?.toInt() ?? 0;
        totalLikes += likes;
        final cat = (p['category']?.toString() ?? 'other').trim();
        final label = cat.isEmpty ? 'other' : cat;
        postsByCategory[label] = (postsByCategory[label] ?? 0) + 1;

        final createdRaw = p['created_at']?.toString();
        final createdAt = createdRaw != null ? DateTime.tryParse(createdRaw)?.toLocal() : null;
        if (createdAt != null) {
          final key =
              '${createdAt.month.toString().padLeft(2, '0')}/${createdAt.day.toString().padLeft(2, '0')}';
          if (dailyPosts.containsKey(key)) {
            dailyPosts[key] = (dailyPosts[key] ?? 0) + 1;
          }
        }
        postRecords.add(
          AnalyticsPostRecord(
            category: label,
            likeCount: likes,
            createdAt: createdAt,
          ),
        );
      }

      int submissionsLast7Days = 0;
      final sevenDaysAgo = now.subtract(const Duration(days: 7));
      for (final s in subsList) {
        final createdRaw = s['submitted_at']?.toString();
        final createdAt = createdRaw != null ? DateTime.tryParse(createdRaw)?.toLocal() : null;
        if (createdAt != null) {
          submissionTimestamps.add(createdAt);
          if (createdAt.isAfter(sevenDaysAgo)) {
            submissionsLast7Days++;
          }
        }
      }

      _analyticsSummary = AdminAnalyticsSummary(
        totalPosts: postsList.length,
        totalLikes: totalLikes,
        totalFormSubmissions: subsList.length,
        submissionsLast7Days: submissionsLast7Days,
        postsByCategory: postsByCategory,
        dailyPosts: dailyPosts,
        postRecords: postRecords,
        submissionTimestamps: submissionTimestamps,
        refreshedAt: now,
      );
    } catch (e) {
      debugPrint('fetchAnalytics error: $e');
    } finally {
      _isLoadingAnalytics = false;
      notifyListeners();
    }
  }

  List<Map<String, dynamic>> _supportQueries = [];
  List<Map<String, dynamic>> get supportQueries => _supportQueries;
  int get pendingQueriesCount =>
      _supportQueries.where((q) => q['status'] == 'pending').length;

  Future<void> fetchSupportQueries() async {
    try {
      final res = await _client
          .from('support_queries')
          .select()
          .order('created_at', ascending: false)
          .limit(150);
      _supportQueries = (res as List<dynamic>).cast<Map<String, dynamic>>();
      notifyListeners();
    } catch (e) {
      debugPrint('fetchSupportQueries error: $e');
    }
  }

  /// Sends a direct in-app + OS push message to a specific user/device
  /// (never broadcast to all users).
  Future<bool> sendDirectUserMessage({
    String? userId,
    String? targetDeviceId,
    required String title,
    required String body,
  }) async {
    final cleanUserId = (userId ?? '').trim();
    final cleanDeviceId = (targetDeviceId ?? '').trim();
    if (cleanUserId.isEmpty && cleanDeviceId.isEmpty) {
      return false;
    }
    try {
      final notifId = 'dm_${DateTime.now().millisecondsSinceEpoch}';
      if (cleanUserId.isNotEmpty) {
        await _client.from('broadcasts').upsert({
          'id': notifId,
          'title': title,
          'body': body,
          'branch': 'USER:$cleanUserId',
          'year': 'ALL',
          'target_user_id': cleanUserId,
          'author_name': 'Admin',
          'created_at': DateTime.now().toUtc().toIso8601String(),
        });
      }

      await http.post(
        Uri.parse(SupabaseConfig.pushFunctionUrl),
        headers: {
          'Content-Type': 'application/json',
          if (SupabaseConfig.pushSecret.isNotEmpty)
            'X-Push-Secret': SupabaseConfig.pushSecret,
        },
        body: jsonEncode({
          'post_id': notifId,
          'title': title,
          'body': body,
          'category': 'announcement',
          'author_id': 'admin_official',
          'device_id': 'admin_panel',
          'type': 'direct_message',
          if (cleanUserId.isNotEmpty) 'recipient_user_id': cleanUserId,
          if (cleanDeviceId.isNotEmpty) 'target_device_id': cleanDeviceId,
          'skip_sender_device': false,
        }),
      ).timeout(const Duration(seconds: 10));
      return true;
    } catch (e) {
      debugPrint('sendDirectUserMessage error: $e');
      return false;
    }
  }

  Future<bool> replyToSupportQuery({
    required String queryId,
    String? userId,
    String? targetDeviceId,
    required String title,
    required String body,
    bool markResolved = true,
  }) async {
    final sent = await sendDirectUserMessage(
      userId: userId,
      targetDeviceId: targetDeviceId,
      title: title,
      body: body,
    );
    await _client.from('support_queries').update({
      'admin_reply': '$title: $body',
      'replied_at': DateTime.now().toUtc().toIso8601String(),
      if (markResolved) 'status': 'resolved',
    }).eq('id', queryId);
    await fetchSupportQueries();
    return sent;
  }

  Future<void> updateSupportQueryStatus(String queryId, String status) async {
    await _client
        .from('support_queries')
        .update({'status': status})
        .eq('id', queryId);
    await fetchSupportQueries();
  }

  @override
  void dispose() {
    _presenceChannel?.unsubscribe();
    _broadcastChannel?.unsubscribe();
    super.dispose();
  }
}

class AnalyticsPostRecord {
  final String category;
  final int likeCount;
  final DateTime? createdAt;

  const AnalyticsPostRecord({
    required this.category,
    required this.likeCount,
    required this.createdAt,
  });
}

class AdminAnalyticsSummary {
  final int totalPosts;
  final int totalLikes;
  final int totalFormSubmissions;
  final int submissionsLast7Days;
  final Map<String, int> postsByCategory;
  final Map<String, int> dailyPosts;
  final List<AnalyticsPostRecord> postRecords;
  final List<DateTime> submissionTimestamps;
  final DateTime refreshedAt;

  const AdminAnalyticsSummary({
    required this.totalPosts,
    required this.totalLikes,
    required this.totalFormSubmissions,
    required this.submissionsLast7Days,
    required this.postsByCategory,
    required this.dailyPosts,
    this.postRecords = const [],
    this.submissionTimestamps = const [],
    required this.refreshedAt,
  });
}
