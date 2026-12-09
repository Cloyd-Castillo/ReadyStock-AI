part of 'store.dart';

// F9 family sync, store side: what this phone sends, and how it takes in what
// the other members changed. The network part is in sync.dart.
//
// - Every supply, history event and shopping item has a random `uid`; the
//   int ids stay local.
// - History is append-only and shared, so a supply's count is everyone's
//   `added` minus `used`. Below zero (two people used the last items at the
//   same time) shows 0 and asks the user to recount.
// - Supply details and shopping items: the newest edit wins (the server
//   decides and sends its version back when the phone's edit lost).
// - Sample items from the tutorial are never sent.

final math.Random _secureRandom = math.Random.secure();

/// Most rows per request; the server's limits.
const _batchSupplies = 100;
const _batchHistory = 200;
const _batchShopping = 100;

extension StoreSync on LocalStore {
  // ---- ids and helpers ------------------------------------------------------

  /// 128 random bits as 32 hex characters.
  String _newUid() => [
    for (var i = 0; i < 16; i++)
      _secureRandom.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ].join();

  /// The same uid on every phone for the tick of one restock item: each hex
  /// digit of the supply's uid flipped.
  String _tickUid(String supplyUid) => [
    for (final c in supplyUid.split(''))
      (15 - int.parse(c, radix: 16)).toRadixString(16),
  ].join();

  bool get _inHousehold => _syncAccount?['household'] != null;

  void _localChanged() {
    for (final listener in List.of(_changeListeners)) {
      listener();
    }
  }

  /// Called after every change made on this phone (the sync engine uses it
  /// to sync a few seconds later).
  void addLocalChangeListener(void Function() listener) =>
      _changeListeners.add(listener);

  void removeLocalChangeListener(void Function() listener) =>
      _changeListeners.remove(listener);

  Map<String, dynamic>? _supplyByUid(String uid) {
    for (final s in _supplies) {
      if (s['uid'] == uid) return s;
    }
    return null;
  }

  /// Everyone's `added` minus `used` for one supply.
  int _historyTotal(String uid) {
    var total = 0;
    for (final h in _history) {
      if (h['supply_uid'] != uid) continue;
      final amount = h['amount'] as int;
      total += h['type'] == 'added' ? amount : -amount;
    }
    return total;
  }

  static bool _isAfter(String a, String b) =>
      DateTime.parse(a).isAfter(DateTime.parse(b));

  /// Gives rows saved before sync existed a uid. Returns true if any changed.
  bool _ensureSyncIds() {
    var changed = false;
    for (final s in _supplies) {
      if (s['uid'] == null) {
        s['uid'] = _newUid();
        changed = true;
      }
    }
    final uidById = {for (final s in _supplies) s['id']: s['uid']};
    for (final h in _history) {
      if (h['uid'] == null) {
        h['uid'] = _newUid();
        changed = true;
      }
      if (h['supply_uid'] == null) {
        // History of a deleted supply gets an id of its own.
        h['supply_uid'] = uidById[h['supply_id']] ?? _newUid();
        changed = true;
      }
    }
    for (final r in _shopping) {
      if (r['uid'] == null) {
        r['uid'] = _newUid();
        r['updated_at'] ??= r['created_at'];
        changed = true;
      }
    }
    return changed;
  }

  // ---- queueing local changes -------------------------------------------------

  Map<String, dynamic> _supplyData(Map<String, dynamic> row) => {
    'name': row['name'],
    'category': row['category'],
    'unit': row['unit'],
    'priority': row['priority'],
    'icon': row['icon'],
    'min_stock': row['min_stock'],
    'per_person_daily': row['per_person_daily'],
    'expiry_date': row['expiry_date'],
    'notes': row['notes'] ?? '',
  };

