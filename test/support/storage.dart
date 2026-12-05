import 'package:ready_stock/api/api_service.dart';

/// In-memory storage for app-level widget tests: the first-run tutorial is
/// already done, so the app opens on the dashboard.
MemoryStorage tutorialDoneStorage() =>
    MemoryStorage()..value = '{"settings": {"tutorial_version_done": 1}}';
