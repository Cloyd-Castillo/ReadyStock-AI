// F7 typhoon awareness: reads tropical cyclone (TC) events from the GDACS
// public API (EU/UN Global Disaster Alert and Coordination System; JSON, no
// API key) and decides which ones are near the user's region. Pure Dart (no
// Flutter imports) so it is easy to test.
//
// GDACS is international, not the official Philippine warning authority:
// alerts always tell the user to check PAGASA.

import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:http/http.dart' as http;

/// A Philippine region with the approximate centre used for distances.
class PhRegion {
  /// Stored in settings as `region`.
  final String code;

  /// Proper name, the same in English and Filipino.
  final String name;
  final double lat;
  final double lon;

  const PhRegion(this.code, this.name, this.lat, this.lon);
}

/// The 18 administrative regions (NIR was created in 2024). Centres are
/// approximate; at a 500 km radius an error of a few dozen km does not
/// change which storms count.
const List<PhRegion> phRegions = [
  PhRegion('NCR', 'NCR (Metro Manila)', 14.60, 121.00),
  PhRegion('CAR', 'CAR (Cordillera)', 17.35, 121.15),
  PhRegion('R1', 'Region I (Ilocos)', 16.80, 120.45),
  PhRegion('R2', 'Region II (Cagayan Valley)', 17.30, 121.75),
  PhRegion('R3', 'Region III (Central Luzon)', 15.40, 120.75),
  PhRegion('R4A', 'Region IV-A (CALABARZON)', 14.15, 121.35),
  PhRegion('MIMAROPA', 'MIMAROPA', 12.00, 120.00),
  PhRegion('R5', 'Region V (Bicol)', 13.40, 123.40),
  PhRegion('R6', 'Region VI (Western Visayas)', 10.90, 122.50),
  PhRegion('NIR', 'NIR (Negros Island)', 10.00, 122.95),
  PhRegion('R7', 'Region VII (Central Visayas)', 10.00, 123.70),
  PhRegion('R8', 'Region VIII (Eastern Visayas)', 11.40, 125.00),
  PhRegion('R9', 'Region IX (Zamboanga Peninsula)', 7.90, 122.70),
  PhRegion('R10', 'Region X (Northern Mindanao)', 8.10, 124.60),
  PhRegion('R11', 'Region XI (Davao)', 7.20, 125.90),
  PhRegion('R12', 'Region XII (SOCCSKSARGEN)', 6.50, 124.80),
  PhRegion('R13', 'Region XIII (Caraga)', 8.80, 125.80),
  PhRegion('BARMM', 'BARMM (Bangsamoro)', 7.10, 124.20),
];

PhRegion? regionByCode(Object? code) {
  for (final r in phRegions) {
    if (r.code == code) return r;
  }
  return null;
}

const double earthRadiusKm = 6371;

/// Great-circle distance in km (haversine formula).
double haversineKm(double lat1, double lon1, double lat2, double lon2) {
  double rad(double deg) => deg * math.pi / 180;
  final dLat = rad(lat2 - lat1);
  final dLon = rad(lon2 - lon1);
  final h =
      math.pow(math.sin(dLat / 2), 2) +
      math.cos(rad(lat1)) *
          math.cos(rad(lat2)) *
          math.pow(math.sin(dLon / 2), 2);
  return 2 * earthRadiusKm * math.asin(math.sqrt(h.clamp(0, 1)));
}

/// One GDACS tropical cyclone event (latest episode).
class CycloneEvent {
  final int eventId;

  /// GDACS name, e.g. `CHAMPI-26` (name, then the year).
  final String gdacsName;

  /// Green, Orange or Red.
  final String alertLevel;

  /// False for storms that are over.
  final bool isCurrent;
  final double lat;
  final double lon;
  final bool affectsPhilippines;

  const CycloneEvent({
    required this.eventId,
    required this.gdacsName,
    required this.alertLevel,
    required this.isCurrent,
    required this.lat,
    required this.lon,
    required this.affectsPhilippines,
  });

  /// `CHAMPI-26` -> `Champi`.
  String get displayName {
    final dash = gdacsName.lastIndexOf('-');
    final base = dash > 0 ? gdacsName.substring(0, dash) : gdacsName;
    if (base.isEmpty) return gdacsName;
    return base[0].toUpperCase() + base.substring(1).toLowerCase();
  }

  bool get isOrangeOrRed => alertLevel == 'Orange' || alertLevel == 'Red';