  void _queueSupplyDelete(Map<String, dynamic> row) {
    if (row['sample'] == true) return;
    final now = _nowIso();
    _supplyDeletes.removeWhere((d) => d['uid'] == row['uid']);
    _supplyDeletes.add({
      'uid': row['uid'],
      'updated_at': now,
      'deleted_at': now,
      'data': _supplyData(row),
    });
  }

  void _queueShoppingDelete(Map<String, dynamic> row) {
    final now = _nowIso();
    _shoppingDeletes.add({
      'uid': row['uid'],
      'updated_at': now,
      'deleted_at': now,
      'data': {
        'name': row['name'],
        'quantity': row['quantity'],
        'checked': row['checked'] == true,
        'supply_uid': null,
      },
    });
  }

  void _queueTick(int supplyId, bool checked) {
    final row = _supplies.firstWhere((s) => s['id'] == supplyId);
    if (row['sample'] == true) return;
    _tickChanges[row['uid'] as String] = {
      'checked': checked,
      'updated_at': _nowIso(),
    };
  }

  // ---- account and status (public) ---------------------------------------------

  Future<SyncAccount?> getSyncAccount() async {
    await _ensureLoaded();
    final account = _syncAccount;
    return account == null ? null : SyncAccount.fromJson(account);
  }

  /// Saves what the Family sync screen shows: `server_url`, `email`, `name`
  /// and `household` (or null when signed out). Never the token.
  Future<void> saveSyncAccount(Map<String, dynamic>? account) async {
    await _ensureLoaded();
    _syncAccount = account;
    await _save();
  }

  Future<SyncStatus> getSyncStatus() async {
    await _ensureLoaded();
    final sampleUids = _sampleUids();
    final pending =
        _supplies
            .where((s) => s['dirty'] == true && s['sample'] != true)
            .length +
        _supplyDeletes.length +
        _history
            .where(
              (h) =>
                  h['synced'] != true && !sampleUids.contains(h['supply_uid']),
            )
            .length +
        _shopping.where((r) => r['dirty'] == true).length +
        _shoppingDeletes.length +
        _tickChanges.length;
    final last = DateTime.tryParse(_lastSyncedAt ?? '');
    return SyncStatus(lastSyncedAt: last?.toLocal(), pending: pending);
  }

  Set<Object?> _sampleUids() => {
    for (final s in _supplies)
      if (s['sample'] == true) s['uid'],
  };

  /// After creating or joining a household: send everything on this phone
  /// and read everything the household has.
  Future<void> beginHouseholdSync() async {
    await _ensureLoaded();
    _syncCursor = 0;
    for (final s in _supplies) {
      s['dirty'] = true;
    }
    for (final h in _history) {
      h['synced'] = false;
    }
    for (final r in _shopping) {
      r['dirty'] = true;
    }
    final now = _nowIso();
    for (final id in _shoppingChecked) {
      final row = _supplies.where((s) => s['id'] == id).firstOrNull;
      if (row != null) {
        _tickChanges[row['uid'] as String] = {
          'checked': true,
          'updated_at': now,
        };
      }
    }
    await _save();
  }

  /// After leaving a household or signing out: the phone keeps its data,
  /// and nothing is queued for a household any more.
  Future<void> endHouseholdSync() async {
    await _ensureLoaded();
    _syncCursor = 0;
    _lastSyncedAt = null;
    _supplyDeletes = [];
    _shoppingDeletes = [];
    _tickChanges = {};
    await _save();
  }

  // ---- one sync round ----------------------------------------------------------

  /// Old data: makes each supply's count match its history before sending,
  /// by adding one correcting event. Returns true if any were added.
  bool _reconcileCounts() {
    if (!_inHousehold) return false;
    var changed = false;
    for (final row in List.of(_supplies)) {
      if (row['sample'] == true) continue;
      final total = _historyTotal(row['uid'] as String);
      final quantity = row['quantity'] as int;
      if (quantity == math.max(0, total)) continue;
      final delta = quantity - total;
      _recordHistory(
        row,
        delta > 0 ? 'added' : 'used',
        delta.abs(),
        source: LocalStore.sourceEdit,
      );
      changed = true;
    }
    return changed;
  }

