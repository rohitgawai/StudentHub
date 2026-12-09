import 'package:flutter/material.dart';
import '../../widgets/creator_dashboard_view.dart';

class EventHostDashboardScreen extends StatelessWidget {
  const EventHostDashboardScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const CreatorDashboardView(
      title: 'Host Dashboard',
      roleSubtitle: 'Events, registrations & community',
      isFaculty: false,
    );
  }
}
