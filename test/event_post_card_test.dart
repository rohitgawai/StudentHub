import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:student_hub/config/app_config.dart';
import 'package:student_hub/models/post_model.dart';
import 'package:student_hub/models/user_model.dart';
import 'package:student_hub/services/mock_data_service.dart';
import 'package:student_hub/widgets/banner_image_crop_dialog.dart';
import 'package:student_hub/widgets/feed_status_overlay.dart';
import 'package:student_hub/widgets/post_card.dart';

void main() {
  final config = AppConfig.defaultConfig();

  // 1x1 transparent PNG
  final samplePngBytes = Uint8List.fromList(
    base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
    ),
  );

  Widget wrapCard(PostModel post) {
    return ChangeNotifierProvider<MockDataService>(
      create: (_) => MockDataService(),
      child: MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: PostCard(
              post: post,
              config: config,
              isSaved: false,
              isRegistered: false,
            ),
          ),
        ),
      ),
    );
  }

  testWidgets(
    'Event & Workshop post renders compact 3-column info bar and 2.8:1 banner',
    (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final eventPost = PostModel(
        id: 'evt-compact-1',
        title: 'TECHयुग 2K26',
        description: 'Project exhibition & competition.',
        category: PostCategory.event,
        department: 'Computer Science & Engineering',
        authorId: 'u-1',
        authorName: 'Vedant Tawade',
        authorRole: UserRole.eventHost,
        timestamp: DateTime(2026, 11, 22, 9, 0),
        imageUrl: 'assets/images/techyug_2k26.jpg',
        venue: 'MIT CSN Campus',
        eventDate: DateTime(2026, 11, 24, 10, 0),
        maxParticipants: 120,
        registeredUserIds: const ['u-2', 'u-3', 'u-4', 'u-5'],
      );

      await tester.pumpWidget(wrapCard(eventPost));

      // Compact 3-column event info bar
      expect(find.text('24 Nov 2026'), findsOneWidget);
      expect(find.text('10:00 am'), findsOneWidget);
      expect(find.text('MIT CSN Campus'), findsOneWidget);
      expect(find.text('4 / 120'), findsOneWidget);
      expect(find.text('Seats Available'), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsOneWidget);

      // Banner image should be compact (height <= 165)
      final bannerFinder = find.ancestor(
        of: find.text('Zoom'),
        matching: find.byType(SizedBox),
      );
      expect(bannerFinder, findsWidgets);
      final bannerSize = tester.getSize(bannerFinder.first);
      expect(bannerSize.height, lessThanOrEqualTo(165.0));
      expect(bannerSize.width / bannerSize.height, closeTo(2.8, 0.2));
    },
  );

  testWidgets(
    'BannerImageCropScreen renders clean full-image crop UI for Events',
    (tester) async {
      BannerCropResult? result;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () async {
                  result = await showBannerImageCropDialog(
                    context,
                    imageBytes: samplePngBytes,
                    fileName: 'poster.png',
                    aspectRatio: 2.8,
                  );
                },
                child: const Text('Open Cropper'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Cropper'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Crop & Adjust'), findsOneWidget);
      expect(find.text('Event Banner (1400×500)'), findsOneWidget);
      expect(find.text('Apply Banner'), findsOneWidget);
      expect(
        find.text('Drag corners to resize • Drag inside to reposition'),
        findsOneWidget,
      );
      expect(find.text('Rotate'), findsNothing);
      expect(find.text('Flip'), findsNothing);
      expect(find.text('Grid'), findsNothing);
      expect(find.text('Reset'), findsNothing);
      expect(find.text('Use Original'), findsNothing);
      expect(find.byType(Slider), findsNothing);

      await tester.tap(find.byTooltip('Cancel'));
      await tester.pumpAndSettle();
      expect(result, isNull);
    },
  );

  testWidgets(
    'BannerImageCropScreen renders clean full-image crop UI for Posts (16:10)',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () {
                  showBannerImageCropDialog(
                    context,
                    imageBytes: samplePngBytes,
                    fileName: 'notice.png',
                    aspectRatio: 16 / 10,
                  );
                },
                child: const Text('Open Post Cropper'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Post Cropper'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Crop & Adjust'), findsOneWidget);
      expect(find.text('Post Cover (1400×875)'), findsOneWidget);
      expect(find.text('Apply Image'), findsOneWidget);

      await tester.tap(find.byTooltip('Cancel'));
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'PostCard renders newly published data-URI cover image immediately',
    (tester) async {
      final dataUri =
          'data:image/png;base64,${base64Encode(samplePngBytes)}';
      final freshEvent = PostModel(
        id: 'evt-immediate-1',
        title: 'Instant Image Event',
        description: 'Should render cover immediately on publish.',
        category: PostCategory.event,
        department: 'Computer Science & Engineering',
        authorId: 'u-1',
        authorName: 'Vedant Tawade',
        authorRole: UserRole.eventHost,
        timestamp: DateTime(2026, 12, 17, 16, 0),
        imageUrl: dataUri,
        venue: 'Main Auditorium',
        eventDate: DateTime(2026, 12, 20, 10, 0),
        maxParticipants: 100,
      );

      await tester.pumpWidget(wrapCard(freshEvent));
      expect(find.text('Zoom'), findsOneWidget);
    },
  );

  testWidgets(
    'PublishingStatusStrip and NewPostsFloatingPill render compactly and respond to tap',
    (tester) async {
      var tapped = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                const PublishingStatusStrip(title: 'Hackathon 2K26'),
                NewPostsFloatingPill(
                  count: 2,
                  noun: 'post',
                  onTap: () => tapped = true,
                ),
              ],
            ),
          ),
        ),
      );

      expect(find.text('Publishing "Hackathon 2K26"...'), findsOneWidget);
      expect(find.text('2 new posts'), findsOneWidget);

      await tester.tap(find.text('2 new posts'));
      await tester.pump();
      expect(tapped, isTrue);
    },
  );
}
