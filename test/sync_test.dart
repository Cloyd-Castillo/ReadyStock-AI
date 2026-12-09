import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:ready_stock/data/store.dart';
import 'package:ready_stock/data/sync.dart';

import 'support/fake_sync_server.dart';

const _url = '192.168.1.10:3000';

/// Every call moves the shared clock forward, so edits on two phones always
/// have different times (newest edit wins).
var _clock = DateTime.utc(2026, 12, 5, 8);
DateTime _tick() => _clock = _clock.add(const Duration(seconds: 1));

class _Phone {
  _Phone(FakeSyncServer server, {MemoryStorage? storage})
    : storage = storage ?? MemoryStorage(),
      tokens = MemoryTokenStore() {
    store = LocalStore(this.storage, now: _tick);
    engine = SyncEngine(
      store,
      SyncApi(client: server.client),
      tokens,
      debounce: const Duration(milliseconds: 1),
    );
  }

  final MemoryStorage storage;
  final MemoryTokenStore tokens;
  late final LocalStore store;
  late final SyncEngine engine;

  Future<int> quantityOf(String name) async =>
      (await store.listSupplies()).singleWhere((s) => s.name == name).quantity;
}

/// Phone A owns a household; phone B has joined it. Both start empty.
Future<(_Phone, _Phone)> _household(FakeSyncServer server) async {
  final a = _Phone(server);
  await a.engine.register(
    _url,
    email: 'ana@example.com',
    name: 'Ana',
    password: 'password-a',
  );
  await a.engine.createHousehold('Santos');
  final b = _Phone(server);
  await b.engine.register(
    _url,
    email: 'ben@example.com',
    name: 'Ben',
    password: 'password-b',
  );
  await b.engine.joinHousehold('ABC234');
  return (a, b);
}

