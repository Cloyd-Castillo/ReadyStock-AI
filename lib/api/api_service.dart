import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/store.dart';
import '../data/sync.dart';
import '../data/typhoon.dart';

// Screens import ApiException (and the sync types) from here.
export '../data/store.dart'
    show ApiException, LocalStore, MemoryStorage, StoreDemo, StoreSync;
export '../data/sync.dart'
    show SyncApi, SyncEngine, SyncError, SyncException, TokenStore;

/// D7: the 90-day sample data that Settings > Load Demo Data reads.
const String demoDataAsset = 'assets/demo/readystock_demo.json';

/// Keeps the family sync session token in the platform's secure storage
/// (Android Keystore / iOS Keychain), not with the app data.
class SecureTokenStore implements TokenStore {
  static const _key = 'readystock_session_token';
  static const _storage = FlutterSecureStorage();

  @override
  Future<String?> read() => _storage.read(key: _key);

  @override
  Future<void> write(String? token) => token == null
      ? _storage.delete(key: _key)
      : _storage.write(key: _key, value: token);
}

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

  /// Optional family sync (F8/F9). Set up by `main()`; null in tests unless
  /// a test sets its own, so nothing talks to a server by accident.
  static SyncEngine? sync;
}
