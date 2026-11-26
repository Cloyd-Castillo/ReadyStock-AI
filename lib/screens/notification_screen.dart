
import 'package:flutter/material.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() =>
      _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  final List<Map<String, dynamic>> notifications = [
    {
      'title': 'Canned Sardines is low',
      'message': 'Only 3 cans left',
      'date': 'Yesterday, 4:00 PM',
      'type': 'low',
    },
    {
      'title': 'Battery is Out of Stock',
      'message': 'Please restock soon.',
      'date': 'Yesterday, 4:00 PM',
      'type': 'out',
    },
    {
      'title': 'Water is now available',
      'message': 'Supply of water now available!',
      'date': 'Today, 1:00 PM',
      'type': 'available',
    },
    {
      'title': 'Milk is near expiration',
      'message': 'Expires on Nov. 30, 2026',
      'date': 'Nov. 23, 8:00 AM',
      'type': 'expiry',
    },
  ];

  IconData getIcon(String type) {
    switch (type) {
      case 'low':
        return Icons.warning_amber_rounded;
      case 'out':
        return Icons.remove_circle_outline;
      case 'available':
        return Icons.check_circle_outline;
      case 'expiry':
        return Icons.access_time;
      default:
        return Icons.notifications;
    }
  }

  Color getColor(String type) {
    switch (type) {
      case 'low':
      case 'out':
        return const Color(0xFFD83F3F);
      case 'available':
        return const Color(0xFF27B987);
      case 'expiry':
        return const Color(0xFFF5AD99);
      default:
        return const Color(0xFF122F50);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5FAFC),
      appBar: AppBar(
        backgroundColor: const Color(0xFF122F50),
        foregroundColor: Colors.white,
        title: const Text('Notifications'),
        centerTitle: true,
        actions: [
          TextButton(
            onPressed: () {
              setState(() {
                notifications.clear();
              });
            },
            child: const Text(
              'Clear',
              style: TextStyle(color: Colors.white),
            ),
          ),
        ],
      ),
      body: notifications.isEmpty
          ? const Center(
              child: Text(
                'No notifications',
                style: TextStyle(
                  fontSize: 16,
                  color: Colors.black54,
                ),
              ),
            )
          : ListView.builder(
              padding: const EdgeInsets.all(20),
              itemCount: notifications.length,
              itemBuilder: (context, index) {
                final item = notifications[index];
                final type = item['type'] as String;

                return Container(
                  margin: const EdgeInsets.only(bottom: 15),
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: const Color(0xFFD9EDF3),
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        height: 48,
                        width: 48,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Icon(
                          getIcon(type),
                          color: getColor(type),
                          size: 28,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment:
                              CrossAxisAlignment.start,
                          children: [
                            Text(
                              item['title'],
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF122F50),
                              ),
                            ),
                            const SizedBox(height: 5),
                            Text(
                              item['message'],
                              style: const TextStyle(
                                fontSize: 13,
                                color: Colors.black87,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              item['date'],
                              style: const TextStyle(
                                fontSize: 11,
                                color: Colors.black54,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
    );
  }
}
