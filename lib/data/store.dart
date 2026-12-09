// On-device data store. This replaces the old Node/Express backend: every rule
// (stock status, notifications, history, dashboard numbers) lives here, and the
// data is saved on the phone. Pure Dart (no Flutter imports) so it is easy to test.

import 'dart:convert';
import 'dart:math' as math;

import '../models/models.dart';
import '../utils/format.dart';
import '../utils/strings.dart';
import 'forecast.dart';
import 'insights.dart';
import 'ration_planner.dart';
import 'typhoon.dart';

part 'store_demo.dart';
part 'store_sync.dart';

/// Where the F7 typhoon check gets storm data (GDACS in the app, a fake in
/// tests). Throws [TyphoonUnavailable] when it cannot.
typedef CycloneSource = Future<List<CycloneEvent>> Function();

/// Error with a message that is safe to show to the user.
class ApiException implements Exception {
  final String message;
  final int? status;

  const ApiException(this.message, {this.status});

  @override
  String toString() => message;
}

/// Where the whole database is persisted, as one JSON string.
abstract class KeyValueStorage {
  Future<String?> read();
  Future<void> write(String value);
}

/// In-memory storage, used by tests.
class MemoryStorage implements KeyValueStorage {
  String? value;

  @override
  Future<String?> read() async => value;

  @override
  Future<void> write(String newValue) async {
    value = newValue;
  }
}

String stockStatus(int quantity, int? minStock) {
  if (quantity <= 0) return 'out';
  if (minStock != null && minStock > 0 && quantity <= minStock) return 'low';
  return 'available';
}

class LocalStore {
  LocalStore(this._storage, {DateTime Function()? now, this._cyclones})
    : _now = now ?? DateTime.now;

  final KeyValueStorage _storage;
  final DateTime Function() _now;

  /// F7 storm data; null turns the typhoon check off.
  final CycloneSource? _cyclones;

  static const categories = [
    'Disaster Kit',
    'Food',
    'Medical',
    'Tools',
    'Others',
  ];
  static const units = [
    'Supply',
    'Pieces',
    'Packs',
    'Bottles',
    'Cans',
    'Boxes',
    'Kits',
    'Sacks',
  ];
  static const priorities = ['Essential', 'Important', 'Others'];
  static const icons = ['rice', 'medical', 'tools', 'water', 'default'];
  static const languages = ['English', 'Filipino'];
  static const _maxNumber = 1000000;
  static const _expiryWarningDays = 30;
  static const _maxPerPersonDaily = 1000;
  static const _householdRange = (min: 1, max: 50);
  static const _targetDaysRange = (min: 1, max: 30);
  static const _defaultHouseholdSize = 4;
  static const _defaultTargetDays = 3;

  /// How many items the agent alerts about per day.
  static const _forecastAlertsPerDay = 3;

  /// F7: GDACS is read at most this often.
  static const typhoonCheckInterval = Duration(hours: 1);

  /// F7: storms within this distance of the region's centre are "near".
  static const typhoonRadiusKm = 500.0;

  /// Where a history row came from: the initial stock of a new supply, an
  /// edit of the quantity field, or a real add/deduct. Only `adjust` rows
  /// count as consumption for forecasts.
  static const sourceCreate = 'create';
  static const sourceEdit = 'edit';
  static const sourceAdjust = 'adjust';

  // ---- in-memory copy of the database -------------------------------------

  bool _loaded = false;
  Future<void>? _loading;
  List<Map<String, dynamic>> _supplies = [];
  List<Map<String, dynamic>> _history = [];
  List<Map<String, dynamic>> _notifications = [];
  Map<String, dynamic> _settings = {
    'notifications_enabled': true,
    'language': 'English',
    'household_size': _defaultHouseholdSize,
    'target_days': _defaultTargetDays,
    'disaster_mode': false,
    'tutorial_version_done': 0,
    'region': null,
  };
  int _nextSupplyId = 1;
  int _nextHistoryId = 1;
  int _nextNotificationId = 1;

  /// Shopping list items the user added.
  List<Map<String, dynamic>> _shopping = [];

  /// Restock items ticked off on the shopping list (supply ids).
  Set<int> _shoppingChecked = {};
  int _nextShoppingId = 1;

  /// F7: when GDACS was last read successfully (UTC ISO), or null.
  String? _typhoonCheckedAt;

  /// F7: the check in progress, so two screens do not fetch at once.
  Future<int>? _typhoonCheck;

  // ---- F9 family sync state (see store_sync.dart) ---------------------------

  /// Last server sequence number this phone has seen.
  int _syncCursor = 0;
  String? _lastSyncedAt;

  /// Account and household shown on the Family sync screen (no secrets: the
  /// token is kept in secure storage, not here). Null when signed out.
  Map<String, dynamic>? _syncAccount;

  /// Deleted supplies and shopping items not yet sent to the server.
  List<Map<String, dynamic>> _supplyDeletes = [];
  List<Map<String, dynamic>> _shoppingDeletes = [];

  /// Restock ticks not yet sent: supply uid -> {checked, updated_at}.
  Map<String, Map<String, dynamic>> _tickChanges = {};

  final List<void Function()> _changeListeners = [];

  Future<void> _ensureLoaded() async {
    if (_loaded) return;
    _loading ??= _load();
    try {
      await _loading;
    } catch (_) {
      _loading = null;
      rethrow;
    }
  }

