import 'package:flutter/material.dart';

import 'strings.dart';

const Color kNavy = Color(0xFF122F50);
const Color kGreen = Color(0xFF27B987);
const Color kRed = Color(0xFFD83F3F);
const Color kCardBlue = Color(0xFFD9EDF3);

IconData supplyIcon(String icon) {
  switch (icon) {
    case 'rice':
      return Icons.rice_bowl;
    case 'medical':
      return Icons.medical_services;
    case 'tools':
      return Icons.flashlight_on;
    case 'water':
      return Icons.water_drop;
    default:
      return Icons.inventory_2;
  }
}

Color priorityColor(String priority) {
  switch (priority) {
    case 'Essential':
      return const Color(0xFF2E9B70);
    case 'Important':
      return const Color(0xFFE5A13A);
    default:
      return Colors.grey;
  }
}

Color statusColor(String status) {
  switch (status) {
    case 'out':
      return kRed;
    case 'low':
      return const Color(0xFFFF5F15);
    default:
      return kGreen;
  }
}

String statusLabel(String status) {
  switch (status) {
    case 'out':
      return tr('status.out');
    case 'low':
      return tr('status.low');
    default:
      return tr('status.available');
  }
}

void showMessage(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

/// Shown when a request fails. Lets the user retry.
class ErrorView extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;

  const ErrorView({super.key, required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(30),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.cloud_off, size: 56, color: Colors.blueGrey),
            const SizedBox(height: 16),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 15, color: Colors.black87),
            ),
            const SizedBox(height: 20),
            ElevatedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: Text(tr('common.tryAgain')),
              style: ElevatedButton.styleFrom(
                backgroundColor: kNavy,
                foregroundColor: Colors.white,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
