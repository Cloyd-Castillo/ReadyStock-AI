
import 'package:flutter/material.dart';

class UsageHistoryScreen extends StatelessWidget {
  const UsageHistoryScreen({super.key});

  final List<Map<String, dynamic>> history = const [
    {
      'title': 'Added 2 packs of Noodles',
      'date': 'Aug 08, 2026 | 8:30 PM',
      'type': 'added',
    },
    {
      'title': 'Used 2 Bottles of Water',
      'date': 'Sept 05, 2026 | 12:45 PM',
      'type': 'used',
    },
    {
      'title': 'Added 1 Sack of Rice',
      'date': 'Oct 23, 2026 | 10:00 AM',
      'type': 'added',
    },
    {
      'title': 'Used 1 Battery',
      'date': 'Nov 03, 2026 | 7:30 AM',
      'type': 'used',
    },
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5FAFC),
      appBar: AppBar(
        backgroundColor: const Color(0xFF122F50),
        foregroundColor: Colors.white,
        title: const Text('Usage History'),
        centerTitle: true,
      ),
      body: ListView.builder(
        padding: const EdgeInsets.all(20),
        itemCount: history.length,
        itemBuilder: (context, index) {
          final item = history[index];
          final isAdded = item['type'] == 'added';

          return Container(
            margin: const EdgeInsets.only(bottom: 15),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFFD9EDF3),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Row(
              children: [
                Container(
                  height: 50,
                  width: 50,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(
                    isAdded
                        ? Icons.add_circle
                        : Icons.remove_circle,
                    color: isAdded
                        ? const Color(0xFF27B987)
                        : const Color(0xFFD83F3F),
                    size: 30,
                  ),
                ),
                const SizedBox(width: 15),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item['title'],
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF122F50),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        item['date'],
                        style: const TextStyle(
                          fontSize: 12,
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
