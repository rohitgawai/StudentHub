import 'package:flutter_test/flutter_test.dart';
import 'package:student_hub/config/app_config.dart';
import 'package:student_hub/services/deep_link_service.dart';

void main() {
  group('AppConfig.postShareUrl', () {
    test('builds post URL by default', () {
      expect(
        AppConfig.postShareUrl('abc-123'),
        '${AppConfig.shareBaseUrl}/post/abc-123',
      );
    });

    test('builds event URL when isEvent is true', () {
      expect(
        AppConfig.postShareUrl('evt-99', isEvent: true),
        '${AppConfig.shareBaseUrl}/event/evt-99',
      );
    });

    test('builds gallery URL when isGallery is true', () {
      expect(
        AppConfig.postShareUrl('gal-7', isGallery: true),
        '${AppConfig.shareBaseUrl}/gallery/gal-7',
      );
    });

    test('URL-encodes special characters in postId', () {
      expect(
        AppConfig.postShareUrl('post 1/2'),
        '${AppConfig.shareBaseUrl}/post/post%201%2F2',
      );
    });
  });

  group('DeepLinkService.parseUri', () {
    test('parses HTTPS post App Link', () {
      final target = DeepLinkService.parseUri(
        Uri.parse('https://studenthub-campus.vercel.app/post/post_123'),
      );
      expect(target, isNotNull);
      expect(target!.postId, 'post_123');
      expect(target.isEvent, isFalse);
    });

    test('parses HTTPS event App Link with trailing slash', () {
      final target = DeepLinkService.parseUri(
        Uri.parse('https://studenthub-campus.vercel.app/event/evt_456/'),
      );
      expect(target, isNotNull);
      expect(target!.postId, 'evt_456');
      expect(target.isEvent, isTrue);
    });

    test('parses custom studenthub:// post and event URIs', () {
      final postTarget = DeepLinkService.parseUri(
        Uri.parse('studenthub://post/p1'),
      );
      expect(postTarget?.postId, 'p1');
      expect(postTarget?.isEvent, isFalse);

      final eventTarget = DeepLinkService.parseUri(
        Uri.parse('studenthub://event/e2'),
      );
      expect(eventTarget?.postId, 'e2');
      expect(eventTarget?.isEvent, isTrue);

      final galleryTarget = DeepLinkService.parseUri(
        Uri.parse('studenthub://gallery/g3'),
      );
      expect(galleryTarget?.postId, 'g3');
      expect(galleryTarget?.isEvent, isFalse);

      final galleryHttpsTarget = DeepLinkService.parseUri(
        Uri.parse('https://studenthub-campus.vercel.app/gallery/g4'),
      );
      expect(galleryHttpsTarget?.postId, 'g4');
      expect(galleryHttpsTarget?.isEvent, isFalse);
    });

    test('returns null for unrelated or incomplete URIs', () {
      expect(
        DeepLinkService.parseUri(
          Uri.parse('https://studenthub-campus.vercel.app/'),
        ),
        isNull,
      );
      expect(
        DeepLinkService.parseUri(
          Uri.parse('https://studenthub-campus.vercel.app/post/'),
        ),
        isNull,
      );
      expect(
        DeepLinkService.parseUri(Uri.parse('studenthub://profile/123')),
        isNull,
      );
    });
  });
}
