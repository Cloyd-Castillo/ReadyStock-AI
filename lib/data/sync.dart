// F8/F9 client: talks to readystock-backend over the LAN and runs sync
// rounds against the LocalStore. Pure Dart (no Flutter imports) so it is easy
// to test; the secure token storage is plugged in from api_service.dart.

import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/models.dart';
import 'store.dart';

/// Why a family sync call failed; the screens show a message for each.
enum SyncError {
  /// No connection, wrong server address, or the server is not running.
  offline,

  /// The server URL is not a valid http(s) address.
  badUrl,

  /// Not signed in, or the session expired: sign in again.
  signedOut,

  /// Wrong email or password.
  badLogin,

  /// An account with this email already exists.
  emailTaken,

  /// No household has this invite code.
  badCode,

  /// Already in a household / not in one (the server's 409).
  household,

  /// Too many attempts: try again later.
  tooMany,

  /// The server rejected what was sent.
  invalid,

  /// Anything else on the server's side.
  server,
}

class SyncException implements Exception {
  final SyncError kind;

  /// The server's own message, for logs and tests (not shown as is).
  final String? detail;

  const SyncException(this.kind, [this.detail]);

  @override
  String toString() =>
      'SyncException($kind${detail == null ? '' : ': $detail'})';
}

/// Where the session token lives (secure storage in the app).
abstract class TokenStore {
  Future<String?> read();
  Future<void> write(String? token);
}

class MemoryTokenStore implements TokenStore {
  String? token;

  MemoryTokenStore([this.token]);

  @override
  Future<String?> read() async => token;

  @override
  Future<void> write(String? value) async => token = value;
}

/// HTTP calls to the ReadyStock server (`/api/auth`, `/api/households`,
/// `/api/sync`). Every failure becomes a [SyncException].
class SyncApi {
  SyncApi({http.Client? client, this.timeout = defaultTimeout})
    : _client = client ?? http.Client();

  final http.Client _client;
  final Duration timeout;

  static const defaultTimeout = Duration(seconds: 20);

  /// `http(s)://host[:port]` without a trailing slash, or null if invalid.
  static String? normalizeUrl(String input) {
    var text = input.trim();
    if (text.isEmpty) return null;
    if (!text.contains('://')) text = 'http://$text';
    final uri = Uri.tryParse(text);
    if (uri == null ||
        !(uri.scheme == 'http' || uri.scheme == 'https') ||
        uri.host.isEmpty) {
      return null;
    }
    return uri.replace(path: '', query: null, fragment: null).toString();
  }

  Future<Map<String, dynamic>> _send(
    String method,
    String serverUrl,
    String path, {
    Object? body,
    String? token,
  }) async {
    final base = normalizeUrl(serverUrl);
    if (base == null) throw const SyncException(SyncError.badUrl);
    final request = http.Request(method, Uri.parse('$base$path'));
    if (token != null) request.headers['authorization'] = 'Bearer $token';
    if (body != null) {
      request.headers['content-type'] = 'application/json';
      request.body = jsonEncode(body);
    }

    final http.Response response;
    try {
      response = await http.Response.fromStream(
        await _client.send(request).timeout(timeout),
      ).timeout(timeout);
    } on TimeoutException catch (e) {
      throw SyncException(SyncError.offline, '$e');
    } on Exception catch (e) {
      // ClientException, and TLS errors the IO client does not wrap.
      throw SyncException(SyncError.offline, '$e');
    }

    Map<String, dynamic> json = const {};
    if (response.body.isNotEmpty) {
      try {
        final decoded = jsonDecode(response.body);
        if (decoded is Map<String, dynamic>) json = decoded;
      } on FormatException {
        // Not our server (e.g. a Wi-Fi login page): handled below.
      }
    }
    final status = response.statusCode;
    if (status >= 200 && status < 300) {
      if (response.body.isNotEmpty && json.isEmpty) {
        throw const SyncException(SyncError.server, 'not a ReadyStock server');
      }
      return json;
    }
    final message = json['error'] as String?;
    throw SyncException(switch (status) {
      400 => SyncError.invalid,
      401 when path == '/api/auth/login' => SyncError.badLogin,
      401 => SyncError.signedOut,
      404 when path == '/api/households/join' => SyncError.badCode,
      409 when path == '/api/auth/register' => SyncError.emailTaken,
      409 => SyncError.household,
      429 => SyncError.tooMany,
      _ => SyncError.server,
    }, message);
  }