  /// The next request body for `POST /api/sync`: cursor plus a batch of what
  /// this phone has not sent yet.
  Future<Map<String, dynamic>> nextSyncRequest() async {
    await _ensureLoaded();
    if (_reconcileCounts()) await _save();
    final sampleUids = _sampleUids();

    final supplies = [
      for (final s in _supplies)
        if (s['dirty'] == true && s['sample'] != true)
          {
            'uid': s['uid'],
            'updated_at': s['updated_at'],
            'deleted_at': null,
            'data': _supplyData(s),
          },
      ..._supplyDeletes,
    ].take(_batchSupplies).toList();

    final unsent =
        _history
            .where(
              (h) =>
                  h['synced'] != true && !sampleUids.contains(h['supply_uid']),
            )
            .toList()
          ..sort(
            (a, b) => (a['created_at'] as String).compareTo(
              b['created_at'] as String,
            ),
          );
    final history = [
      for (final h in unsent.take(_batchHistory))
        {
          'uid': h['uid'],
          'supply_uid': h['supply_uid'],
          'supply_name': h['supply_name'],
          'type': h['type'],
          'amount': h['amount'],
          'unit': h['unit'],
          'source': h['source'] ?? LocalStore.sourceAdjust,
          'created_at': h['created_at'],
        },
    ];

    final shopping = [
      for (final r in _shopping)
        if (r['dirty'] == true)
          {
            'uid': r['uid'],
            'updated_at': r['updated_at'],
            'deleted_at': null,
            'data': {
              'name': r['name'],
              'quantity': r['quantity'],
              'checked': r['checked'] == true,
              'supply_uid': null,
            },
          },
      ..._shoppingDeletes,
      for (final MapEntry(key: supplyUid, value: tick) in _tickChanges.entries)
        {
          'uid': _tickUid(supplyUid),
          'updated_at': tick['updated_at'],
          'deleted_at': null,
          'data': {
            'name': null,
            'quantity': null,
            'checked': tick['checked'],
            'supply_uid': supplyUid,
          },
        },
    ].take(_batchShopping).toList();

    return {
      'cursor': _syncCursor,
      'supplies': supplies,
      'history': history,
      'shopping': shopping,
    };
  }

  /// Takes in the server's answer to [request]. Returns true when there is
  /// more to do (more pages, or more queued than one request carries).
  Future<bool> applySyncResponse(
    Map<String, dynamic> request,
    Map<String, dynamic> response,
  ) async {
    await _ensureLoaded();
    _markSent(request);

    final affected = <String>{};
    final remoteSupplies = _maps(response['supplies']);
    for (final item in remoteSupplies) {
      if (item['deleted_at'] == null) _applyRemoteSupply(item, affected);
    }
    for (final alias in _maps(response['aliases'])) {
      _mergeLocal(
        alias['uid'] as String,
        alias['target_uid'] as String,
        affected,
      );
    }
    for (final item in remoteSupplies) {
      if (item['deleted_at'] != null) _removeLocalSupply(item['uid'] as String);
    }
    _applyRemoteHistory(_maps(response['history']), affected);
    affected.forEach(_recount);
    for (final item in _maps(response['shopping'])) {
      _applyRemoteShopping(item);
    }

    _syncCursor = response['cursor'] as int;
    _lastSyncedAt = _nowIso();
    await _save();
    final status = await getSyncStatus();
    return response['has_more'] == true || status.pending > 0;
  }

  List<Map<String, dynamic>> _maps(Object? list) => [
    for (final e in (list as List?) ?? const [])
      Map<String, dynamic>.from(e as Map),
  ];

