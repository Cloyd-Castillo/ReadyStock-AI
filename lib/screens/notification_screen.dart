import 'package:flutter/material.dart';

import '../api/api_service.dart';
import '../models/models.dart';
import '../utils/format.dart';
import '../utils/strings.dart';
import '../utils/ui_helpers.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  List<AppNotification> notifications = [];

  /// Hides the "Turn on Disaster Mode" button once it is on.
  bool disasterMode = false;
  bool loading = true;
  String? error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool showSpinner = true}) async {
    if (showSpinner) {
      setState(() {
        loading = true;
        error = null;
      });
    }
    try {
      final result = await ApiService.instance.listNotifications();
      final settings = await ApiService.instance.getSettings();
      if (!mounted) return;
      setState(() {
        notifications = result;
        disasterMode = settings.disasterMode;
        loading = false;
        error = null;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        loading = false;
        error = e.message;
      });
    }
  }

  Future<void> _clearAll() async {
    try {
      await ApiService.instance.clearNotifications();
      if (!mounted) return;
      setState(() => notifications = []);
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message);
    }
  }

  Future<void> _dismiss(AppNotification item) async {
    final index = notifications.indexWhere((n) => n.id == item.id);
    setState(() => notifications.removeWhere((n) => n.id == item.id));
    try {
      await ApiService.instance.dismissNotification(item.id);
    } on ApiException catch (e) {
      if (!mounted) return;
      // Put it back if the dismissal could not be saved.
      setState(() {
        var position = index < 0 ? 0 : index;
        if (position > notifications.length) position = notifications.length;
        notifications.insert(position, item);
      });
      showMessage(context, e.message);
    }
  }

  Future<void> _turnOnDisasterMode() async {
    try {
      final settings = await ApiService.instance.updateSettings({
        'disaster_mode': true,
      });
      if (!mounted) return;
      setState(() => disasterMode = settings.disasterMode);
      showMessage(context, tr('typhoon.turnedOn'));
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message);
    }
  }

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
      case 'forecast':
        return Icons.trending_down;
      case 'waste':
        return Icons.recycling;
      case 'disaster_alert':
        return Icons.cyclone;
      case 'sync_conflict':
        return Icons.sync_problem;
      default:
        return Icons.notifications;
    }
  }

  Color getColor(String type) {
    switch (type) {
      case 'low':
      case 'out':
      case 'disaster_alert':
      case 'sync_conflict':
        return kRed;
      case 'available':
        return kGreen;
      case 'expiry':
        return const Color(0xFFF5AD99);
      case 'forecast':
        return const Color(0xFFFF5F15);
      case 'waste':
        return const Color(0xFFE5A13A);
      default:
        return kNavy;
    }
  }

  Widget _buildBody() {
    if (loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (error != null) {
      return ErrorView(message: error!, onRetry: _load);
    }
    if (notifications.isEmpty) {
      return RefreshIndicator(
        onRefresh: () => _load(showSpinner: false),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            const SizedBox(height: 120),
            Center(
              child: Text(
                tr('notifications.empty'),
                style: const TextStyle(fontSize: 16, color: Colors.black54),
              ),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: () => _load(showSpinner: false),
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(20),
        itemCount: notifications.length,
        itemBuilder: (context, index) {
          final item = notifications[index];

          // Swipe a notification away to dismiss it.
          return Dismissible(
            key: ValueKey('notification-${item.id}'),
            direction: DismissDirection.endToStart,
            onDismissed: (_) => _dismiss(item),
            background: Container(
              margin: const EdgeInsets.only(bottom: 15),
              padding: const EdgeInsets.only(right: 20),
              alignment: Alignment.centerRight,
              decoration: BoxDecoration(
                color: kRed,
                borderRadius: BorderRadius.circular(18),
              ),
              child: const Icon(Icons.delete_outline, color: Colors.white),
            ),
            child: Container(
              margin: const EdgeInsets.only(bottom: 15),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: kCardBlue,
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
                      getIcon(item.type),
                      color: getColor(item.type),
                      size: 28,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.title,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: kNavy,
                          ),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          item.message,
                          style: const TextStyle(
                            fontSize: 13,
                            color: Colors.black87,
                          ),
                        ),
                        if (item.type == 'disaster_alert' && !disasterMode)
                          Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: FilledButton.icon(
                              key: ValueKey('turn-on-disaster-${item.id}'),
                              onPressed: _turnOnDisasterMode,
                              style: FilledButton.styleFrom(
                                backgroundColor: kRed,
                              ),
                              icon: const Icon(Icons.warning_amber_rounded),
                              label: Text(tr('typhoon.turnOn')),
                            ),
                          ),
                        const SizedBox(height: 8),
                        Text(
                          formatTimestamp(item.createdAt),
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
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5FAFC),
      appBar: AppBar(
        backgroundColor: kNavy,
        foregroundColor: Colors.white,
        title: Text(tr('notifications.title')),
        centerTitle: true,
        actions: [
          if (notifications.isNotEmpty)
            TextButton(
              onPressed: _clearAll,
              child: Text(
                tr('notifications.clear'),
                style: const TextStyle(color: Colors.white),
              ),
            ),
        ],
      ),
      body: _buildBody(),
    );
  }
}
