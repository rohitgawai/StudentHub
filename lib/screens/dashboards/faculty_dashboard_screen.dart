import 'package:flutter/material.dart';
import '../../widgets/creator_dashboard_view.dart';

class FacultyDashboardScreen extends StatelessWidget {
  const FacultyDashboardScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const CreatorDashboardView(
      title: 'Faculty Dashboard',
      roleSubtitle: 'Academic updates, events & media',
      isFaculty: true,
    );
  }
}
