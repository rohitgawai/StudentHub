import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:flutter/foundation.dart';

import '../models/post_model.dart';
import 'push_service.dart';

/// Parsed destination from a StudentHub HTTPS App Link or `studenthub://` URI.
class DeepLinkTarget {
  final String postId;
  final bool isEvent;

  const DeepLinkTarget({
    required this.postId,
    required this.isEvent,
  });
}

/// Handles incoming Android App Links (`https://studenthub-campus.vercel.app/...`)
/// and custom scheme links (`studenthub://post/<id>` or `studenthub://event/<id>`).
class DeepLinkService {
  DeepLinkService._();
  static final DeepLinkService instance = DeepLinkService._();

  final AppLinks _appLinks = AppLinks();
  StreamSubscription<Uri>? _subscription;
  bool _initialized = false;

  /// Pure URI parser exposed for unit testing.
  static DeepLinkTarget? parseUri(Uri uri) {
    final scheme = uri.scheme.toLowerCase();
    final host = uri.host.toLowerCase();
    final segments =
        uri.pathSegments.where((s) => s.trim().isNotEmpty).toList();

    // Custom scheme: studenthub://post/<id>, /event/<id>, or /gallery/<id>
    if (scheme == 'studenthub') {
      if ((host == 'post' || host == 'event' || host == 'gallery') &&
          segments.isNotEmpty) {
        final id = Uri.decodeComponent(segments.first).trim();
        if (id.isNotEmpty) {
          return DeepLinkTarget(postId: id, isEvent: host == 'event');
        }
      }
      return null;
    }

    // HTTPS / HTTP App Link: https://<host>/post/<id>, /event/<id>, or /gallery/<id>
    if (scheme == 'https' || scheme == 'http') {
      if (segments.length >= 2) {
        final type = segments[0].toLowerCase();
        if (type == 'post' || type == 'event' || type == 'gallery') {
          final id = Uri.decodeComponent(segments[1]).trim();
          if (id.isNotEmpty) {
            return DeepLinkTarget(postId: id, isEvent: type == 'event');
          }
        }
      }
    }

    return null;
  }

  /// Starts listening for cold-start and warm-start deep links.
  Future<void> init() async {
    if (_initialized || kIsWeb) return;
    _initialized = true;

    try {
      final initialUri = await _appLinks.getInitialLink();
      if (initialUri != null) {
        _handleUri(initialUri);
      }
    } catch (e) {
      debugPrint('StudentHub: initial deep link failed: $e');
    }

    _subscription = _appLinks.uriLinkStream.listen(
      _handleUri,
      onError: (Object err) {
        debugPrint('StudentHub: deep link stream error: $err');
      },
    );
  }

  void _handleUri(Uri uri) {
    final target = parseUri(uri);
    if (target == null) return;

    PushService.instance.openCategory.value =
        target.isEvent ? PostCategory.event : PostCategory.announcement;
    PushService.instance.targetPostId.value = target.postId;
  }

  Future<void> dispose() async {
    await _subscription?.cancel();
    _subscription = null;
    _initialized = false;
  }
}