  /// Clears the "to send" marks of what the server accepted, unless the row
  /// changed again while the request was on its way.
  void _markSent(Map<String, dynamic> request) {
    for (final s in _maps(request['supplies'])) {
      if (s['deleted_at'] != null) {
        _supplyDeletes.removeWhere(
          (d) => d['uid'] == s['uid'] && d['updated_at'] == s['updated_at'],
        );
      } else {
        final row = _supplyByUid(s['uid'] as String);
        if (row != null && row['updated_at'] == s['updated_at']) {
          row['dirty'] = false;
        }
      }
    }
    final sentHistory = {for (final h in _maps(request['history'])) h['uid']};
    for (final h in _history) {
      if (sentHistory.contains(h['uid'])) h['synced'] = true;
    }
    for (final r in _maps(request['shopping'])) {
      final data = r['data'] as Map<String, dynamic>;
      final supplyUid = data['supply_uid'] as String?;
      if (supplyUid != null) {
        if (_tickChanges[supplyUid]?['updated_at'] == r['updated_at']) {
          _tickChanges.remove(supplyUid);
        }
      } else if (r['deleted_at'] != null) {
        _shoppingDeletes.removeWhere(
          (d) => d['uid'] == r['uid'] && d['updated_at'] == r['updated_at'],
        );
      } else {
        for (final row in _shopping) {
          if (row['uid'] == r['uid'] && row['updated_at'] == r['updated_at']) {
            row['dirty'] = false;
          }
        }
      }
    }
  }

  static const _supplyFields = [
    'name',
    'category',
    'unit',
    'priority',
    'icon',
    'min_stock',
    'per_person_daily',
    'expiry_date',
    'notes',
  ];

  void _applyRemoteSupply(Map<String, dynamic> item, Set<String> affected) {
    final uid = item['uid'] as String;
    final updatedAt = item['updated_at'] as String;
    final data = item['data'] as Map<String, dynamic>;
    final row = _supplyByUid(uid);
    if (row != null) {
      // A newer local edit is still on its way to the server.
      if (row['dirty'] == true &&
          _isAfter(row['updated_at'] as String, updatedAt)) {
        return;
      }
      for (final f in _supplyFields) {
        row[f] = data[f];
      }
      row['updated_at'] = updatedAt;
      row['dirty'] = false;
      return;
    }
    final name = (data['name'] as String).toLowerCase();
    final sameName = _supplies
        .where((s) => (s['name'] as String).toLowerCase() == name)
        .firstOrNull;
    _supplies.add({
      'id': _nextSupplyId++,
      'uid': uid,
      for (final f in _supplyFields) f: data[f],
      'quantity': 0,
      'created_at': updatedAt,
      'updated_at': updatedAt,
      'dirty': false,
    });
    affected.add(uid);
    // The same item added on this phone before it was sent: one supply.
    if (sameName != null) {
      _mergeLocal(sameName['uid'] as String, uid, affected);
    }
  }

  /// Moves supply [fromUid] into [toUid] (same-name merge).
  void _mergeLocal(String fromUid, String toUid, Set<String> affected) {
    if (fromUid == toUid) return;
    final from = _supplyByUid(fromUid);
    final to = _supplyByUid(toUid);
    _supplyDeletes.removeWhere((d) => d['uid'] == fromUid);
    final tick = _tickChanges.remove(fromUid);
    if (tick != null && to != null) _tickChanges[toUid] = tick;
    if (from != null && to == null) {
      from['uid'] = toUid; // only this phone had it: it becomes that supply
    } else if (from != null && to != null) {
      _supplies.remove(from);
      _notifications.removeWhere((n) => n['supply_id'] == from['id']);
      if (_shoppingChecked.remove(from['id'])) {
        _shoppingChecked.add(to['id'] as int);
      }
    }
    final target = _supplyByUid(toUid);
    for (final h in _history) {
      if (h['supply_uid'] == fromUid) {
        h['supply_uid'] = toUid;
        h['supply_id'] = target?['id'];
      }
    }
    affected.add(toUid);
  }