  Future<Map<String, dynamic>> register(
    String serverUrl, {
    required String email,
    required String name,
    required String password,
  }) => _send(
    'POST',
    serverUrl,
    '/api/auth/register',
    body: {'email': email, 'name': name, 'password': password},
  );

  Future<Map<String, dynamic>> login(
    String serverUrl, {
    required String email,
    required String password,
  }) => _send(
    'POST',
    serverUrl,
    '/api/auth/login',
    body: {'email': email, 'password': password},
  );

  Future<void> logout(String serverUrl, String token) =>
      _send('POST', serverUrl, '/api/auth/logout', token: token);

  Future<Map<String, dynamic>> me(String serverUrl, String token) =>
      _send('GET', serverUrl, '/api/auth/me', token: token);

  Future<Map<String, dynamic>> createHousehold(
    String serverUrl,
    String token,
    String name,
  ) => _send(
    'POST',
    serverUrl,
    '/api/households',
    body: {'name': name},
    token: token,
  );

  Future<Map<String, dynamic>> joinHousehold(
    String serverUrl,
    String token,
    String inviteCode,
  ) => _send(
    'POST',
    serverUrl,
    '/api/households/join',
    body: {'invite_code': inviteCode},
    token: token,
  );

  Future<void> leaveHousehold(String serverUrl, String token) =>
      _send('POST', serverUrl, '/api/households/leave', token: token);

  Future<Map<String, dynamic>> sync(
    String serverUrl,
    String token,
    Map<String, dynamic> body,
  ) => _send('POST', serverUrl, '/api/sync', body: body, token: token);
}

/// Signs in, manages the household, and runs sync rounds for one store.
/// The app works fully without it: nothing happens until the user signs in.
class SyncEngine {
  SyncEngine(
    this.store,
    this.api,
    this.tokens, {
    this.debounce = const Duration(seconds: 3),
  });

  final LocalStore store;
  final SyncApi api;
  final TokenStore tokens;

  /// Wait after a change before syncing, so a burst of edits is one sync.
  final Duration debounce;

  /// Safety stop for one sync (each round carries up to a few hundred rows).
  static const maxRounds = 50;

  Future<void>? _running;
  Timer? _timer;

  /// The last sync problem, shown on the Family sync screen; null when the
  /// last sync worked.
  SyncError? lastError;

  // ---- account ---------------------------------------------------------------

  Future<void> _signedIn(String serverUrl, Map<String, dynamic> session) async {
    await tokens.write(session['token'] as String);
    final user = session['user'] as Map<String, dynamic>;
    await store.saveSyncAccount({
      'server_url': SyncApi.normalizeUrl(serverUrl),
      'email': user['email'],
      'name': user['name'],
      'household': session['household'],
    });
    lastError = null;
    if (session['household'] != null) {
      await store.beginHouseholdSync();
      await syncIfReady();
    }
  }

  Future<void> register(
    String serverUrl, {
    required String email,
    required String name,
    required String password,
  }) async {
    final session = await api.register(
      serverUrl,
      email: email,
      name: name,
      password: password,
    );
    await _signedIn(serverUrl, session);
  }

  Future<void> login(
    String serverUrl, {
    required String email,
    required String password,
  }) async {
    final session = await api.login(
      serverUrl,
      email: email,
      password: password,
    );
    await _signedIn(serverUrl, session);
  }

  /// Signs out on this phone even when the server cannot be reached (the
  /// server session then expires by itself). The phone keeps its data.
  Future<void> logout() async {
    final account = await store.getSyncAccount();
    final token = await tokens.read();
    if (account != null && token != null) {
      try {
        await api.logout(account.serverUrl, token);
      } on SyncException {
        // Offline or already expired: signing out here is what matters.
      }
    }
    await _forget();
  }