void main() {
  late FakeSyncServer server;

  setUp(() => server = FakeSyncServer());

  group('SyncApi.normalizeUrl', () {
    test('adds http and drops paths', () {
      expect(SyncApi.normalizeUrl(' 192.168.1.10:3000 '), _expectHttp);
      expect(SyncApi.normalizeUrl('https://rs.local/app/'), 'https://rs.local');
      expect(SyncApi.normalizeUrl(''), isNull);
      expect(SyncApi.normalizeUrl('ftp://rs.local'), isNull);
      expect(SyncApi.normalizeUrl('http://'), isNull);
    });
  });

  group('without an account', () {
    test('the app works and nothing is sent', () async {
      final phone = _Phone(server);
      phone.engine.startAutoSync();
      await phone.store.createSupply({'name': 'Rice', 'quantity': 3});
      expect(await phone.engine.syncIfReady(), isFalse);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(server.calls, isEmpty);
      expect(await phone.store.getSyncAccount(), isNull);
    });
  });

  group('signing in', () {
    test('register saves the account, never the token, in the data', () async {
      final phone = _Phone(server);
      await phone.engine.register(
        _url,
        email: 'ana@example.com',
        name: 'Ana',
        password: 'password-a',
      );
      final account = (await phone.store.getSyncAccount())!;
      expect(account.serverUrl, _expectHttp);
      expect(account.name, 'Ana');
      expect(account.household, isNull);
      expect(phone.tokens.token, isNotNull);
      expect(phone.storage.value, isNot(contains(phone.tokens.token!)));
    });

    test('server errors become clear kinds', () async {
      final phone = _Phone(server);
      await phone.engine.register(
        _url,
        email: 'ana@example.com',
        name: 'Ana',
        password: 'password-a',
      );
      await expectLater(
        phone.engine.register(
          _url,
          email: 'ana@example.com',
          name: 'Ana',
          password: 'password-a',
        ),
        _throwsKind(SyncError.emailTaken),
      );
      await expectLater(
        phone.engine.login(_url, email: 'ana@example.com', password: 'nope'),
        _throwsKind(SyncError.badLogin),
      );
      await expectLater(
        phone.engine.joinHousehold('ZZZ999'),
        _throwsKind(SyncError.badCode),
      );
      await expectLater(
        phone.engine.login('ftp://x', email: 'a@b.co', password: 'x'),
        _throwsKind(SyncError.badUrl),
      );
      server.offline = true;
      await expectLater(
        phone.engine.login(_url, email: 'ana@example.com', password: 'x'),
        _throwsKind(SyncError.offline),
      );
    });

    test('signing in to an account in a household syncs right away', () async {
      final (a, _) = await _household(server);
      await a.store.createSupply({'name': 'Rice', 'quantity': 4});
      await a.engine.syncNow();

      final c = _Phone(server);
      await c.engine.login(
        _url,
        email: 'ben@example.com',
        password: 'password-b',
      );
      expect(await c.quantityOf('Rice'), 4);
    });
  });

  group('household', () {
    test('creating one shares what the phone already has', () async {
      final a = _Phone(server);
      await a.store.createSupply({'name': 'Rice', 'quantity': 10});
      await a.engine.register(
        _url,
        email: 'ana@example.com',
        name: 'Ana',
        password: 'password-a',
      );
      await a.engine.createHousehold('Santos');

      expect(server.supplies.values.single['data']['name'], 'Rice');
      expect(server.history.values.single['amount'], 10);
      final status = await a.store.getSyncStatus();
      expect(status.pending, 0);
      expect(status.lastSyncedAt, isNotNull);
      final household = (await a.store.getSyncAccount())!.household!;
      expect(household.inviteCode, 'ABC234');
      expect(household.role, 'owner');
    });

    test('joining merges supplies with the same name', () async {
      final a = _Phone(server);
      await a.store.createSupply({'name': 'Rice', 'quantity': 10});
      await a.engine.register(
        _url,
        email: 'ana@example.com',
        name: 'Ana',
        password: 'password-a',
      );
      await a.engine.createHousehold('Santos');

      final b = _Phone(server);
      await b.store.createSupply({'name': 'rice', 'quantity': 2});
      await b.store.createSupply({'name': 'Candles', 'quantity': 6});
      await b.engine.register(
        _url,
        email: 'ben@example.com',
        name: 'Ben',
        password: 'password-b',
      );
      await b.engine.joinHousehold('abc234'.toUpperCase());

      final onB = await b.store.listSupplies();
      expect(onB.map((s) => s.name), unorderedEquals(['Rice', 'Candles']));
      expect(await b.quantityOf('Rice'), 12);

      await a.engine.syncNow();
      expect(await a.quantityOf('Rice'), 12);
      expect(await a.quantityOf('Candles'), 6);
      expect(server.supplies, hasLength(2));
    });

    test('leaving keeps the data and stops syncing', () async {
      final (a, _) = await _household(server);
      await a.store.createSupply({'name': 'Rice', 'quantity': 4});
      await a.engine.leaveHousehold();
      server.calls.clear();

      await a.store.addStock((await a.store.listSupplies()).single.id, 1);
      expect(await a.engine.syncIfReady(), isFalse);
      expect(server.calls, isEmpty);
      expect(await a.quantityOf('Rice'), 5);
      expect((await a.store.getSyncAccount())!.household, isNull);
    });

    test('removed on another phone: refreshing stops the sync', () async {
      final (a, _) = await _household(server);
      final other = _Phone(server);
      await other.engine.login(
        _url,
        email: 'ana@example.com',
        password: 'password-a',
      );
      await other.engine.leaveHousehold();

      await a.engine.refreshAccount();
      expect((await a.store.getSyncAccount())!.household, isNull);
      expect(await a.engine.syncIfReady(), isFalse);
    });
  });

  group('syncing two phones', () {
    test('usage on one phone shows on the other', () async {
      final (a, b) = await _household(server);
      final rice = await a.store.createSupply({'name': 'Rice', 'quantity': 10});
      await a.engine.syncNow();
      await b.engine.syncNow();
      expect(await b.quantityOf('Rice'), 10);

      final onB = (await b.store.listSupplies()).single;
      await b.store.deductStock(onB.id, 3);
      await a.store.deductStock(rice.id, 2);
      await b.engine.syncNow();
      await a.engine.syncNow();
      await b.engine.syncNow();

      expect(await a.quantityOf('Rice'), 5);
      expect(await b.quantityOf('Rice'), 5);
      expect((await b.store.listHistory()).length, 3);
    });

    test('the newest edit of the details wins', () async {
      final (a, b) = await _household(server);
      final rice = await a.store.createSupply({'name': 'Rice', 'quantity': 1});
      await a.engine.syncNow();
      await b.engine.syncNow();
      final onB = (await b.store.listSupplies()).single;

      await a.store.updateSupply(rice.id, {'notes': 'from Ana'});
      await b.store.updateSupply(onB.id, {'notes': 'from Ben'});
      await a.engine.syncNow();
      await b.engine.syncNow();
      await a.engine.syncNow();

      expect((await a.store.getSupply(rice.id)).notes, 'from Ben');
      expect((await b.store.getSupply(onB.id)).notes, 'from Ben');
    });

    test('a delete reaches the other phone; history stays', () async {
      final (a, b) = await _household(server);
      final rice = await a.store.createSupply({'name': 'Rice', 'quantity': 1});
      await a.engine.syncNow();
      await b.engine.syncNow();

      await a.store.deleteSupply(rice.id);
      await a.engine.syncNow();
      await b.engine.syncNow();

      expect(await b.store.listSupplies(), isEmpty);
      expect(await b.store.listHistory(), hasLength(1));
      expect((await a.store.getSyncStatus()).pending, 0);
    });

    test('using more than there was shows 0 and asks for a recount', () async {
      final (a, b) = await _household(server);
      final water = await a.store.createSupply({
        'name': 'Water',
        'quantity': 2,
        'unit': 'Bottles',
      });
      await a.engine.syncNow();
      await b.engine.syncNow();
      final onB = (await b.store.listSupplies()).single;

      // Both use the last two bottles while offline.
      await a.store.deductStock(water.id, 2);
      await b.store.deductStock(onB.id, 2);
      await a.engine.syncNow();
      await b.engine.syncNow();
      await a.engine.syncNow();

      for (final phone in [a, b]) {
        expect(await phone.quantityOf('Water'), 0);
        final notes = await phone.store.listNotifications();
        expect(notes.where((n) => n.type == 'sync_conflict'), hasLength(1));
      }

      // The recount on one phone fixes the count everywhere.
      await a.store.updateSupply(water.id, {'quantity': 5});
      await a.engine.syncNow();
      await b.engine.syncNow();
      expect(await a.quantityOf('Water'), 5);
      expect(await b.quantityOf('Water'), 5);
    });

    test('the shopping list is shared, ticks included', () async {
      final (a, b) = await _household(server);
      for (final phone in [a, b]) {
        await phone.store.updateSettings({
          'household_size': 2,
          'target_days': 3,
        });
      }
      final water = await a.store.createSupply({
        'name': 'Water',
        'quantity': 2,
        'unit': 'Bottles',
        'priority': 'Essential',
        'per_person_daily': 1,
      });
      final rope = await a.store.addShoppingItem({'name': 'Rope'});
      await a.store.addShoppingItem({'name': 'Tape'});
      await a.store.setShoppingChecked('supply-${water.id}', true);
      await a.engine.syncNow();
      await b.engine.syncNow();

      var onB = await b.store.getShoppingList();
      expect(onB.map((i) => i.name), ['Water', 'Rope', 'Tape']);
      expect(onB.first.checked, isTrue);

      final ropeOnB = onB.firstWhere((i) => i.name == 'Rope');
      await b.store.setShoppingChecked(ropeOnB.key, true);
      await b.store.setShoppingChecked(onB.first.key, false);
      await b.engine.syncNow();
      await a.engine.syncNow();

      final onA = await a.store.getShoppingList();
      expect(onA.firstWhere((i) => i.key == rope.key).checked, isTrue);
      expect(onA.first.checked, isFalse);

      await a.store.clearCheckedShopping();
      await a.engine.syncNow();
      await b.engine.syncNow();
      onB = await b.store.getShoppingList();
      expect(onB.map((i) => i.name), ['Water', 'Tape']);
    });

    test('changes made offline wait and are sent later', () async {
      final (a, b) = await _household(server);
      server.offline = true;
      await a.store.createSupply({'name': 'Rice', 'quantity': 3});
      expect(await a.engine.syncIfReady(), isFalse);
      expect(a.engine.lastError, SyncError.offline);
      expect((await a.store.getSyncStatus()).pending, 2);

      server.offline = false;
      expect(await a.engine.syncIfReady(), isTrue);
      expect(a.engine.lastError, isNull);
      await b.engine.syncNow();
      expect(await b.quantityOf('Rice'), 3);
    });

    test('a change syncs by itself a moment later', () async {
      final (a, b) = await _household(server);
      a.engine.startAutoSync();
      addTearDown(a.engine.dispose);
      await a.store.createSupply({'name': 'Rice', 'quantity': 3});
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect((await a.store.getSyncStatus()).pending, 0);
      await b.engine.syncNow();
      expect(await b.quantityOf('Rice'), 3);
    });

    test('a large first sync goes in several rounds', () async {
      final a = _Phone(server);
      for (var i = 0; i < 120; i++) {
        await a.store.createSupply({'name': 'Item $i', 'quantity': 1});
      }
      await a.engine.register(
        _url,
        email: 'ana@example.com',
        name: 'Ana',
        password: 'password-a',
      );
      await a.engine.createHousehold('Santos');
      expect(server.supplies, hasLength(120));
      expect(server.history, hasLength(120));
      expect(server.calls.where((c) => c == 'POST /api/sync'), hasLength(2));
      expect((await a.store.getSyncStatus()).pending, 0);
    });
  });

  group('session', () {
    test('an expired session signs out here too; data is kept', () async {
      final (a, _) = await _household(server);
      await a.store.createSupply({'name': 'Rice', 'quantity': 3});
      server.failWith = 401;

      await expectLater(a.engine.syncNow(), _throwsKind(SyncError.signedOut));
      expect(await a.store.getSyncAccount(), isNull);
      expect(a.tokens.token, isNull);
      expect(await a.quantityOf('Rice'), 3);
    });

    test('sign out works offline and keeps the data', () async {
      final (a, _) = await _household(server);
      await a.store.createSupply({'name': 'Rice', 'quantity': 3});
      server.offline = true;
      await a.engine.logout();
      expect(await a.store.getSyncAccount(), isNull);
      expect(a.tokens.token, isNull);
      expect(await a.quantityOf('Rice'), 3);
      expect((await a.store.getSyncStatus()).lastSyncedAt, isNull);
    });

    test('a reply that is not a ReadyStock server is an error', () async {
      final (a, _) = await _household(server);
      server.failWith = 500;
      await expectLater(a.engine.syncNow(), _throwsKind(SyncError.server));
      expect(a.engine.lastError, SyncError.server);
      expect(await a.store.getSyncAccount(), isNotNull);
    });
  });

  group('store', () {
    test('data saved before sync existed gets ids', () async {
      final storage = MemoryStorage();
      final old = LocalStore(storage, now: _tick);
      await old.createSupply({'name': 'Rice', 'quantity': 3});
      await old.addShoppingItem({'name': 'Rope'});
      // Remove what this version added, as an older app would have saved it.
      final data = jsonDecode(storage.value!) as Map<String, dynamic>;
      for (final key in ['supplies', 'history', 'shopping']) {
        for (final row in (data[key] as List).cast<Map>()) {
          row
            ..remove('uid')
            ..remove('supply_uid')
            ..remove('dirty')
            ..remove('synced')
            ..remove('updated_at');
        }
      }
      for (final row in (data['supplies'] as List).cast<Map>()) {
        row['updated_at'] = row['created_at'];
      }
      storage.value = jsonEncode(data);

      final store = LocalStore(storage, now: _tick);
      await store.beginHouseholdSync();
      final request = await store.nextSyncRequest();
      final supply = (request['supplies'] as List).single as Map;
      final event = (request['history'] as List).single as Map;
      final row = (request['shopping'] as List).single as Map;
      final hex = RegExp(r'^[0-9a-f]{32}$');
      expect(supply['uid'], matches(hex));
      expect(event['uid'], matches(hex));
      expect(event['supply_uid'], supply['uid']);
      expect(row['uid'], matches(hex));
      expect(row['updated_at'], isNotNull);
    });

    test('tutorial sample items are never sent', () async {
      final store = LocalStore(MemoryStorage(), now: _tick);
      await store.createSupply({'name': 'Rice', 'quantity': 2, 'sample': true});
      await store.createSupply({'name': 'Water', 'quantity': 1});
      await store.beginHouseholdSync();
      final request = await store.nextSyncRequest();
      expect((request['supplies'] as List).map((s) => s['data']['name']), [
        'Water',
      ]);
      expect(request['history'] as List, hasLength(1));
      expect((await store.getSyncStatus()).pending, 2);
    });

    test('a tick has the same id on every phone', () async {
      final (a, b) = await _household(server);
      for (final phone in [a, b]) {
        await phone.store.updateSettings({
          'household_size': 2,
          'target_days': 3,
        });
      }
      final water = await a.store.createSupply({
        'name': 'Water',
        'quantity': 2,
        'priority': 'Essential',
        'per_person_daily': 1,
      });
      await a.engine.syncNow();
      await b.engine.syncNow();
      await a.store.setShoppingChecked('supply-${water.id}', true);
      final onB = (await b.store.listSupplies()).single;
      await b.store.setShoppingChecked('supply-${onB.id}', true);
      final fromA = (await a.store.nextSyncRequest())['shopping'] as List;
      final fromB = (await b.store.nextSyncRequest())['shopping'] as List;
      expect(fromA.single['uid'], fromB.single['uid']);
      expect(fromA.single['data']['supply_uid'], isNotNull);
    });

    test('has_more asks for the next page from the new cursor', () async {
      final store = LocalStore(MemoryStorage(), now: _tick);
      await store.saveSyncAccount({
        'server_url': 'http://x',
        'email': 'a@b.co',
        'name': 'A',
        'household': {'name': 'H', 'invite_code': 'ABC234', 'role': 'owner'},
      });
      final request = await store.nextSyncRequest();
      expect(request['cursor'], 0);
      final more = await store.applySyncResponse(request, {
        'cursor': 7,
        'has_more': true,
        'supplies': [
          {
            'uid': 'a' * 32,
            'updated_at': '2026-12-05T08:00:00.000Z',
            'deleted_at': null,
            'data': {
              'name': 'Rice',
              'category': 'Food',
              'unit': 'Kilos',
              'priority': 'Essential',
              'icon': 'rice',
              'min_stock': 1,
              'per_person_daily': null,
              'expiry_date': null,
              'notes': '',
            },
          },
        ],
        'history': [
          {
            'uid': 'b' * 32,
            'supply_uid': 'a' * 32,
            'supply_name': 'Rice',
            'type': 'added',
            'amount': 4,
            'unit': 'Kilos',
            'source': 'create',
            'created_at': '2026-12-05T08:00:00.000Z',
          },
        ],
        'shopping': [],
        'aliases': [],
      });
      expect(more, isTrue);
      expect((await store.nextSyncRequest())['cursor'], 7);
      expect((await store.listSupplies()).single.quantity, 4);
      // Taken in from the server, so nothing to send back.
      expect((await store.getSyncStatus()).pending, 0);
    });

    test('clear data forgets what was waiting to be sent', () async {
      final (a, _) = await _household(server);
      final rice = await a.store.createSupply({'name': 'Rice', 'quantity': 3});
      await a.store.deleteSupply(rice.id);
      await a.store.clearAllData();
      expect((await a.store.getSyncStatus()).pending, 0);
    });
  });
}

const _expectHttp = 'http://192.168.1.10:3000';

Matcher _throwsKind(SyncError kind) =>
    throwsA(isA<SyncException>().having((e) => e.kind, 'kind', kind));
