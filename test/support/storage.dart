import 'package:ready_stock/api/api_service.dart';
import 'package:ready_stock/screens/tutorial/tutorial_controller.dart';

/// In-memory storage for app-level widget tests: the first-run tutorial is
/// already done (up to the newest step), so the app opens on the dashboard.
MemoryStorage tutorialDoneStorage() => MemoryStorage()
  ..value =
      '{"settings": {"tutorial_version_done": ${currentTutorialVersion()}}}';