  Future<void> _forget() async {
    _timer?.cancel();
    await tokens.write(null);
    await store.saveSyncAccount(null);
    await store.endHouseholdSync();
  }

  /// Token and account; throws [SyncError.signedOut] when there are none.
  Future<(SyncAccount, String)> _session() async {
    final account = await store.getSyncAccount();
    final token = await tokens.read();
    if (account == null || token == null) {
      throw const SyncException(SyncError.signedOut);
    }
    return (account, token);
  }

  Future<void> _saveHousehold(SyncAccount account, Object? household) =>
      store.saveSyncAccount({
        'server_url': account.serverUrl,
        'email': account.email,
        'name': account.name,
        'household': household,
      });

  /// Runs [call]; a 401 means the session is over, so sign out here too.
  Future<T> _authed<T>(Future<T> Function(SyncAccount, String) call) async {
    final (account, token) = await _session();
    try {
      return await call(account, token);
    } on SyncException catch (e) {
      if (e.kind == SyncError.signedOut) await _forget();
      rethrow;
    }
  }

  /// Creates a household; everything on this phone is then shared with it.
  Future<void> createHousehold(String name) async {
    await _authed((account, token) async {
      final res = await api.createHousehold(account.serverUrl, token, name);
      await _saveHousehold(account, res['household']);
    });
    await store.beginHouseholdSync();
    await syncIfReady();
  }

  /// Joins with an invite code; this phone's data is merged into the
  /// household's (supplies with the same name become one).
  Future<void> joinHousehold(String inviteCode) async {
    await _authed((account, token) async {
      final res = await api.joinHousehold(account.serverUrl, token, inviteCode);
      await _saveHousehold(account, res['household']);
    });
    await store.beginHouseholdSync();
    await syncIfReady();
  }

  /// Leaves the household. This phone keeps a copy of the data.
  Future<void> leaveHousehold() async {
    await _authed((account, token) async {
      await api.leaveHousehold(account.serverUrl, token);
      await _saveHousehold(account, null);
    });
    await store.endHouseholdSync();
  }

  /// Reloads the account and member list from the server.
  Future<void> refreshAccount() => _authed((account, token) async {
    final res = await api.me(account.serverUrl, token);
    final household = res['household'];
    final hadHousehold = account.household != null;
    await _saveHousehold(account, household);
    // Removed from the household on another phone: stop syncing it.
    if (hadHousehold && household == null) await store.endHouseholdSync();
  });

  // ---- syncing ---------------------------------------------------------------

  /// Sends what changed here and takes in what others changed, until both
  /// sides are up to date. Only one sync runs at a time.
  Future<void> syncNow() => _running ??= _sync().whenComplete(() {
    _running = null;
  });

  Future<void> _sync() async {
    try {
      await _authed((account, token) async {
        if (account.household == null) {
          throw const SyncException(SyncError.household);
        }
        for (var round = 0; round < maxRounds; round++) {
          final request = await store.nextSyncRequest();
          final response = await api.sync(account.serverUrl, token, request);
          final more = await store.applySyncResponse(request, response);
          if (!more) break;
        }
      });
      lastError = null;
    } on SyncException catch (e) {
      lastError = e.kind;
      rethrow;
    } on TypeError catch (e) {
      // The server answered with something that is not a sync response.
      lastError = SyncError.server;
      throw SyncException(SyncError.server, '$e');
    }
  }

  /// Syncs when signed in to a household; quietly does nothing otherwise
  /// and when offline (it tries again next time). Returns true if it synced.
  Future<bool> syncIfReady() async {
    final account = await store.getSyncAccount();
    if (account?.household == null || await tokens.read() == null) {
      return false;
    }
    try {
      await syncNow();
      return true;
    } on SyncException {
      return false; // lastError says why; the Family sync screen shows it.
    }
  }

  /// Syncs a few seconds after each change made on this phone.
  void startAutoSync() => store.addLocalChangeListener(_onLocalChange);

  void _onLocalChange() {
    _timer?.cancel();
    _timer = Timer(debounce, () => syncIfReady());
  }

  void dispose() {
    _timer?.cancel();
    store.removeLocalChangeListener(_onLocalChange);
  }
}
