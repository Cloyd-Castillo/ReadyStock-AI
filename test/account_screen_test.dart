import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ready_stock/api/api_service.dart';
import 'package:ready_stock/data/sync.dart' show MemoryTokenStore;
import 'package:ready_stock/screens/account_screen.dart';
import 'package:ready_stock/screens/settings_screen.dart';

import 'support/fake_sync_server.dart';

late FakeSyncServer _server;

SyncEngine _engine() {
  final store = LocalStore(MemoryStorage());
  ApiService.instance = store;
  return SyncEngine(
    store,
    SyncApi(client: _server.client),
    MemoryTokenStore(),
    debounce: const Duration(milliseconds: 1),
  );
}

void _tall(WidgetTester tester) {
  tester.view.physicalSize = const Size(1200, 4800);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

Future<void> _pump(WidgetTester tester, Widget screen) async {
  _tall(tester);
  await tester.pumpWidget(MaterialApp(home: screen));
  await tester.pumpAndSettle();
}

Finder _key(String key) => find.byKey(ValueKey(key));

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(_key(key));
  await tester.pumpAndSettle();
  await tester.tap(_key(key));
  await tester.pumpAndSettle();
}

Future<void> _type(WidgetTester tester, String key, String text) async {
  await tester.enterText(_key(key), text);
  await tester.pump();
}

Future<void> _register(WidgetTester tester) async {
  await tester.tap(find.text('New account'));
  await tester.pumpAndSettle();
  await _type(tester, 'family-server', '192.168.1.10:3000');
  await _type(tester, 'family-email', 'ana@example.com');
  await _type(tester, 'family-name', 'Ana');
  await _type(tester, 'family-password', 'password-a');
  await _tap(tester, 'family-submit');
}

void main() {
  setUp(() => _server = FakeSyncServer());

  testWidgets('register, create a household, sync, leave, sign out', (
    tester,
  ) async {
    final engine = _engine();
    await ApiService.instance.createSupply({'name': 'Rice', 'quantity': 3});
    await _pump(tester, AccountScreen(engine: engine));

    expect(_key('family-submit'), findsOneWidget);
    await _register(tester);
    expect(_key('family-create'), findsOneWidget);
    expect(find.textContaining('ana@example.com'), findsOneWidget);

    await _type(tester, 'family-household', 'Santos');
    await _tap(tester, 'family-create');
    expect(find.textContaining('ABC234'), findsOneWidget);
    expect(find.textContaining('Ana'), findsWidgets);
    expect(find.text('Not synced yet'), findsNothing);
    expect(_server.supplies, hasLength(1));
    // Plain HTTP on the LAN is marked as a demo setup.
    expect(_key('family-plain-http'), findsOneWidget);

    await _tap(tester, 'family-sync');
    expect(find.text('Up to date.'), findsOneWidget);

    await _tap(tester, 'family-leave');
    await _tap(tester, 'family-leave-confirm');
    expect(_key('family-create'), findsOneWidget);
    expect(await ApiService.instance.listSupplies(), hasLength(1));

    await _tap(tester, 'family-signout');
    expect(_key('family-submit'), findsOneWidget);
    expect(await ApiService.instance.getSyncAccount(), isNull);
  });

  testWidgets('the form is checked before anything is sent', (tester) async {
    await _pump(tester, AccountScreen(engine: _engine()));
    await tester.tap(find.text('New account'));
    await tester.pumpAndSettle();
    await _type(tester, 'family-server', 'ftp://nope');
    await _type(tester, 'family-email', 'not-an-email');
    await _type(tester, 'family-password', 'short');
    await _tap(tester, 'family-submit');

    expect(_server.calls, isEmpty);
    final name = tester.widget<TextField>(_key('family-name'));
    expect(name.decoration!.errorText, isNotNull);
    final password = tester.widget<TextField>(_key('family-password'));
    expect(password.decoration!.errorText, isNotNull);
    final server = tester.widget<TextField>(_key('family-server'));
    expect(server.decoration!.errorText, isNotNull);
  });

  testWidgets('a server problem is shown in plain words', (tester) async {
    await _pump(tester, AccountScreen(engine: _engine()));
    _server.offline = true;
    await _type(tester, 'family-server', '192.168.1.10:3000');
    await _type(tester, 'family-email', 'ana@example.com');
    await _type(tester, 'family-password', 'password-a');
    await _tap(tester, 'family-submit');

    expect(_key('family-error'), findsOneWidget);
    expect(_key('family-submit'), findsOneWidget);
  });

  testWidgets('a wrong invite code is reported', (tester) async {
    final engine = _engine();
    await _pump(tester, AccountScreen(engine: engine));
    await _register(tester);
    await _type(tester, 'family-code', 'ZZZ999');
    await _tap(tester, 'family-join');
    expect(_key('family-error'), findsOneWidget);

    await _type(tester, 'family-code', '12');
    await _tap(tester, 'family-join');
    final code = tester.widget<TextField>(_key('family-code'));
    expect(code.decoration!.errorText, isNotNull);
  });

  testWidgets('Settings shows the Family Sync card and opens it', (
    tester,
  ) async {
    _engine();
    await _pump(tester, const SettingsScreen());
    expect(_key('setting-family'), findsOneWidget);
    await _tap(tester, 'setting-family');
    expect(find.byType(AccountScreen), findsOneWidget);
    expect(_key('family-submit'), findsOneWidget);
  });
}