  /// Reads one GeoJSON feature; null when it is not a usable TC event.
  static CycloneEvent? tryParse(Object? feature) {
    if (feature is! Map) return null;
    final p = feature['properties'];
    final geometry = feature['geometry'];
    if (p is! Map || geometry is! Map) return null;
    if (p['eventtype'] != 'TC') return null;
    final id = p['eventid'];
    final name = p['eventname'];
    final level = p['alertlevel'];
    final coords = geometry['coordinates'];
    if (id is! int || name is! String || level is! String) return null;
    if (coords is! List || coords.length < 2) return null;
    final lon = coords[0];
    final lat = coords[1];
    if (lon is! num || lat is! num) return null;
    final current = p['iscurrent'];
    return CycloneEvent(
      eventId: id,
      gdacsName: name,
      alertLevel: level,
      isCurrent: current == true || current == 'true',
      lat: lat.toDouble(),
      lon: lon.toDouble(),
      affectsPhilippines: _mentionsPhilippines(p),
    );
  }

  static bool _mentionsPhilippines(Map p) {
    final iso3 = p['iso3'];
    if (iso3 is String && iso3.contains('PHL')) return true;
    final affected = p['affectedcountries'];
    return affected is List &&
        affected.any((c) => c is Map && c['iso3'] == 'PHL');
  }
}

/// Parses a GDACS event list (GeoJSON FeatureCollection). Features that are
/// not usable TC events are skipped. An empty body means no events.
/// Throws [FormatException] when the body is not an event list.
List<CycloneEvent> parseCyclones(String body) {
  if (body.trim().isEmpty) return const [];
  final data = jsonDecode(body);
  if (data is! Map || data['features'] is! List) {
    throw const FormatException('GDACS response has no features list');
  }
  return [for (final f in data['features'] as List) ?CycloneEvent.tryParse(f)];
}

/// A current storm the user should hear about.
class NearbyCyclone {
  final CycloneEvent event;

  /// From the region's centre; null when no region is set.
  final double? distanceKm;

  const NearbyCyclone(this.event, this.distanceKm);
}

/// Current storms within [radiusKm] of [region], or affecting the
/// Philippines at alert level Orange or Red. One entry per event.
List<NearbyCyclone> nearbyCyclones(
  List<CycloneEvent> events, {
  PhRegion? region,
  double radiusKm = 500,
}) {
  final seen = <int>{};
  final out = <NearbyCyclone>[];
  for (final e in events) {
    if (!e.isCurrent || !seen.add(e.eventId)) continue;
    final distance = region == null
        ? null
        : haversineKm(region.lat, region.lon, e.lat, e.lon);
    final near = distance != null && distance <= radiusKm;
    if (near || (e.affectsPhilippines && e.isOrangeOrRed)) {
      out.add(NearbyCyclone(e, distance));
    }
  }
  return out;
}

/// The typhoon check could not get data (offline, timeout, server error, or
/// an unexpected response). The app skips the check silently.
class TyphoonUnavailable implements Exception {
  final String reason;
  final Object? cause;

  const TyphoonUnavailable(this.reason, [this.cause]);

  @override
  String toString() => 'Typhoon data unavailable: $reason';
}

/// Reads tropical cyclone events from GDACS.
class GdacsClient {
  GdacsClient({
    http.Client? client,
    DateTime Function()? now,
    this.timeout = defaultTimeout,
  }) : _client = client ?? http.Client(),
       _now = now ?? DateTime.now;

  final http.Client _client;
  final DateTime Function() _now;

  /// How long to wait for GDACS before giving up (offline-like).
  final Duration timeout;

  static const defaultTimeout = Duration(seconds: 15);

  /// Storms that started within this many days; a typhoon rarely lasts
  /// more than three weeks.
  static const lookBackDays = 30;

  /// Search endpoint (checked against the GDACS Swagger, 2026-12-05).
  Uri searchUri() {
    final from = _now().toUtc().subtract(const Duration(days: lookBackDays));
    final date =
        '${from.year.toString().padLeft(4, '0')}-'
        '${from.month.toString().padLeft(2, '0')}-'
        '${from.day.toString().padLeft(2, '0')}';
    return searchEndpoint.replace(
      queryParameters: {
        'eventlist': 'TC',
        'alertlevel': 'Green;Orange;Red',
        'fromDate': date,
        'pageSize': '100',
      },
    );
  }

  static final searchEndpoint = Uri.parse(
    'https://www.gdacs.org/gdacsapi/api/events/geteventlist/SEARCH',
  );

  /// Recent TC events, current or not. Throws [TyphoonUnavailable] on any
  /// network or format problem.
  Future<List<CycloneEvent>> fetchCyclones() async {
    final http.Response response;
    try {
      response = await _client.get(searchUri()).timeout(timeout);
    } on TimeoutException catch (e) {
      throw TyphoonUnavailable('timed out', e);
    } on Exception catch (e) {
      // ClientException, and TLS errors the IO client does not wrap (e.g. a
      // Wi-Fi login page): all mean "no usable connection".
      throw TyphoonUnavailable('no connection', e);
    }
    if (response.statusCode == 204) return const [];
    if (response.statusCode != 200) {
      throw TyphoonUnavailable('HTTP ${response.statusCode}');
    }
    try {
      return parseCyclones(response.body);
    } on FormatException catch (e) {
      throw TyphoonUnavailable('unexpected response', e);
    }
  }
}