  List<Map<String, dynamic>> _rows(dynamic value) {
    return ((value as List?) ?? [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
  }

  Future<void> _load() async {
    final raw = await _storage.read();
    if (raw != null && raw.isNotEmpty) {
      try {
        final data = jsonDecode(raw) as Map<String, dynamic>;
        _supplies = _rows(data['supplies']);
        _history = _rows(data['history']);
        _notifications = _rows(data['notifications']);
        _settings = {
          ..._settings,
          ...Map<String, dynamic>.from(data['settings'] as Map? ?? {}),
        };
        _nextSupplyId = data['next_supply_id'] as int? ?? 1;
        _nextHistoryId = data['next_history_id'] as int? ?? 1;
        _nextNotificationId = data['next_notification_id'] as int? ?? 1;
        _shopping = _rows(data['shopping']);
        _shoppingChecked = {
          for (final id in (data['shopping_checked'] as List?) ?? []) id as int,
        };
        _nextShoppingId = data['next_shopping_id'] as int? ?? 1;
        _typhoonCheckedAt = data['typhoon_checked_at'] as String?;
        _syncCursor = data['sync_cursor'] as int? ?? 0;
        _lastSyncedAt = data['last_synced_at'] as String?;
        final account = data['sync_account'];
        _syncAccount = account is Map
            ? Map<String, dynamic>.from(account)
            : null;
        _supplyDeletes = _rows(data['supply_deletes']);
        _shoppingDeletes = _rows(data['shopping_deletes']);
        _tickChanges = {
          for (final MapEntry(:key, :value)
              in ((data['tick_changes'] as Map?) ?? {}).entries)
            key as String: Map<String, dynamic>.from(value as Map),
        };
      } catch (_) {
        // Do not overwrite data we could not read.
        throw ApiException(_t('error.unreadable'));
      }
    }
    _loaded = true;
    if (_ensureSyncIds()) await _save();
  }

  Future<void> _save() async {
    await _storage.write(
      jsonEncode({
        'supplies': _supplies,
        'history': _history,
        'notifications': _notifications,
        'settings': _settings,
        'next_supply_id': _nextSupplyId,
        'next_history_id': _nextHistoryId,
        'next_notification_id': _nextNotificationId,
        'shopping': _shopping,
        'shopping_checked': _shoppingChecked.toList()..sort(),
        'next_shopping_id': _nextShoppingId,
        'typhoon_checked_at': _typhoonCheckedAt,
        'sync_cursor': _syncCursor,
        'last_synced_at': _lastSyncedAt,
        'sync_account': _syncAccount,
        'supply_deletes': _supplyDeletes,
        'shopping_deletes': _shoppingDeletes,
        'tick_changes': _tickChanges,
      }),
    );
  }

  // ---- helpers -------------------------------------------------------------

  String _nowIso() => _now().toUtc().toIso8601String();

  String _today() => toApiDate(_now());

  String _addDays(String isoDate, int days) {
    final d = parseApiDate(isoDate)!;
    return toApiDate(DateTime(d.year, d.month, d.day + days));
  }

  String _inferIcon(String name, String category) {
    final lowered = name.toLowerCase();
    if (lowered.contains('water')) return 'water';
    if (lowered.contains('rice')) return 'rice';
    if (category == 'Medical') return 'medical';
    if (category == 'Tools') return 'tools';
    return 'default';
  }

  /// Language for text the store writes (notifications, history, errors).
  String get _language => _settings['language'] as String? ?? english;

  String _t(String key, [Map<String, Object?> args = const {}]) =>
      translate(_language, key, args);

  String _label(String value) => translateLabel(_language, value);

  String _historyTitle(String type, int amount, String unit, String name) {
    final added = type == 'added';
    if (unit == 'Supply') {
      return _t(added ? 'history.added' : 'history.used', {
        'amount': amount,
        'name': name,
      });
    }
    return _t(added ? 'history.addedUnit' : 'history.usedUnit', {
      'amount': amount,
      'unit': _label(unit),
      'name': name,
    });
  }

  int? _asInt(dynamic value) {
    if (value is int) return value;
    if (value is String && RegExp(r'^\d+$').hasMatch(value.trim())) {
      return int.tryParse(value.trim());
    }
    return null;
  }

  String? _validDate(dynamic value) {
    if (value is! String) return null;
    final text = value.trim();
    if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(text)) return null;
    final parsed = parseApiDate(text);
    if (parsed == null || toApiDate(parsed) != text) return null;
    if (parsed.year < 2000 || parsed.year > 2100) return null;
    return text;
  }

  bool _nameTaken(String name, {int? exceptId}) {
    final lowered = name.toLowerCase();
    return _supplies.any(
      (s) =>
          s['id'] != exceptId && (s['name'] as String).toLowerCase() == lowered,
    );
  }

  int _findIndex(int id) {
    final index = _supplies.indexWhere((s) => s['id'] == id);
    if (index < 0) throw ApiException(_t('error.notFound'), status: 404);
    return index;
  }

  int _newestFirst(Map<String, dynamic> a, Map<String, dynamic> b) {
    final c = (b['created_at'] as String).compareTo(a['created_at'] as String);
    return c != 0 ? c : (b['id'] as int).compareTo(a['id'] as int);
  }

  List<Map<String, dynamic>> _sortedSupplies() {
    final list = List<Map<String, dynamic>>.from(_supplies);
    list.sort((a, b) {
      final c = (a['name'] as String).toLowerCase().compareTo(
        (b['name'] as String).toLowerCase(),
      );
      return c != 0 ? c : (a['id'] as int).compareTo(b['id'] as int);
    });
    return list;
  }

  Map<String, dynamic> _serialize(Map<String, dynamic> r) {
    final quantity = r['quantity'] as int;
    final minStock = r['min_stock'] as int?;
    final expiry = r['expiry_date'] as String?;
    return {
      'id': r['id'],
      'name': r['name'],
      'category': r['category'],
      'quantity': quantity,
      'unit': r['unit'],
      'quantity_label': '$quantity ${_label(r['unit'] as String)}',
      'priority': r['priority'],
      'min_stock': minStock,
      'expiry_date': expiry,
      'expiry_label': _t('supply.expiry', {
        'date': expiry == null ? '--' : formatMonthYear(expiry),
      }),
      'is_expired': expiry != null && expiry.compareTo(_today()) < 0,
      'notes': r['notes'],
      'icon': r['icon'],
      'status': stockStatus(quantity, minStock),
      'per_person_daily': r['per_person_daily'],
      'sample': r['sample'] == true,
      'created_at': r['created_at'],
      'updated_at': r['updated_at'],
    };
  }

  Supply _toSupply(Map<String, dynamic> row) =>
      Supply.fromJson(_serialize(row));

  /// Validates user input and returns only the fields that should be written.
  Map<String, dynamic> _parseInput(
    Map<String, dynamic> body, {
    required bool partial,
  }) {
    final out = <String, dynamic>{};

    if (!partial || body.containsKey('name')) {
      final raw = body['name'];
      final name = raw is String
          ? raw.trim().replaceAll(RegExp(r'\s+'), ' ')
          : '';
      if (name.isEmpty || name.length > 100) {
        throw ApiException(_t('error.name'), status: 400);
      }
      out['name'] = name;
    }

    final enums = <String, List<String>>{
      'category': categories,
      'unit': units,
      'priority': priorities,
    };
    const fallbacks = {
      'category': 'Disaster Kit',
      'unit': 'Supply',
      'priority': 'Essential',
    };
    for (final entry in enums.entries) {
      final key = entry.key;
      if (body.containsKey(key)) {
        if (!entry.value.contains(body[key])) {
          throw ApiException(
            '$key must be one of: ${entry.value.join(', ')}',
            status: 400,
          );
        }
        out[key] = body[key];
      } else if (!partial) {
        out[key] = fallbacks[key];
      }
    }

    if (!partial || body.containsKey('quantity')) {
      final min = partial ? 0 : 1;
      final quantity = _asInt(body['quantity']);
      if (quantity == null || quantity < min || quantity > _maxNumber) {
        throw ApiException(
          _t('error.quantity', {'min': min, 'max': _maxNumber}),
          status: 400,
        );
      }
      out['quantity'] = quantity;
    }

    if (body.containsKey('min_stock')) {
      final raw = body['min_stock'];
      if (raw == null || (raw is String && raw.trim().isEmpty)) {
        out['min_stock'] = null;
      } else {
        final minStock = _asInt(raw);
        if (minStock == null || minStock > _maxNumber) {
          throw ApiException(
            _t('error.minStock', {'max': _maxNumber}),
            status: 400,
          );
        }
        out['min_stock'] = minStock;
      }
    } else if (!partial) {
      out['min_stock'] = null;
    }

    if (body.containsKey('expiry_date')) {
      final raw = body['expiry_date'];
      if (raw == null || (raw is String && raw.trim().isEmpty)) {
        out['expiry_date'] = null;
      } else {
        final date = _validDate(raw);
        if (date == null) {
          throw ApiException(_t('error.expiry'), status: 400);
        }
        out['expiry_date'] = date;
      }
    } else if (!partial) {
      out['expiry_date'] = null;
    }

    if (body.containsKey('notes')) {
      final raw = body['notes'];
      if (raw == null) {
        out['notes'] = '';
      } else if (raw is String && raw.trim().length <= 1000) {
        out['notes'] = raw.trim();
      } else {
        throw ApiException(_t('error.notes'), status: 400);
      }
    } else if (!partial) {
      out['notes'] = '';
    }

    if (body.containsKey('icon')) {
      if (!icons.contains(body['icon'])) {
        throw ApiException(
          'Icon must be one of: ${icons.join(', ')}',
          status: 400,
        );
      }
      out['icon'] = body['icon'];
    }

    if (body.containsKey('per_person_daily')) {
      final raw = body['per_person_daily'];
      if (raw == null || (raw is String && raw.trim().isEmpty)) {
        out['per_person_daily'] = null;
      } else {
        final value = raw is num ? raw : num.tryParse('$raw'.trim());
        if (value == null ||
            !value.isFinite ||
            value <= 0 ||
            value > _maxPerPersonDaily) {
          throw ApiException(
            _t('error.dailyNeed', {'max': _maxPerPersonDaily}),
            status: 400,
          );
        }
        out['per_person_daily'] = value.toDouble();
      }
    } else if (!partial) {
      out['per_person_daily'] = null;
    }

    if (body.containsKey('sample')) {
      if (body['sample'] is! bool) {
        throw const ApiException('Sample must be true or false', status: 400);
      }
      out['sample'] = body['sample'];
    }

    return out;
  }

  // ---- notifications & history (internal) ---------------------------------

  void _notify(
    int? supplyId,
    String type,
    String title,
    String message, {
    String? dedupeKey,
  }) {
    if (_settings['notifications_enabled'] != true) return;
    if (dedupeKey != null &&
        _notifications.any((n) => n['dedupe_key'] == dedupeKey)) {
      return;
    }
    _notifications.add({
      'id': _nextNotificationId++,
      'supply_id': supplyId,
      'type': type,
      'title': title,
      'message': message,
      'dedupe_key': dedupeKey,
      'dismissed': false,
      'created_at': _nowIso(),
    });
  }

  void _notifyStockChange(
    Map<String, dynamic>? before,
    Map<String, dynamic> after,
  ) {
    final previous = before == null
        ? 'available'
        : stockStatus(before['quantity'] as int, before['min_stock'] as int?);
    final current = stockStatus(
      after['quantity'] as int,
      after['min_stock'] as int?,
    );
    if (previous == current) return;

    final id = after['id'] as int;
    final name = after['name'];
    final quantity = after['quantity'];
    final unit = after['unit'];
    if (current == 'out') {
      _notify(
        id,
        'out',
        _t('notify.outTitle', {'name': name}),
        _t('notify.outBody'),
      );
    } else if (previous == 'out') {
      _notify(
        id,
        'available',
        _t('notify.availableTitle', {'name': name}),
        _t('notify.availableBody', {
          'amount': quantity,
          'unit': _label(unit as String),
        }),
      );
    } else if (current == 'low') {
      _notify(
        id,
        'low',
        _t('notify.lowTitle', {'name': name}),
        _t('notify.lowBody', {
          'amount': quantity,
          'unit': _label(unit as String),
        }),
      );
    }
  }

  void _recordHistory(
    Map<String, dynamic> supply,
    String type,
    int amount, {
    required String source,
  }) {
    _history.add({
      'id': _nextHistoryId++,
      'uid': _newUid(),
      'supply_id': supply['id'],
      'supply_uid': supply['uid'],
      'synced': false,
      'supply_name': supply['name'],
      'type': type,
      'amount': amount,
      'unit': supply['unit'],
      'title': _historyTitle(
        type,
        amount,
        supply['unit'] as String,
        supply['name'] as String,
      ),
      'source': source,
      'created_at': _nowIso(),
    });
  }

  /// Adds a warning for anything expired or expiring within 30 days (once each).
  /// Returns how many notifications were created.
  int _checkExpiry() {
    if (_settings['notifications_enabled'] != true) return 0;
    final today = _today();
    final limit = _addDays(today, _expiryWarningDays);
    final before = _notifications.length;
    for (final row in _supplies) {
      final expiry = row['expiry_date'] as String?;
      if (expiry == null || (row['quantity'] as int) <= 0) continue;
      if (expiry.compareTo(limit) > 0) continue;
      final expired = expiry.compareTo(today) < 0;
      final name = row['name'];
      _notify(
        row['id'] as int,
        'expiry',
        _t(expired ? 'notify.expiredTitle' : 'notify.expiringTitle', {
          'name': name,
        }),
        _t(expired ? 'notify.expiredBody' : 'notify.expiringBody', {
          'date': formatLongDate(expiry),
        }),
        dedupeKey:
            'expiry:${row['id']}:$expiry:${expired ? 'expired' : 'soon'}',
      );
    }
    return _notifications.length - before;
  }

  // ---- Dashboard -----------------------------------------------------------

  Future<Dashboard> getDashboard() async {
    await _ensureLoaded();
    if (_checkExpiry() + _runAgent() > 0) await _save();

    final supplies = _sortedSupplies().map(_toSupply).toList();
    final essential = supplies.where((s) => s.priority == 'Essential').toList();
    final outs = supplies.where((s) => s.status == 'out');
    final lows = supplies.where((s) => s.status == 'low');

    final attention = [
      ...outs.map(
        (s) => AttentionItem(
          id: s.id,
          name: s.name,
          status: 'out',
          message: _t('dash.outAlert', {'name': s.name}),
        ),
      ),
      ...lows.map(
        (s) => AttentionItem(
          id: s.id,
          name: s.name,
          status: 'low',
          message: _t('dash.lowAlert', {'name': s.name}),
        ),
      ),
    ];

    final recent = List<Map<String, dynamic>>.from(_history)
      ..sort(_newestFirst);

    return Dashboard(
      totalItems: supplies.length,
      available: supplies.where((s) => s.status != 'out').length,
      lowStock: lows.length,
      outOfStock: outs.length,
      essentialReady: essential
          .where((s) => s.status == 'available' && !s.isExpired)
          .length,
      essentialTotal: essential.length,
      attention: attention,
      recentActivity: recent.take(5).map(HistoryEntry.fromJson).toList(),
    );
  }

  // ---- Supplies ------------------------------------------------------------

  Future<List<Supply>> listSupplies({
    String search = '',
    String category = 'All',
  }) async {
    await _ensureLoaded();
    final term = search.trim().toLowerCase();
    return _sortedSupplies()
        .where(
          (s) =>
              term.isEmpty ||
              (s['name'] as String).toLowerCase().contains(term),
        )
        .where((s) => category == 'All' || s['category'] == category)
        .map(_toSupply)
        .toList();
  }

  Future<Supply> getSupply(int id) async {
    await _ensureLoaded();
    return _toSupply(_supplies[_findIndex(id)]);
  }

  Future<Supply> createSupply(Map<String, dynamic> body) async {
    await _ensureLoaded();
    final data = _parseInput(body, partial: false);
    if (_nameTaken(data['name'] as String)) {
      throw ApiException(_t('error.duplicate'), status: 409);
    }
    final ts = _nowIso();
    final row = <String, dynamic>{
      'id': _nextSupplyId++,
      'uid': _newUid(),
      ...data,
      'icon':
          data['icon'] ??
          _inferIcon(data['name'] as String, data['category'] as String),
      'created_at': ts,
      'updated_at': ts,
      'dirty': true,
    };
    _supplies.add(row);
    _recordHistory(row, 'added', row['quantity'] as int, source: sourceCreate);
    _notifyStockChange(null, row);
    await _save();
    _localChanged();
    return _toSupply(row);
  }

  Future<Supply> updateSupply(int id, Map<String, dynamic> body) async {
    await _ensureLoaded();
    final index = _findIndex(id);
    final patch = _parseInput(body, partial: true);
    if (patch.isEmpty) {
      throw const ApiException('No updatable fields provided', status: 400);
    }
    if (patch.containsKey('name') &&
        _nameTaken(patch['name'] as String, exceptId: id)) {
      throw ApiException(_t('error.duplicate'), status: 409);
    }
    final before = _supplies[index];
    final after = <String, dynamic>{
      ...before,
      ...patch,
      'updated_at': _nowIso(),
      'dirty': true,
    };
    _supplies[index] = after;

    // In a household the count is the sum of everyone's events, so a recount
    // is measured from that sum (it may be below zero after a conflict).
    final counted = _inHousehold
        ? _historyTotal(before['uid'] as String)
        : before['quantity'] as int;
    final delta = patch.containsKey('quantity')
        ? (after['quantity'] as int) - counted
        : 0;
    if (delta != 0) {
      _recordHistory(
        after,
        delta > 0 ? 'added' : 'used',
        delta.abs(),
        source: sourceEdit,
      );
    }
    _notifyStockChange(before, after);
    await _save();
    _localChanged();
    return _toSupply(after);
  }

  Future<void> deleteSupply(int id) async {
    await _ensureLoaded();
    final index = _findIndex(id);
    final row = _supplies.removeAt(index);
    // History is kept (just unlinked); notifications about the item are removed.
    for (final h in _history) {
      if (h['supply_id'] == id) h['supply_id'] = null;
    }
    _notifications.removeWhere((n) => n['supply_id'] == id);
    _queueSupplyDelete(row);
    await _save();
    _localChanged();
  }

  Future<Supply> _adjust(int id, String type, int amount) async {
    await _ensureLoaded();
    if (amount < 1 || amount > _maxNumber) {
      throw ApiException(_t('error.amount', {'max': _maxNumber}), status: 400);
    }
    final index = _findIndex(id);
    final before = _supplies[index];
    final current = before['quantity'] as int;

    if (type == 'used' && current < amount) {
      throw ApiException(
        _t('error.notEnough', {'amount': current}),
        status: 409,
      );
    }
    // In a household the count follows everyone's events (never below 0).
    final base = _inHousehold
        ? _historyTotal(before['uid'] as String)
        : current;
    final next = type == 'added' ? base + amount : base - amount;
    final quantity = _inHousehold ? math.max(0, next) : next;
    if (quantity > _maxNumber) {
      throw ApiException(_t('error.limit'), status: 409);
    }

    final after = <String, dynamic>{
      ...before,
      'quantity': quantity,
      'updated_at': _nowIso(),
    };
    _supplies[index] = after;
    _recordHistory(after, type, amount, source: sourceAdjust);
    _notifyStockChange(before, after);
    await _save();
    _localChanged();
    return _toSupply(after);
  }

  Future<Supply> addStock(int id, int amount) => _adjust(id, 'added', amount);

  Future<Supply> deductStock(int id, int amount) => _adjust(id, 'used', amount);

  // ---- History -------------------------------------------------------------

  Future<List<HistoryEntry>> listHistory({int limit = 100}) async {
    await _ensureLoaded();
    final rows = List<Map<String, dynamic>>.from(_history)..sort(_newestFirst);
    return rows.take(limit).map(HistoryEntry.fromJson).toList();
  }

  // ---- Notifications -------------------------------------------------------

  Future<List<AppNotification>> listNotifications() async {
    await _ensureLoaded();
    if (_checkExpiry() + _runAgent() > 0) await _save();
    final rows = _notifications.where((n) => n['dismissed'] != true).toList()
      ..sort(_newestFirst);
    return rows.map(AppNotification.fromJson).toList();
  }

  Future<void> clearNotifications() async {
    await _ensureLoaded();
    for (final n in _notifications) {
      n['dismissed'] = true;
    }
    await _save();
  }

  Future<void> dismissNotification(int id) async {
    await _ensureLoaded();
    final index = _notifications.indexWhere((n) => n['id'] == id);
    if (index < 0) {
      throw const ApiException('Notification not found', status: 404);
    }
    _notifications[index]['dismissed'] = true;
    await _save();
  }

  // ---- Insights & agent ----------------------------------------------------

  /// Real consumption of a supply: deductions made with [deductStock], not
  /// the initial stock or quantity edits. Rows saved before `source` existed
  /// count as real deductions.
  List<UsageEvent> _usageEvents(int supplyId) => _history
      .where(
        (h) =>
            h['supply_id'] == supplyId &&
            h['type'] == 'used' &&
            (h['source'] ?? sourceAdjust) == sourceAdjust,
      )
      .map(
        (h) => UsageEvent(
          DateTime.parse(h['created_at'] as String),
          h['amount'] as int,
        ),
      )
      .toList();

  /// Units of a supply used per day: F10 regression when there is enough
  /// history, otherwise the F1 moving average.
  double _dailyUsage(int supplyId) =>
      forecastDailyUsage(_usageEvents(supplyId), _now());

  /// Whole days from today until [expiry] (negative once expired).
  int? _daysToExpiry(String? expiry) {
    final date = parseApiDate(expiry);
    if (date == null) return null;
    final now = _now();
    return DateTime.utc(
      date.year,
      date.month,
      date.day,
    ).difference(DateTime.utc(now.year, now.month, now.day)).inDays;
  }

  ItemInsight _insightFor(Map<String, dynamic> row, AppSettings settings) {
    final id = row['id'] as int;
    final quantity = row['quantity'] as int;
    final priority = row['priority'] as String;
    final rate = _dailyUsage(id);
    final left = daysLeft(quantity, rate);
    final perPerson = (row['per_person_daily'] as num?)?.toDouble();
    final required = perPerson == null
        ? null
        : requiredUnits(perPerson, settings.householdSize, settings.targetDays);
    final toExpiry = _daysToExpiry(row['expiry_date'] as String?);
    final expired = toExpiry != null && toExpiry < 0;
    final usable = expired ? 0 : quantity;
    final missing = required == null ? 0.0 : required - usable;
    return ItemInsight(
      supplyId: id,
      name: row['name'] as String,
      priority: priority,
      quantity: quantity,
      unit: row['unit'] as String,
      icon: row['icon'] as String? ?? 'default',
      category: row['category'] as String,
      dailyUsage: rate,
      daysLeft: left,
      forecastLow: quantity > 0 && isForecastLow(left),
      perPersonDaily: perPerson,
      requiredUnits: required,
      shortfall: missing > 0 ? missing : 0.0,
      daysToExpiry: toExpiry,
      isExpired: expired,
      wasteRisk: toExpiry == null ? 0.0 : wasteRisk(quantity, rate, toExpiry),
      wasteFlag:
          quantity > 0 && !expired && isWasteRisk(quantity, rate, toExpiry),
      urgency: urgency(priority, left, settings.targetDays),
      rationPerDay: settings.disasterMode
          ? rationPerDay(quantity, settings.targetDays)
          : null,
    );
  }

  int _byUrgency(ItemInsight a, ItemInsight b) {
    final c = b.urgency.compareTo(a.urgency);
    return c != 0 ? c : a.name.toLowerCase().compareTo(b.name.toLowerCase());
  }

  /// Forecast and readiness numbers for one supply.
  Future<ItemInsight> getItemInsight(int id) async {
    await _ensureLoaded();
    return _insightFor(_supplies[_findIndex(id)], _currentSettings());
  }

  /// Everything the Readiness Assistant shows.
  Future<ReadinessReport> getReadiness() async {
    await _ensureLoaded();
    final settings = _currentSettings();
    final items = _sortedSupplies()
        .map((r) => _insightFor(r, settings))
        .toList();
    final score = readinessScore(
      [
        for (final i in items)
          ReadinessItem(
            priority: i.priority,
            quantity: i.quantity,
            perPersonDaily: i.perPersonDaily,
            isExpired: i.isExpired,
          ),
      ],
      householdSize: settings.householdSize,
      targetDays: settings.targetDays,
    );
    final restock = items.where((i) => i.shortfall > 0).toList()
      ..sort((a, b) {
        final c = weightOf(b.priority).compareTo(weightOf(a.priority));
        return c != 0 ? c : b.shortfall.compareTo(a.shortfall);
      });
    return ReadinessReport(
      score: score,
      warning: score != null && score < readinessWarningScore,
      householdSize: settings.householdSize,
      targetDays: settings.targetDays,
      disasterMode: settings.disasterMode,
      items: items,
      urgent: items.where((i) => i.urgency > 0).toList()..sort(_byUrgency),
      restock: restock,
      rations: settings.disasterMode
          ? items
                .where(
                  (i) =>
                      i.quantity > 0 &&
                      i.daysLeft != null &&
                      i.daysLeft! < settings.targetDays,
                )
                .toList()
          : const [],
      wasteRisk: items.where((i) => i.wasteFlag).toList()
        ..sort((a, b) => b.wasteRisk.compareTo(a.wasteRisk)),
    );
  }

  /// True when [amount] is far from this supply's usual deductions, so the
  /// app can ask "Continue?" first. Never blocks the deduction.
  Future<bool> isUnusualDeduction(int id, int amount) async {
    await _ensureLoaded();
    _findIndex(id);
    final past = _usageEvents(id).map((e) => e.amount).toList();
    return isUnusualAmount(amount, past);
  }

  /// F11 ration plan for [reliefDays] (default: target days), covering Water
  /// (icon `water`) and Food (category Food) items with a daily need set.
  /// Null when there are no such items.
  Future<RationPlan?> getRationPlan({int? reliefDays}) async {
    await _ensureLoaded();
    final settings = _currentSettings();
    final days = reliefDays ?? settings.targetDays;
    if (days < _targetDaysRange.min || days > _targetDaysRange.max) {
      throw ApiException(
        _t('error.reliefDays', {
          'min': _targetDaysRange.min,
          'max': _targetDaysRange.max,
        }),
        status: 400,
      );
    }
    final items = [for (final row in _sortedSupplies()) ?_rationItem(row)];
    if (items.isEmpty) return null;
    return planRations(
      items,
      householdSize: settings.householdSize,
      reliefDays: days,
    );
  }

  RationPlanItem? _rationItem(Map<String, dynamic> row) {
    final perPerson = (row['per_person_daily'] as num?)?.toDouble();
    if (perPerson == null) return null;
    final group = row['icon'] == 'water'
        ? 'water'
        : row['category'] == 'Food'
        ? 'food'
        : null;
    if (group == null) return null;
    final toExpiry = _daysToExpiry(row['expiry_date'] as String?);
    final expired = toExpiry != null && toExpiry < 0;
    return RationPlanItem(
      supplyId: row['id'] as int,
      name: row['name'] as String,
      unit: row['unit'] as String,
      group: group,
      quantity: expired ? 0 : row['quantity'] as int,
      perPersonDaily: perPerson,
    );
  }

  String _daysText(double days) {
    if (days < 1) return _t('agent.lessThanDay');
    final rounded = days.round();
    return _t(rounded == 1 ? 'agent.days.one' : 'agent.days.other', {
      'count': rounded,
    });
  }

  String _rateText(double rate) => rate == rate.roundToDouble()
      ? rate.toStringAsFixed(0)
      : rate.toStringAsFixed(1);

  /// The ReadyStock agent's notification step. Alerts about the most urgent
  /// supplies (at most [_forecastAlertsPerDay] a day, each once a day) and
  /// about stock likely to expire before it is used. Returns how many
  /// notifications were created.
  int _runAgent() {
    if (_settings['notifications_enabled'] != true) return 0;
    final before = _notifications.length;
    final settings = _currentSettings();
    final today = _today();
    final rows = {for (final r in _supplies) r['id'] as int: r};
    final items = [for (final r in rows.values) _insightFor(r, settings)];

    final alertedToday = _notifications
        .where((n) => (n['dedupe_key'] as String? ?? '').endsWith(':$today'))
        .where((n) => n['type'] == 'forecast')
        .map((n) => n['supply_id'])
        .toSet();
    var remaining = _forecastAlertsPerDay - alertedToday.length;
    final urgent = items.where((i) => i.quantity > 0 && i.urgency > 0).toList()
      ..sort(_byUrgency);
    for (final i in urgent) {
      if (remaining <= 0) break;
      if (alertedToday.contains(i.supplyId)) continue;
      _notify(
        i.supplyId,
        'forecast',
        _t('agent.forecastTitle', {
          'name': i.name,
          'days': _daysText(i.daysLeft!),
        }),
        _t('agent.forecastBody', {
          'rate': _rateText(i.dailyUsage),
          'unit': _label(i.unit),
        }),
        dedupeKey: 'forecast:${i.supplyId}:$today',
      );
      remaining--;
    }

    for (final i in items.where((i) => i.wasteFlag)) {
      final expiry = rows[i.supplyId]!['expiry_date'];
      _notify(
        i.supplyId,
        'waste',
        _t('agent.wasteTitle', {'name': i.name}),
        _t('details.wasteWarning', {
          'amount': i.wasteRisk.ceil(),
          'unit': _label(i.unit),
        }),
        dedupeKey: 'waste:${i.supplyId}:$expiry',
      );
    }
    return _notifications.length - before;
  }

  // ---- F7 typhoon awareness ------------------------------------------------

  /// Reads current storms (at most once per [typhoonCheckInterval]) and adds
  /// a `disaster_alert` notification for each one near the user's region,
  /// or affecting the Philippines at alert level Orange or Red; once per
  /// storm per day. Offline or any data problem: skipped silently and
  /// retried next time. Returns how many notifications were created.
  Future<int> checkTyphoons() => _typhoonCheck ??= _checkTyphoons()
      .whenComplete(() => _typhoonCheck = null);

  Future<int> _checkTyphoons() async {
    await _ensureLoaded();
    final source = _cyclones;
    if (source == null) return 0;
    final last = DateTime.tryParse(_typhoonCheckedAt ?? '');
    if (last != null) {
      final since = _now().difference(last);
      // A clock set backwards counts as due, so the check is not stuck.
      if (!since.isNegative && since < typhoonCheckInterval) return 0;
    }

    final List<CycloneEvent> events;
    try {
      events = await source();
    } on TyphoonUnavailable {
      return 0; // Offline: try again on the next open or refresh.
    }

    _typhoonCheckedAt = _nowIso();
    final nearby = nearbyCyclones(
      events,
      region: regionByCode(_settings['region']),
      radiusKm: typhoonRadiusKm,
    );
    final score = nearby.isEmpty ? null : (await getReadiness()).score;
    final before = _notifications.length;
    for (final storm in nearby) {
      _notifyCyclone(storm, score);
    }
    await _save();
    return _notifications.length - before;
  }

  void _notifyCyclone(NearbyCyclone storm, double? score) {
    final e = storm.event;
    final level = switch (e.alertLevel) {
      'Red' => _t('typhoon.levelRed'),
      'Orange' => _t('typhoon.levelOrange'),
      _ => _t('typhoon.levelGreen'),
    };
    final near =
        storm.distanceKm != null && storm.distanceKm! <= typhoonRadiusKm;
    _notify(
      null,
      'disaster_alert',
      _t(near ? 'typhoon.nearTitle' : 'typhoon.phTitle', {
        'name': e.displayName,
      }),
      score == null
          ? _t('typhoon.bodyNoScore', {'level': level})
          : _t('typhoon.body', {'level': level, 'score': score.round()}),
      dedupeKey: 'typhoon:${e.eventId}:${_today()}',
    );
  }

  Future<TyphoonStatus> getTyphoonStatus() async {
    await _ensureLoaded();
    final checked = DateTime.tryParse(_typhoonCheckedAt ?? '');
    return TyphoonStatus(
      checkedAt: checked?.toLocal(),
      region: _currentSettings().region,
    );
  }

  // ---- Settings & data -----------------------------------------------------

  /// A saved whole-number setting, or [fallback] if missing or out of range.
  int _intSetting(String key, ({int min, int max}) range, int fallback) {
    final value = _settings[key];
    return value is int && value >= range.min && value <= range.max
        ? value
        : fallback;
  }

  AppSettings _currentSettings() {
    final language = _settings['language'];
    final tutorial = _settings['tutorial_version_done'];
    return AppSettings(
      notificationsEnabled: _settings['notifications_enabled'] == true,
      language: languages.contains(language) ? language as String : 'English',
      householdSize: _intSetting(
        'household_size',
        _householdRange,
        _defaultHouseholdSize,
      ),
      targetDays: _intSetting(
        'target_days',
        _targetDaysRange,
        _defaultTargetDays,
      ),
      disasterMode: _settings['disaster_mode'] == true,
      tutorialVersionDone: tutorial is int && tutorial >= 0 ? tutorial : 0,
      region: regionByCode(_settings['region'])?.code,
    );
  }

  int _parseIntSetting(
    Map<String, dynamic> patch,
    String key,
    String label,
    ({int min, int max}) range,
  ) {
    final value = _asInt(patch[key]);
    if (value == null || value < range.min || value > range.max) {
      throw ApiException(
        _t('error.settingRange', {
          'label': label,
          'min': range.min,
          'max': range.max,
        }),
        status: 400,
      );
    }
    return value;
  }

  Future<AppSettings> getSettings() async {
    await _ensureLoaded();
    return _currentSettings();
  }

  Future<AppSettings> updateSettings(Map<String, dynamic> patch) async {
    await _ensureLoaded();
    if (patch.isEmpty) {
      throw const ApiException('Provide at least one setting', status: 400);
    }
    if (patch.containsKey('notifications_enabled')) {
      if (patch['notifications_enabled'] is! bool) {
        throw const ApiException(
          'Notifications must be true or false',
          status: 400,
        );
      }
      _settings['notifications_enabled'] = patch['notifications_enabled'];
    }
    if (patch.containsKey('language')) {
      if (!languages.contains(patch['language'])) {
        throw ApiException(
          'Language must be one of: ${languages.join(', ')}',
          status: 400,
        );
      }
      _settings['language'] = patch['language'];
    }
    if (patch.containsKey('household_size')) {
      _settings['household_size'] = _parseIntSetting(
        patch,
        'household_size',
        _t('settings.household'),
        _householdRange,
      );
    }
    if (patch.containsKey('target_days')) {
      _settings['target_days'] = _parseIntSetting(
        patch,
        'target_days',
        _t('settings.targetDays'),
        _targetDaysRange,
      );
    }
    if (patch.containsKey('disaster_mode')) {
      if (patch['disaster_mode'] is! bool) {
        throw const ApiException(
          'Disaster mode must be true or false',
          status: 400,
        );
      }
      _settings['disaster_mode'] = patch['disaster_mode'];
    }
    if (patch.containsKey('tutorial_version_done')) {
      _settings['tutorial_version_done'] = _parseIntSetting(
        patch,
        'tutorial_version_done',
        'Tutorial version',
        (min: 0, max: _maxNumber),
      );
    }
    if (patch.containsKey('region')) {
      final region = patch['region'];
      if (region != null && regionByCode(region) == null) {
        throw const ApiException('Unknown region', status: 400);
      }
      _settings['region'] = region;
    }
    await _save();
    return _currentSettings();
  }

  Map<String, dynamic> _settingsJson(AppSettings s) => {
    'notifications_enabled': s.notificationsEnabled,
    'language': s.language,
    'household_size': s.householdSize,
    'target_days': s.targetDays,
    'disaster_mode': s.disasterMode,
    'tutorial_version_done': s.tutorialVersionDone,
    'region': s.region,
  };

  /// Full export of everything stored on the device.
  Future<Map<String, dynamic>> getBackup() async {
    await _ensureLoaded();
    return {
      'version': 1,
      'exported_at': _nowIso(),
      'settings': _settingsJson(_currentSettings()),
      'supplies': _supplies,
      'usage_history': _history,
      'notifications': _notifications,
      'shopping_list': _shopping,
    };
  }

  Future<void> clearAllData() async {
    await _ensureLoaded();
    _supplies = [];
    _history = [];
    _notifications = [];
    _shopping = [];
    _shoppingChecked = {};
    _nextSupplyId = 1;
    _nextHistoryId = 1;
    _nextNotificationId = 1;
    _nextShoppingId = 1;
    _typhoonCheckedAt = null;
    // This phone only: the next sync brings the household's data back.
    _syncCursor = 0;
    _supplyDeletes = [];
    _shoppingDeletes = [];
    _tickChanges = {};
    await _save();
  }

  // ---- shopping list (I4) ---------------------------------------------------

  /// Restock items first (in restock order), then items the user added.
  /// A tick on a restock item is dropped once it leaves the restock list
  /// (restocked, deleted, or no longer short), so it never comes back ticked.
  Future<List<ShoppingItem>> getShoppingList() async {
    final restock = (await getReadiness()).restock;
    final onList = {for (final i in restock) i.supplyId};
    final stale = _shoppingChecked.difference(onList);
    if (stale.isNotEmpty) {
      _shoppingChecked.removeAll(stale);
      await _save();
    }
    return [
      for (final i in restock)
        ShoppingItem(
          supplyId: i.supplyId,
          name: i.name,
          amount: wholeUnits(i.shortfall),
          unit: i.unit,
          have: i.quantity,
          need: i.requiredUnits,
          checked: _shoppingChecked.contains(i.supplyId),
        ),
      for (final row in _shopping) _manualShoppingItem(row),
    ];
  }

  ShoppingItem _manualShoppingItem(Map<String, dynamic> row) => ShoppingItem(
    manualId: row['id'] as int,
    name: row['name'] as String,
    amount: row['quantity'] as int?,
    checked: row['checked'] == true,
  );

  /// Adds an item to the shopping list: `name` (required) and an optional
  /// whole-number `quantity`.
  Future<ShoppingItem> addShoppingItem(Map<String, dynamic> body) async {
    await _ensureLoaded();
    final raw = body['name'];
    final name = raw is String
        ? raw.trim().replaceAll(RegExp(r'\s+'), ' ')
        : '';
    if (name.isEmpty || name.length > 100) {
      throw ApiException(_t('error.name'), status: 400);
    }
    final rawQuantity = body['quantity'];
    int? quantity;
    if (rawQuantity != null && rawQuantity != '') {
      quantity = _asInt(rawQuantity);
      if (quantity == null || quantity < 1 || quantity > _maxNumber) {
        throw ApiException(
          _t('error.quantity', {'min': 1, 'max': _maxNumber}),
          status: 400,
        );
      }
    }
    final now = _nowIso();
    final row = <String, dynamic>{
      'id': _nextShoppingId++,
      'uid': _newUid(),
      'name': name,
      'quantity': quantity,
      'checked': false,
      'created_at': now,
      'updated_at': now,
      'dirty': true,
    };
    _shopping.add(row);
    await _save();
    _localChanged();
    return _manualShoppingItem(row);
  }

  /// Ticks or unticks a shopping list line, by [ShoppingItem.key].
  Future<void> setShoppingChecked(String key, bool checked) async {
    await _ensureLoaded();
    final manual = _shoppingKeyId(key, 'manual-');
    final supply = _shoppingKeyId(key, 'supply-');
    if (manual != null) {
      _shoppingRow(manual)
        ..['checked'] = checked
        ..['updated_at'] = _nowIso()
        ..['dirty'] = true;
    } else if (supply != null) {
      final restock = (await getReadiness()).restock;
      if (!restock.any((i) => i.supplyId == supply)) {
        throw ApiException(_t('error.notOnList'), status: 404);
      }
      checked ? _shoppingChecked.add(supply) : _shoppingChecked.remove(supply);
      _queueTick(supply, checked);
    } else {
      throw ApiException(_t('error.notOnList'), status: 404);
    }
    await _save();
    _localChanged();
  }

  /// Removes an item the user added. Restock items leave the list by
  /// restocking them.
  Future<void> removeShoppingItem(int manualId) async {
    await _ensureLoaded();
    final row = _shoppingRow(manualId);
    _shopping.remove(row);
    _queueShoppingDelete(row);
    await _save();
    _localChanged();
  }

  /// Removes every ticked item the user added.
  Future<void> clearCheckedShopping() async {
    await _ensureLoaded();
    final ticked = _shopping.where((r) => r['checked'] == true).toList();
    _shopping.removeWhere((r) => r['checked'] == true);
    ticked.forEach(_queueShoppingDelete);
    await _save();
    _localChanged();
  }

  int? _shoppingKeyId(String key, String prefix) => key.startsWith(prefix)
      ? int.tryParse(key.substring(prefix.length))
      : null;

  Map<String, dynamic> _shoppingRow(int id) => _shopping.firstWhere(
    (r) => r['id'] == id,
    orElse: () => throw ApiException(_t('error.notOnList'), status: 404),
  );
}
