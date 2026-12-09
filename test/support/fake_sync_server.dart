import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// A small in-memory stand-in for readystock-backend's family endpoints, so
/// app tests can sign in and sync two phones without a network. It follows
/// the server's rules (newest edit wins, deletes are final, same-name
/// supplies become one through an alias, history is append-only) in the
/// simplest way; the real server has its own tests.
class FakeSyncServer {
  final _users = <String, Map<String, dynamic>>{}; // email -> user
  final _tokens = <String, String>{}; // token -> email
  final _supplies = <String, Map<String, dynamic>>{};
  final _history = <String, Map<String, dynamic>>{};
  final _shopping = <String, Map<String, dynamic>>{};
  final _aliases = <String, Map<String, dynamic>>{};
  var _seq = 0;
  var _nextToken = 0;

  Map<String, dynamic>? household; // one household is enough for tests

  /// Every request, for assertions: `METHOD path`.
  final calls = <String>[];

  /// When set, every request fails with this status.
  int? failWith;

  /// When true, every request throws as if the server were unreachable.
  bool offline = false;

  late final http.Client client = MockClient(_handle);

  Map<String, dynamic> get supplies => _supplies;
  Map<String, dynamic> get history => _history;

  Future<http.Response> _handle(http.Request request) async {
    final path = request.url.path;
    calls.add('${request.method} $path');
    if (offline) throw http.ClientException('unreachable', request.url);
    if (failWith != null) return _json(failWith!, {'error': 'failed'});
    final body = request.body.isEmpty
        ? <String, dynamic>{}
        : jsonDecode(request.body) as Map<String, dynamic>;

    if (path == '/api/auth/register') {
      final email = body['email'] as String;
      if (_users.containsKey(email)) {
        return _json(409, {'error': 'Email taken'});
      }
      _users[email] = {...body, 'in_household': false};
      return _json(201, _session(email));
    }
    if (path == '/api/auth/login') {
      final user = _users[body['email']];
      if (user == null || user['password'] != body['password']) {
        return _json(401, {'error': 'Wrong email or password'});
      }
      return _json(200, _session(body['email'] as String));
    }

    final auth = request.headers['authorization'] ?? '';
    final email = _tokens[auth.replaceFirst('Bearer ', '')];
    if (email == null) return _json(401, {'error': 'Sign in again'});
    final user = _users[email]!;

    switch (path) {
      case '/api/auth/logout':
        _tokens.removeWhere((_, e) => e == email);
        return _json(200, {'ok': true});
      case '/api/auth/me':
        return _json(200, {
          'user': _user(email),
          'household': _household(user),
        });
      case '/api/households':
        household = {'name': body['name'], 'invite_code': 'ABC234'};
        user['in_household'] = true;
        user['role'] = 'owner';
        return _json(201, {'household': _household(user)});
      case '/api/households/join':
        if (household?['invite_code'] != body['invite_code']) {
          return _json(404, {'error': 'No household'});
        }
        user['in_household'] = true;
        user['role'] = 'member';
        return _json(200, {'household': _household(user)});
      case '/api/households/leave':
        user['in_household'] = false;
        return _json(200, {'ok': true});
      case '/api/sync':
        if (user['in_household'] != true) {
          return _json(409, {'error': 'Not in a household'});
        }
        return _json(200, _sync(body));
    }
    return _json(404, {'error': 'Not found'});
  }

  Map<String, dynamic> _session(String email) {
    final token = 'token-${_nextToken++}';
    _tokens[token] = email;
    return {
      'token': token,
      'user': _user(email),
      'household': _household(_users[email]!),
    };
  }

  Map<String, dynamic> _user(String email) => {
    'email': email,
    'name': _users[email]!['name'],
  };

  Map<String, dynamic>? _household(Map<String, dynamic> user) {
    if (user['in_household'] != true || household == null) return null;
    return {
      ...household!,
      'role': user['role'],
      'members': [
        for (final u in _users.values)
          if (u['in_household'] == true) {'name': u['name'], 'role': u['role']},
      ],
    };
  }

  String _resolve(String uid) => _aliases[uid]?['target_uid'] as String? ?? uid;

  bool _newer(Map<String, dynamic> incoming, Map<String, dynamic>? current) =>
      current == null ||
      DateTime.parse(incoming['updated_at'] as String)
          .isAfter(DateTime.parse(current['updated_at'] as String));

  Map<String, dynamic> _sync(Map<String, dynamic> body) {
    final cursor = body['cursor'] as int;

    for (final item in (body['supplies'] as List).cast<Map>()) {
      final row = Map<String, dynamic>.from(item);
      final uid = _resolve(row['uid'] as String);
      final current = _supplies[uid];
      if (current?['deleted_at'] != null) continue; // deletes are final
      if (current == null && row['deleted_at'] == null) {
        final name = (row['data']['name'] as String).toLowerCase();
        final same = _supplies.values.where(
          (s) =>
              s['deleted_at'] == null &&
              (s['data']['name'] as String).toLowerCase() == name,
        );
        if (same.isNotEmpty) {
          _aliases[uid] = {
            'uid': uid,
            'target_uid': same.first['uid'],
            'seq': ++_seq,
          };
          continue;
        }
      }
      if (_newer(row, current)) {
        _supplies[uid] = {...row, 'uid': uid, 'seq': ++_seq};
      }
    }

    for (final item in (body['history'] as List).cast<Map>()) {
      final row = Map<String, dynamic>.from(item);
      if (_history.containsKey(row['uid'])) continue;
      _history[row['uid'] as String] = {
        ...row,
        'supply_uid': _resolve(row['supply_uid'] as String),
        'seq': ++_seq,
      };
    }

    for (final item in (body['shopping'] as List).cast<Map>()) {
      final row = Map<String, dynamic>.from(item);
      final current = _shopping[row['uid']];
      if (current?['deleted_at'] != null) continue;
      if (_newer(row, current)) {
        _shopping[row['uid'] as String] = {...row, 'seq': ++_seq};
      }
    }

    List<Map<String, dynamic>> after(Map<String, Map<String, dynamic>> rows) =>
        [
          for (final r in rows.values)
            if ((r['seq'] as int) > cursor)
              Map<String, dynamic>.from(r)..remove('seq'),
        ];
    return {
      'cursor': _seq,
      'has_more': false,
      'supplies': after(_supplies),
      'history': after(_history),
      'shopping': after(_shopping),
      'aliases': after(_aliases),
    };
  }

  http.Response _json(int status, Object body) => http.Response(
    jsonEncode(body),
    status,
    headers: {'content-type': 'application/json'},
  );
}
