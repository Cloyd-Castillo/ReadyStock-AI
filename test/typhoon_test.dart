import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ready_stock/api/api_service.dart';
import 'package:ready_stock/data/typhoon.dart';
import 'package:ready_stock/utils/strings.dart';

/// A real GDACS response (2026-12-05), trimmed to 6 events: 2 current
/// storms far from the Philippines and 4 past ones, 3 of which affected it.
String _fixture() =>
    File('test/fixtures/gdacs_tc_events.json').readAsStringSync();

CycloneEvent _storm({
  int id = 1,
  String name = 'ADA-26',
  String level = 'Green',
  bool current = true,
  double lat = 16.0,
  double lon = 122.0,
  bool ph = false,
}) => CycloneEvent(
  eventId: id,
  gdacsName: name,
  alertLevel: level,
  isCurrent: current,
  lat: lat,
  lon: lon,
  affectsPhilippines: ph,
);

/// Storm data for the store: counts calls, can fail like being offline.
class _FakeSource {
  List<CycloneEvent> events;
  bool offline = false;
  int calls = 0;

  _FakeSource([this.events = const []]);

  Future<List<CycloneEvent>> call() async {
    calls++;
    if (offline) throw const TyphoonUnavailable('no connection');
    return events;
  }
}

void main() {
  tearDown(() => setAppLanguage(english));

  group('haversine', () {
    test('is zero for the same point', () {
      expect(haversineKm(14.6, 121.0, 14.6, 121.0), 0);
    });

    test('one degree of latitude is about 111 km', () {
      expect(haversineKm(0, 0, 1, 0), closeTo(111.19, 0.01));
    });

    test('Manila to Cebu City is about 570 km', () {
      expect(
        haversineKm(14.5995, 120.9842, 10.3157, 123.8854),
        closeTo(571, 10),
      );
    });

    test('is symmetric', () {
      expect(
        haversineKm(7.2, 125.9, 17.3, 121.75),
        closeTo(haversineKm(17.3, 121.75, 7.2, 125.9), 1e-9),
      );
    });
  });

  group('regions', () {
    test('18 regions with unique codes inside the Philippines', () {
      expect(phRegions, hasLength(18));
      expect(phRegions.map((r) => r.code).toSet(), hasLength(18));
      for (final r in phRegions) {
        expect(r.lat, inInclusiveRange(4.5, 21.5), reason: r.code);
        expect(r.lon, inInclusiveRange(116.0, 127.0), reason: r.code);
      }
    });

    test('regionByCode finds codes and rejects anything else', () {
      expect(regionByCode('R7')?.name, contains('Central Visayas'));
      expect(regionByCode('XYZ'), isNull);
      expect(regionByCode(null), isNull);
      expect(regionByCode(7), isNull);
    });
  });

  group('parseCyclones', () {
    test('reads the recorded GDACS fixture', () {
      final events = parseCyclones(_fixture());
      expect(events, hasLength(6));
      expect(events.where((e) => e.isCurrent), hasLength(2));

      final champi = events.singleWhere((e) => e.gdacsName == 'CHAMPI-26');
      expect(champi.eventId, isPositive);
      expect(champi.alertLevel, 'Red');
      expect(champi.isCurrent, isFalse);
      expect(champi.affectsPhilippines, isTrue);
      expect(champi.lat, closeTo(31.2, 0.01));
      expect(champi.lon, closeTo(127.4, 0.01));
      expect(champi.displayName, 'Champi');

      final bertrand = events.singleWhere((e) => e.gdacsName == 'BERTRAND-27');
      expect(bertrand.isCurrent, isTrue);
      expect(bertrand.affectsPhilippines, isFalse);

      // PEILOU-26 lists the Philippines in both iso3 and affectedcountries.
      expect(
        events
            .singleWhere((e) => e.gdacsName == 'PEILOU-26')
            .affectsPhilippines,
        isTrue,
      );
    });

    test('an empty body means no events', () {
      expect(parseCyclones(''), isEmpty);
      expect(parseCyclones('  \n'), isEmpty);
    });

    test('rejects a body that is not an event list', () {
      expect(() => parseCyclones('<html>'), throwsFormatException);
      expect(() => parseCyclones('[]'), throwsFormatException);
      expect(() => parseCyclones('{"type": "x"}'), throwsFormatException);
    });

    test('skips features that are not usable TC events', () {
      final data = jsonDecode(_fixture()) as Map<String, dynamic>;
      final good = (data['features'] as List).first;
      final earthquake = jsonDecode(jsonEncode(good)) as Map;
      (earthquake['properties'] as Map)['eventtype'] = 'EQ';
      final noPoint = jsonDecode(jsonEncode(good)) as Map;
      (noPoint['geometry'] as Map)['coordinates'] = [];
      final body = jsonEncode({
        'features': [good, earthquake, noPoint, 'junk', null],
      });
      expect(parseCyclones(body), hasLength(1));
    });

    test('display name drops the year and keeps plain names', () {
      expect(_storm(name: 'KAMMURI-19').displayName, 'Kammuri');
      expect(_storm(name: 'TWENTYTWO-26').displayName, 'Twentytwo');
      expect(_storm(name: 'NONAME').displayName, 'Noname');
    });
  });

  group('nearbyCyclones', () {
    final ncr = regionByCode('NCR');

    test('a current storm within 500 km of the region is near', () {
      final found = nearbyCyclones([_storm()], region: ncr);
      expect(found, hasLength(1));
      expect(found.single.distanceKm, lessThan(500));
    });

    test(
      'a far Green storm is ignored, even if it affects the Philippines',
      () {
        final far = _storm(lat: 21, lon: 130, ph: true);
        expect(nearbyCyclones([far], region: ncr), isEmpty);
      },
    );

    test('an Orange or Red storm for the Philippines counts anywhere', () {
      final orange = _storm(level: 'Orange', lat: 21, lon: 130, ph: true);
      final red = _storm(id: 2, level: 'Red', lat: 21, lon: 130, ph: true);
      expect(nearbyCyclones([orange, red], region: ncr), hasLength(2));
      // Also with no region set; then there is no distance.
      final found = nearbyCyclones([orange]);
      expect(found.single.distanceKm, isNull);
    });

    test('an Orange storm not affecting the Philippines is ignored', () {
      final far = _storm(level: 'Orange', lat: 21, lon: 130);
      expect(nearbyCyclones([far], region: ncr), isEmpty);
    });

    test('past storms and storms with no region are ignored', () {
      expect(nearbyCyclones([_storm(current: false)], region: ncr), isEmpty);
      expect(nearbyCyclones([_storm()]), isEmpty);
    });

    test('the radius is tunable and inclusive', () {
      final d = haversineKm(ncr!.lat, ncr.lon, 16.0, 122.0);
      expect(
        nearbyCyclones([_storm()], region: ncr, radiusKm: d),
        hasLength(1),
      );
      expect(nearbyCyclones([_storm()], region: ncr, radiusKm: d - 1), isEmpty);
    });

    test('one entry per event', () {
      expect(nearbyCyclones([_storm(), _storm()], region: ncr), hasLength(1));
    });

    test('the current storms in the fixture are not near any region', () {
      final events = parseCyclones(_fixture());
      for (final r in phRegions) {
        expect(nearbyCyclones(events, region: r), isEmpty, reason: r.code);
      }
    });
  });

  group('GdacsClient', () {
    final clock = DateTime.utc(2026, 12, 5, 12);

    test('asks GDACS for recent TC events and parses them', () async {
      Uri? asked;
      final client = GdacsClient(
        now: () => clock,
        client: MockClient((request) async {
          asked = request.url;
          return http.Response(
            _fixture(),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }),
      );
      final events = await client.fetchCyclones();
      expect(events, hasLength(6));
      expect(asked!.host, 'www.gdacs.org');
      expect(asked!.path, '/gdacsapi/api/events/geteventlist/SEARCH');
      expect(asked!.queryParameters, {
        'eventlist': 'TC',
        'alertlevel': 'Green;Orange;Red',
        'fromDate': '2026-11-05',
        'pageSize': '100',
      });
    });

    test('no content means no events', () async {
      final client = GdacsClient(
        client: MockClient((_) async => http.Response('', 204)),
      );
      expect(await client.fetchCyclones(), isEmpty);
    });

    Future<void> expectUnavailable(GdacsClient client) =>
        expectLater(client.fetchCyclones(), throwsA(isA<TyphoonUnavailable>()));

    test('offline, server errors and bad data are "unavailable"', () async {
      await expectUnavailable(
        GdacsClient(
          client: MockClient((_) async => throw http.ClientException('down')),
        ),
      );
      // A TLS error, which the IO client does not wrap in ClientException.
      await expectUnavailable(
        GdacsClient(
          client: MockClient(
            (_) async => throw const HandshakeException('captive portal'),
          ),
        ),
      );
      await expectUnavailable(
        GdacsClient(client: MockClient((_) async => http.Response('x', 500))),
      );
      await expectUnavailable(
        GdacsClient(
          client: MockClient((_) async => http.Response('<html>', 200)),
        ),
      );
    });

    test('a slow server times out as "unavailable"', () async {
      final never = Completer<http.Response>();
      await expectUnavailable(
        GdacsClient(
          timeout: const Duration(milliseconds: 10),
          client: MockClient((_) => never.future),
        ),
      );
    });
  });

  group('store typhoon check', () {
    var clock = DateTime(2026, 12, 5, 12);
    late MemoryStorage storage;
    late _FakeSource source;
    late LocalStore store;

    setUp(() {
      clock = DateTime(2026, 12, 5, 12);
      storage = MemoryStorage();
      source = _FakeSource([_storm(name: 'ADA-26')]);
      store = LocalStore(storage, now: () => clock, cyclones: source.call);
    });

    Future<List<String>> alertTitles() async => [
      for (final n in await store.listNotifications())
        if (n.type == 'disaster_alert') n.title,
    ];

    test('region is a setting: off by default, validated, backed up', () async {
      expect((await store.getSettings()).region, isNull);
      expect((await store.updateSettings({'region': 'R7'})).region, 'R7');
      await expectLater(
        store.updateSettings({'region': 'Cebu'}),
        throwsA(isA<ApiException>()),
      );
      expect((await store.getSettings()).region, 'R7');
      expect((await store.getBackup())['settings']['region'], 'R7');
      expect((await store.updateSettings({'region': null})).region, isNull);
    });

    test('a bad saved region reads as not set', () async {
      final s = LocalStore(
        MemoryStorage()..value = '{"settings": {"region": "Atlantis"}}',
      );
      expect((await s.getSettings()).region, isNull);
    });

    test('without a data source nothing happens', () async {
      final plain = LocalStore(MemoryStorage());
      expect(await plain.checkTyphoons(), 0);
      expect((await plain.getTyphoonStatus()).checkedAt, isNull);
    });

    test('a near storm creates one disaster alert', () async {
      await store.updateSettings({'region': 'NCR'});
      expect(await store.checkTyphoons(), 1);

      final alert = (await store.listNotifications()).single;
      expect(alert.type, 'disaster_alert');
      expect(alert.title, 'Tropical cyclone Ada is near your region');
      expect(alert.message, contains('Alert level: Green'));
      expect(alert.message, contains('PAGASA'));
      // No item has a daily need yet, so there is no score.
      expect(alert.message, isNot(contains('Readiness')));
    });

    test('the alert shows the readiness score when there is one', () async {
      await store.updateSettings({'region': 'NCR', 'household_size': 1});
      await store.createSupply({
        'name': 'Water',
        'quantity': 3,
        'priority': 'Essential',
        'per_person_daily': 1,
      });
      await store.checkTyphoons();
      final alert = (await store.listNotifications()).firstWhere(
        (n) => n.type == 'disaster_alert',
      );
      expect(alert.message, contains('Readiness: 100%'));
    });

    test(
      'without a region only strong storms for the Philippines alert',
      () async {
        source.events = [
          _storm(id: 1, name: 'ADA-26'),
          _storm(
            id: 2,
            name: 'BOB-26',
            level: 'Red',
            ph: true,
            lat: 21,
            lon: 130,
          ),
        ];
        expect(await store.checkTyphoons(), 1);
        expect(await alertTitles(), [
          'Tropical cyclone Bob may affect the Philippines',
        ]);
      },
    );

    test('checks at most once an hour', () async {
      await store.updateSettings({'region': 'NCR'});
      await store.checkTyphoons();
      clock = clock.add(const Duration(minutes: 59));
      expect(await store.checkTyphoons(), 0);
      expect(source.calls, 1);

      clock = clock.add(const Duration(minutes: 2));
      await store.checkTyphoons();
      expect(source.calls, 2);
    });

    test('alerts once per storm per day', () async {
      await store.updateSettings({'region': 'NCR'});
      await store.checkTyphoons();
      clock = clock.add(const Duration(hours: 2)); // same day
      expect(await store.checkTyphoons(), 0);
      expect(source.calls, 2);
      expect(await alertTitles(), hasLength(1));

      clock = clock.add(const Duration(days: 1));
      expect(await store.checkTyphoons(), 1);
      expect(await alertTitles(), hasLength(2));
    });

    test('offline: skipped silently and retried next time', () async {
      await store.updateSettings({'region': 'NCR'});
      source.offline = true;
      expect(await store.checkTyphoons(), 0);
      expect((await store.getTyphoonStatus()).checkedAt, isNull);
      expect(await store.listNotifications(), isEmpty);

      source.offline = false;
      expect(await store.checkTyphoons(), 1); // no hour wait after a failure
      expect(source.calls, 2);
    });

    test('a clock set backwards does not stop the checks', () async {
      await store.checkTyphoons();
      clock = clock.subtract(const Duration(days: 1));
      await store.checkTyphoons();
      expect(source.calls, 2);
    });

    test('two checks at once read GDACS once', () async {
      final results = await Future.wait([
        store.checkTyphoons(),
        store.checkTyphoons(),
      ]);
      expect(source.calls, 1);
      expect(results, [0, 0]); // no region and only a Green storm
    });

    test('with notifications off the check runs but adds nothing', () async {
      await store.updateSettings({
        'region': 'NCR',
        'notifications_enabled': false,
      });
      expect(await store.checkTyphoons(), 0);
      expect(source.calls, 1);
      expect((await store.getTyphoonStatus()).checkedAt, isNotNull);
    });

    test('last checked time is saved and cleared with the data', () async {
      await store.updateSettings({'region': 'R5'});
      await store.checkTyphoons();

      final reopened = LocalStore(storage, now: () => clock);
      final status = await reopened.getTyphoonStatus();
      expect(status.checkedAt, clock);
      expect(status.region, 'R5');

      await store.clearAllData();
      expect((await store.getTyphoonStatus()).checkedAt, isNull);
    });

    test('the alert is written in the saved language', () async {
      await store.updateSettings({'region': 'NCR', 'language': 'Filipino'});
      await store.checkTyphoons();
      final alert = (await store.listNotifications()).single;
      expect(alert.title, 'Malapit sa inyong rehiyon ang bagyong Ada');
      expect(alert.message, contains('Antas ng alerto: Berde'));
    });
  });
}
