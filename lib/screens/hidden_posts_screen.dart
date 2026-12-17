import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../services/mock_data_service.dart';
import '../widgets/post_card.dart';

class HiddenPostsScreen extends StatelessWidget {
  const HiddenPostsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final dataService = context.watch<MockDataService>();
    final cfg = dataService.config;
    final user = dataService.currentUser;
    final hiddenPosts = dataService.hiddenPosts;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Hidden Posts',
          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18),
        ),
        centerTitle: false,
      ),
      body: hiddenPosts.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.visibility_off_outlined,
                      size: 56,
                      color: isDark ? Colors.grey.shade600 : Colors.grey.shade400,
                    ),
                    const SizedBox(height: 14),
                    const Text(
                      'No Hidden Posts',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Posts you hide from your feed will appear here so you can unhide them anytime.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 13,
                        color: isDark ? Colors.grey.shade400 : Colors.grey.shade600,
                      ),
                    ),
                  ],
                ),
              ),
            )
          : ListView.builder(
              padding: const EdgeInsets.only(top: 8, bottom: 24),
              itemCount: hiddenPosts.length,
              itemBuilder: (context, index) {
                final post = hiddenPosts[index];
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
                      child: Row(
                        children: [
                          Icon(
                            Icons.visibility_off_outlined,
                            size: 15,
                            color: isDark ? Colors.grey.shade400 : Colors.grey.shade600,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'Hidden from your feed',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: isDark ? Colors.grey.shade400 : Colors.grey.shade600,
                            ),
                          ),
                          const Spacer(),
                          TextButton.icon(
                            onPressed: () {
                              dataService.unhidePost(post.id);
                              ScaffoldMessenger.of(context).hideCurrentSnackBar();
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: const Text('Post unhidden and restored to feed'),
                                  behavior: SnackBarBehavior.floating,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  duration: const Duration(seconds: 2),
                                ),
                              );
                            },
                            icon: const Icon(Icons.visibility_outlined, size: 16),
                            label: const Text(
                              'Unhide',
                              style: TextStyle(fontWeight: FontWeight.w700),
                            ),
                          ),
                        ],
                      ),
                    ),
                    PostCard(
                      key: ValueKey('hidden_${post.id}'),
                      post: post,
                      config: cfg,
                      isSaved: user.savedPostIds.contains(post.id),
                      isRegistered: user.registeredEventIds.contains(post.id),
                      isCongratulated: user.congratulatedPostIds.contains(post.id),
                      isLiked: user.likedPostIds.contains(post.id),
                      currentUserId: user.id,
                      onToggleSave: () => dataService.toggleSavePost(post.id),
                      onToggleRegister: () => dataService.toggleEventRegistration(post.id),
                      onToggleCongratulate: () => dataService.toggleCongratulate(post.id),
                      onToggleLike: () => dataService.toggleLikePost(post.id),
                    ),
                  ],
                );
              },
            ),
    );
  }
}
