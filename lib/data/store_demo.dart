part of 'store.dart';

// D7 demo data: replaces this phone's data with a saved backup (the 90-day
// sample from analysis/), moved forward in time so its last day is today.
// Without the move, a demo given weeks later would show no recent usage and
// so no forecasts.

extension StoreDemo on LocalStore {
  /// Replaces all data with [backup] (the JSON layout of [getBackup]).
  /// Dates move by whole days so the backup's export day becomes today.
  /// Household size, target days and disaster mode come from the backup;
  /// language, notifications, tutorial and region stay as they are.
  /// Not allowed while in a family household (it would be shared).
  /// Returns the number of supplies loaded.
  Future<int> loadDemoData(Map<String, dynamic> backup) async {
    await _ensureLoaded();
    if (_inHousehold) {
      throw ApiException(_t('demo.inHousehold'), status: 409);
    }
    final supplies = _rows(backup['supplies']);
    final history = _rows(backup['usage_history']);
    final exportedAt = DateTime.tryParse('${backup['exported_at']}');
    if (supplies.isEmpty || exportedAt == null) {
      throw ApiException(_t('demo.invalid'), status: 400);
    }

    final now = _now();
    final exportDay = exportedAt.toLocal();
    final shift = DateTime.utc(now.year, now.month, now.day)
        .difference(
          DateTime.utc(exportDay.year, exportDay.month, exportDay.day),
        )
        .inDays;
    String move(Object? iso) =>
        DateTime.parse(iso as String)
            .add(Duration(days: shift))
            .toUtc()
            .toIso8601String();

    // New uids, so two phones that both load the demo stay separate items
    // until a household merges them by name.
    final uidFor = <Object?, String>{};
    _supplies = [
      for (final s in supplies)
        {
          ...s,
          'uid': uidFor[s['uid']] = _newUid(),
          'quantity': s['quantity'],
          'sample': false,
          'dirty': true,
          'created_at': move(s['created_at']),
          'updated_at': move(s['updated_at']),
          'expiry_date': s['expiry_date'] == null
              ? null
              : _addDays(s['expiry_date'] as String, shift),
        },
    ];
    _history = [
      for (final (i, h) in history.indexed)
        {
          ...h,
          'id': i + 1,
          'uid': _newUid(),
          'supply_uid': uidFor[h['supply_uid']] ?? _newUid(),
          'synced': false,
          'title': _historyTitle(
            h['type'] as String,
            h['amount'] as int,
            h['unit'] as String,
            h['supply_name'] as String,
          ),
          'created_at': move(h['created_at']),
        },
    ];
    _nextSupplyId = _supplies.map((s) => s['id'] as int).fold(0, math.max) + 1;
    _nextHistoryId = _history.length + 1;

    _notifications = [];
    _nextNotificationId = 1;
    _shopping = [];
    _nextShoppingId = 1;
    _shoppingChecked = {};
    _typhoonCheckedAt = null;
    _syncCursor = 0;
    _lastSyncedAt = null;
    _supplyDeletes = [];
    _shoppingDeletes = [];
    _tickChanges = {};

    final settings = Map<String, dynamic>.from(
      backup['settings'] as Map? ?? const {},
    );
    for (final key in ['household_size', 'target_days', 'disaster_mode']) {
      if (settings[key] != null) _settings[key] = settings[key];
    }

    // Low and out-of-stock notices, as if each item had just been added.
    for (final row in _supplies) {
      _notifyStockChange(null, row);
    }
    await _save();
    _localChanged();
    return _supplies.length;
  }
}
