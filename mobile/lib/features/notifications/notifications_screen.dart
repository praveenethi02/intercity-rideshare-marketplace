import 'package:flutter/material.dart';

import '../../core/widgets/common_widgets.dart';

/// The Notifications tab for passengers. Nothing sends notifications yet, so it shows an empty state.
class NotificationsScreen extends StatelessWidget {
  const NotificationsScreen({super.key});

  static const emptyMessage = 'No notifications yet. Booking updates will show here.';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Notifications')),
      body: const EmptyView(icon: Icons.notifications_none, message: emptyMessage),
    );
  }
}
