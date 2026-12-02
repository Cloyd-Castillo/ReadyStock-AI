// On-device data store. This replaces the old Node/Express backend: every rule
// (stock status, notifications, history, dashboard numbers) lives here, and the
// data is saved on the phone. Pure Dart (no Flutter imports) so it is easy to test.

import 'dart:convert';

import '../models/models.dart';
import '../utils/format.dart';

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
  LocalStore(this._storage, {DateTime Function()? now})
    : _now = now ?? DateTime.now;

  final KeyValueStorage _storage;
  final DateTime Function() _now;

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

  // ---- in-memory copy of the database -------------------------------------

  bool _loaded = false;
  Future<void>? _loading;
  List<Map<String, dynamic>> _supplies = [];
  List<Map<String, dynamic>> _history = [];
  List<Map<String, dynamic>> _notifications = [];
  Map<String, dynamic> _settings = {
    'notifications_enabled': true,
    'language': 'English',
  };
  int _nextSupplyId = 1;
  int _nextHistoryId = 1;
  int _nextNotificationId = 1;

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
      } catch (_) {
        // Do not overwrite data we could not read.
        throw const ApiException('Saved data could not be read.');
      }
    }
    _loaded = true;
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

  String _historyTitle(String type, int amount, String unit, String name) {
    final verb = type == 'added' ? 'Added' : 'Used';
    return unit == 'Supply'
        ? '$verb $amount $name'
        : '$verb $amount $unit of $name';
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
    if (index < 0) throw const ApiException('Supply not found', status: 404);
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
      'quantity_label': '$quantity ${r['unit']}',
      'priority': r['priority'],
      'min_stock': minStock,
      'expiry_date': expiry,
      'expiry_label': expiry == null
          ? 'Exp: --'
          : 'Exp: ${formatMonthYear(expiry)}',
      'is_expired': expiry != null && expiry.compareTo(_today()) < 0,
      'notes': r['notes'],
      'icon': r['icon'],
      'status': stockStatus(quantity, minStock),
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
        throw const ApiException(
          'Name is required and must be at most 100 characters',
          status: 400,
        );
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
          'Quantity must be a whole number from $min to $_maxNumber',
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
            'Min. stock must be a whole number from 0 to $_maxNumber',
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
          throw const ApiException(
            'Expiry date must be a valid date between 2000 and 2100',
            status: 400,
          );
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
        throw const ApiException(
          'Notes must be text of at most 1000 characters',
          status: 400,
        );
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
      _notify(id, 'out', '$name is out of stock', 'Please restock soon.');
    } else if (previous == 'out') {
      _notify(
        id,
        'available',
        '$name is now available',
        '$quantity $unit in stock',
      );
    } else if (current == 'low') {
      _notify(id, 'low', '$name is low', 'Only $quantity $unit left');
    }
  }

  void _recordHistory(Map<String, dynamic> supply, String type, int amount) {
    _history.add({
      'id': _nextHistoryId++,
      'supply_id': supply['id'],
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
        expired ? '$name has expired' : '$name is near expiration',
        expired
            ? 'Expired on ${formatLongDate(expiry)}'
            : 'Expires on ${formatLongDate(expiry)}',
        dedupeKey:
            'expiry:${row['id']}:$expiry:${expired ? 'expired' : 'soon'}',
      );
    }
    return _notifications.length - before;
  }

  // ---- Dashboard -----------------------------------------------------------

  Future<Dashboard> getDashboard() async {
    await _ensureLoaded();
    if (_checkExpiry() > 0) await _save();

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
          message: '${s.name} is out of stock!',
        ),
      ),
      ...lows.map(
        (s) => AttentionItem(
          id: s.id,
          name: s.name,
          status: 'low',
          message: '${s.name} is running low!',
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
      throw const ApiException(
        'A supply with this name already exists',
        status: 409,
      );
    }
    final ts = _nowIso();
    final row = <String, dynamic>{
      'id': _nextSupplyId++,
      ...data,
      'icon':
          data['icon'] ??
          _inferIcon(data['name'] as String, data['category'] as String),
      'created_at': ts,
      'updated_at': ts,
    };
    _supplies.add(row);
    _recordHistory(row, 'added', row['quantity'] as int);
    _notifyStockChange(null, row);
    await _save();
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
      throw const ApiException(
        'A supply with this name already exists',
        status: 409,
      );
    }
    final before = _supplies[index];
    final after = <String, dynamic>{
      ...before,
      ...patch,
      'updated_at': _nowIso(),
    };
    _supplies[index] = after;

    final delta = (after['quantity'] as int) - (before['quantity'] as int);
    if (delta != 0) {
      _recordHistory(after, delta > 0 ? 'added' : 'used', delta.abs());
    }
    _notifyStockChange(before, after);
    await _save();
    return _toSupply(after);
  }

  Future<void> deleteSupply(int id) async {
    await _ensureLoaded();
    final index = _findIndex(id);
    _supplies.removeAt(index);
    // History is kept (just unlinked); notifications about the item are removed.
    for (final h in _history) {
      if (h['supply_id'] == id) h['supply_id'] = null;
    }
    _notifications.removeWhere((n) => n['supply_id'] == id);
    await _save();
  }

  Future<Supply> _adjust(int id, String type, int amount) async {
    await _ensureLoaded();
    if (amount < 1 || amount > _maxNumber) {
      throw ApiException(
        'Amount must be a whole number from 1 to $_maxNumber',
        status: 400,
      );
    }
    final index = _findIndex(id);
    final before = _supplies[index];
    final current = before['quantity'] as int;

    if (type == 'used' && current < amount) {
      throw ApiException(
        'Not enough stock: only $current available.',
        status: 409,
      );
    }
    final quantity = type == 'added' ? current + amount : current - amount;
    if (quantity > _maxNumber) {
      throw const ApiException('Quantity limit exceeded', status: 409);
    }

    final after = <String, dynamic>{
      ...before,
      'quantity': quantity,
      'updated_at': _nowIso(),
    };
    _supplies[index] = after;
    _recordHistory(after, type, amount);
    _notifyStockChange(before, after);
    await _save();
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
    if (_checkExpiry() > 0) await _save();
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

  // ---- Settings & data -----------------------------------------------------

  AppSettings _currentSettings() {
    final language = _settings['language'];
    return AppSettings(
      notificationsEnabled: _settings['notifications_enabled'] == true,
      language: languages.contains(language) ? language as String : 'English',
    );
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
    await _save();
    return _currentSettings();
  }

  /// Full export of everything stored on the device.
  Future<Map<String, dynamic>> getBackup() async {
    await _ensureLoaded();
    return {
      'version': 1,
      'exported_at': _nowIso(),
      'settings': {
        'notifications_enabled': _currentSettings().notificationsEnabled,
        'language': _currentSettings().language,
      },
      'supplies': _supplies,
      'usage_history': _history,
      'notifications': _notifications,
    };
  }

  Future<void> clearAllData() async {
    await _ensureLoaded();
    _supplies = [];
    _history = [];
    _notifications = [];
    _nextSupplyId = 1;
    _nextHistoryId = 1;
    _nextNotificationId = 1;
    await _save();
  }
}
