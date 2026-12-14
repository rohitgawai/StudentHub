import 'dart:async';

import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// Lightweight wrapper around [FirebaseAnalytics] (Google Analytics 4).
///
/// Safe to call from anywhere in the app—including before Firebase finishes
/// initializing or on unsupported desktop/test targets—because all calls
/// no-op gracefully when analytics is not active.
class AnalyticsService {
  AnalyticsService._();
  static final AnalyticsService instance = AnalyticsService._();

  FirebaseAnalytics? _analytics;
  bool _initialized = false;

  late final NavigatorObserver observer = _AnalyticsRouteObserver(this);

  bool get _isSupportedPlatform {
    if (kIsWeb) return true;
    return defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS ||
        defaultTargetPlatform == TargetPlatform.macOS;
  }

  /// Initializes Firebase Analytics after (or alongside) [PushService].
  Future<void> init() async {
    if (_initialized || !_isSupportedPlatform) return;
    try {
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp();
      }
      final analytics = FirebaseAnalytics.instance;
      await analytics.setAnalyticsCollectionEnabled(true);
      _analytics = analytics;
      _initialized = true;
    } catch (e) {
      debugPrint('StudentHub: analytics init skipped: $e');
    }
  }

  /// Associates subsequent events with the signed-in user and campus metadata.
  Future<void> setUser({
    required String userId,
    String? role,
    String? department,
    String? year,
  }) async {
    final analytics = _analytics;
    if (analytics == null || userId.isEmpty) return;
    try {
      await analytics.setUserId(id: userId);
      if (role != null && role.isNotEmpty) {
        await analytics.setUserProperty(name: 'user_role', value: role);
      }
      if (department != null && department.isNotEmpty) {
        await analytics.setUserProperty(name: 'department', value: department);
      }
      if (year != null && year.isNotEmpty) {
        await analytics.setUserProperty(name: 'academic_year', value: year);
      }
    } catch (e) {
      debugPrint('StudentHub: analytics setUser failed: $e');
    }
  }

  /// Clears user identity on logout.
  Future<void> clearUser() async {
    final analytics = _analytics;
    if (analytics == null) return;
    try {
      await analytics.setUserId(id: null);
    } catch (e) {
      debugPrint('StudentHub: analytics clearUser failed: $e');
    }
  }

  /// Logs a screen view (used for both route pushes and bottom-nav tab switches).
  Future<void> logScreen(String screenName) async {
    final analytics = _analytics;
    if (analytics == null || screenName.isEmpty) return;
    try {
      await analytics.logScreenView(screenName: screenName);
    } catch (e) {
      debugPrint('StudentHub: analytics logScreen failed: $e');
    }
  }

  /// Logs a custom GA4 event with optional primitive parameters.
  Future<void> logEvent(
    String name, {
    Map<String, Object>? parameters,
  }) async {
    final analytics = _analytics;
    if (analytics == null || name.isEmpty) return;
    try {
      await analytics.logEvent(name: name, parameters: parameters);
    } catch (e) {
      debugPrint('StudentHub: analytics logEvent($name) failed: $e');
    }
  }
}

class _AnalyticsRouteObserver extends NavigatorObserver {
  _AnalyticsRouteObserver(this._service);

  final AnalyticsService _service;

  void _sendScreenView(Route<dynamic>? route) {
    final name = route?.settings.name;
    if (name != null && name.isNotEmpty) {
      unawaited(_service.logScreen(name));
    }
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didPush(route, previousRoute);
    _sendScreenView(route);
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    super.didReplace(newRoute: newRoute, oldRoute: oldRoute);
    _sendScreenView(newRoute);
  }
}
