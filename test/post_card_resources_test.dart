import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:student_hub/config/app_config.dart';
import 'package:student_hub/models/form_models.dart';
import 'package:student_hub/models/post_model.dart';
import 'package:student_hub/models/user_model.dart';
import 'package:student_hub/services/mock_data_service.dart';
import 'package:student_hub/widgets/post_card.dart';

void main() {
  final config = AppConfig.defaultConfig();

  PostModel buildPost({
    required PostCategory category,
    List<PostAttachment> attachments = const [],
    List<PostLink> links = const [],
    FormDefinition? form,
  }) {
    return PostModel(
      id: 'post-${category.name}',
      title: 'Sample ${category.name} post',
      description: 'Short description for testing.',
      category: category,
      department: 'Computer Science & Engineering',
      authorId: 'u-1',
      authorName: 'Test Author',
      authorRole: UserRole.faculty,
      timestamp: DateTime(2026, 12, 14, 10, 0),
      attachments: attachments,
      links: links,
      form: form,
    );
  }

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
    'PostCard renders compact Additional Resources and expands on tap',
    (tester) async {
      final post = buildPost(
        category: PostCategory.urgent,
        attachments: [
          PostAttachment(
            title: 'MIT_Scholarship_Notice.pdf',
            fileType: 'pdf',
            url: 'https://example.com/notice.pdf',
            fileSize: '416 KB',
          ),
        ],
        links: const [
          PostLink(
            label: 'National Scholarship Portal',
            url: 'https://scholarships.gov.in',
          ),
          PostLink(
            label: 'Check Aadhaar-NPCI Bank Seeding',
            url: 'https://myaadhaar.uidai.gov.in',
          ),
        ],
      );

      await tester.pumpWidget(wrapCard(post));

      expect(find.text('Additional Resources (3)'), findsOneWidget);
      expect(find.text('1 PDF • 2 Links'), findsOneWidget);

      // Collapsed by default (AnimatedCrossFade keeps child in tree with height 0,
      // so verify crossFadeState is showFirst).
      final crossFadeBefore = tester.widget<AnimatedCrossFade>(
        find.byType(AnimatedCrossFade).last,
      );
      expect(crossFadeBefore.crossFadeState, CrossFadeState.showFirst);

      // Tap to expand.
      await tester.tap(find.text('Additional Resources (3)'));
      await tester.pumpAndSettle();

      final crossFadeAfter = tester.widget<AnimatedCrossFade>(
        find.byType(AnimatedCrossFade).last,
      );
      expect(crossFadeAfter.crossFadeState, CrossFadeState.showSecond);
      expect(find.text('MIT_Scholarship_Notice.pdf'), findsOneWidget);
      expect(find.text('National Scholarship Portal'), findsOneWidget);
      expect(find.text('Check Aadhaar-NPCI Bank Seeding'), findsOneWidget);
    },
  );

  testWidgets(
    'Additional Resources and links use each post/event/workshop category color',
    (tester) async {
      for (final category in PostCategory.values) {
        final expectedColor = category == PostCategory.urgent
            ? config.urgentColor
            : config.eventColor;
        final isEventLike =
            category == PostCategory.event || category == PostCategory.workshop;

        final post = buildPost(
          category: category,
          links: const [
            PostLink(
              label: 'Resource Portal',
              url: 'https://example.com/portal',
            ),
          ],
          form: isEventLike
              ? const FormDefinition(
                  id: 'form-1',
                  title: 'Registration Form',
                  fields: [
                    FormFieldSpec(
                      id: 'f-1',
                      label: 'Full Name',
                      type: FormFieldType.shortText,
                    ),
                  ],
                )
              : null,
        );

        await tester.pumpWidget(wrapCard(post));

        final attachIcon = tester.widget<Icon>(
          find.byIcon(Icons.attach_file_rounded),
        );
        expect(attachIcon.color, expectedColor,
            reason: 'attach_file icon should use ${category.name} color');

        final chevronIcon = tester.widget<Icon>(
          find.byIcon(Icons.keyboard_arrow_down_rounded),
        );
        expect(chevronIcon.color, expectedColor,
            reason: 'chevron icon should use ${category.name} color');

        if (category == PostCategory.event) {
          expect(find.textContaining('Campus Event'), findsNothing);
        }
        if (category == PostCategory.workshop) {
          expect(find.textContaining('Interactive Workshop'), findsNothing);
        }

        final linkIcon = tester.widget<Icon>(
          find.byIcon(Icons.link_rounded),
        );
        expect(linkIcon.color, expectedColor,
            reason: 'link icon should use ${category.name} color');

        final openIcon = tester.widget<Icon>(
          find.byIcon(Icons.open_in_new_rounded),
        );
        expect(openIcon.color, expectedColor,
            reason: 'open_in_new icon should use ${category.name} color');
      }
    },
  );
}