  void _removeLocalSupply(String uid) {
    final row = _supplyByUid(uid);
    if (row == null) return;
    final id = row['id'];
    _supplies.remove(row);
    for (final h in _history) {
      if (h['supply_id'] == id) h['supply_id'] = null;
    }
    _notifications.removeWhere((n) => n['supply_id'] == id);
    _shoppingChecked.remove(id);
  }

  void _applyRemoteHistory(
    List<Map<String, dynamic>> events,
    Set<String> affected,
  ) {
    final byUid = {for (final h in _history) h['uid']: h};
    for (final e in events) {
      final supplyUid = e['supply_uid'] as String;
      final supply = _supplyByUid(supplyUid);
      final local = byUid[e['uid']];
      if (local != null) {
        // The server may have moved it to a merged supply.
        if (local['supply_uid'] != supplyUid) {
          affected.add(local['supply_uid'] as String);
          local['supply_uid'] = supplyUid;
          local['supply_id'] = supply?['id'];
          affected.add(supplyUid);
        }
        continue;
      }
      final type = e['type'] as String;
      final amount = e['amount'] as int;
      final unit = e['unit'] as String;
      final name = e['supply_name'] as String;
      final row = {
        'id': _nextHistoryId++,
        'uid': e['uid'],
        'supply_id': supply?['id'],
        'supply_uid': supplyUid,
        'supply_name': name,
        'type': type,
        'amount': amount,
        'unit': unit,
        'title': _historyTitle(type, amount, unit, name),
        'source': e['source'],
        'created_at': e['created_at'],
        'synced': true,
      };
      _history.add(row);
      byUid[row['uid']] = row;
      affected.add(supplyUid);
    }
  }

  /// Sets a supply's count from everyone's events. Below zero: shows 0 and
  /// asks the user to recount.
  void _recount(String uid) {
    final index = _supplies.indexWhere((s) => s['uid'] == uid);
    if (index < 0) return;
    final before = _supplies[index];
    final total = _historyTotal(uid);
    if (total < 0) {
      _notify(
        before['id'] as int,
        'sync_conflict',
        _t('sync.conflictTitle', {'name': before['name']}),
        _t('sync.conflictBody'),
        dedupeKey: 'conflict:$uid:$total',
      );
    }
    final quantity = math.max(0, total);
    if (quantity == before['quantity']) return;
    final after = {...before, 'quantity': quantity};
    _supplies[index] = after;
    _notifyStockChange(before, after);
  }

  void _applyRemoteShopping(Map<String, dynamic> item) {
    final data = item['data'] as Map<String, dynamic>;
    final updatedAt = item['updated_at'] as String;
    final deleted = item['deleted_at'] != null;
    final supplyUid = data['supply_uid'] as String?;

    if (supplyUid != null) {
      final local = _tickChanges[supplyUid];
      if (local != null && _isAfter(local['updated_at'] as String, updatedAt)) {
        return;
      }
      final supply = _supplyByUid(supplyUid);
      if (supply == null) return;
      final id = supply['id'] as int;
      !deleted && data['checked'] == true
          ? _shoppingChecked.add(id)
          : _shoppingChecked.remove(id);
      return;
    }

    final row = _shopping.where((r) => r['uid'] == item['uid']).firstOrNull;
    if (deleted) {
      if (row != null) _shopping.remove(row);
      return;
    }
    if (row != null) {
      if (row['dirty'] == true &&
          _isAfter(row['updated_at'] as String, updatedAt)) {
        return;
      }
      row
        ..['name'] = data['name']
        ..['quantity'] = data['quantity']
        ..['checked'] = data['checked'] == true
        ..['updated_at'] = updatedAt
        ..['dirty'] = false;
      return;
    }
    _shopping.add({
      'id': _nextShoppingId++,
      'uid': item['uid'],
      'name': data['name'],
      'quantity': data['quantity'],
      'checked': data['checked'] == true,
      'created_at': updatedAt,
      'updated_at': updatedAt,
      'dirty': false,
    });
  }
}
