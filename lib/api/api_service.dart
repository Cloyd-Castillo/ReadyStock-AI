import 'package:shared_preferences/shared_preferences.dart';

import '../data/store.dart';
import '../data/typhoon.dart';

// Screens import ApiException from here.
export '../data/store.dart' show ApiException, LocalStore, MemoryStorage;

/// Saves the app's data on the phone using SharedPreferences.
class PrefsStorage implements KeyValueStorage {
  static const _key = 'readystock_data_v1';

  @override
  Future<String?> read() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_key);
  }

  @override
  Future<void> write(String value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, value);
  }
}

/// Entry point used by every screen: `ApiService.instance.listSupplies()` etc.
/// (The name is kept from when the app talked to a server; now it is all local.)
class ApiService {
  ApiService._();

  /// Replaceable in tests (e.g. with `LocalStore(MemoryStorage())`).
  /// Typhoon data (F7) comes from GDACS, only when online.
  static LocalStore instance = LocalStore(
    PrefsStorage(),
    cyclones: GdacsClient().fetchCyclones,
  );
}
