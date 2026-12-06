import 'dart:math';

import 'package:geo_core/geo_core.dart';
import 'package:test/test.dart';

import 'data_file.dart';

const _ns11 = 'xmlns="http://www.topografix.com/GPX/1/1"';

String gpx(String body, {String ns = _ns11}) =>
    '<?xml version="1.0"?><gpx version="1.1" $ns>$body</gpx>';

String pt(Object lat, Object lon, [Object? ele, String tag = 'trkpt']) =>
    '<$tag lat="$lat" lon="$lon">${ele == null ? '' : '<ele>$ele</ele>'}</$tag>';

Route ok(String text) {
  final r = parseGpx(text);
  expect(r, isA<GpxOk>(), reason: '$r');
  return (r as GpxOk).route;
}

String err(String text) {
  final r = parseGpx(text);
  expect(r, isA<GpxError>());
  return (r as GpxError).message;
}

void main() {
  test('one track segment: points, elevation and name', () {
    final route = ok(
      gpx(
        '<trk><name> Jalur A </name><trkseg>'
        '${pt(-7.45, 110.43, 1500)}${pt(-7.46, 110.44, 1520.5)}${pt(-7.47, 110.45)}'
        '</trkseg></trk>',
      ),
    );
    expect(route.name, 'Jalur A');
    expect(route.segments, hasLength(1));
    final p = route.segments.single;
    expect([p[0].lat, p[0].lon, p[0].ele], [-7.45, 110.43, 1500]);
    expect(p[1].ele, 1520.5);
    expect(p[2].ele, isNull);
  });

  test('segments stay separate; empty and 1-point segments are dropped', () {
    final route = ok(
      gpx(
        '<trk>'
        '<trkseg>${pt(1, 1)}${pt(1, 2)}</trkseg>'
        '<trkseg></trkseg>'
        '<trkseg>${pt(5, 5)}</trkseg>'
        '<trkseg>${pt(2, 1)}${pt(2, 2)}${pt(2, 3)}</trkseg>'
        '</trk>',
      ),
    );
    expect(route.segments.map((s) => s.length), [2, 3]);
    expect(route.name, isNull);
  });

  test('falls back to rte/rtept when there is no track', () {
    final route = ok(
      gpx(
        '<rte><name>R</name>'
        '${pt(1, 1, null, 'rtept')}${pt(1, 2, null, 'rtept')}</rte>',
      ),
    );
    expect(route.name, 'R');
    expect(route.segments.single, hasLength(2));
  });

  test('GPX 1.0 namespace and non-numeric ele are accepted', () {
    final route = ok(
      gpx(
        '<trk><trkseg>${pt(1, 1, 'abc')}${pt(1, 2, 10)}</trkseg></trk>',
        ns: 'xmlns="http://www.topografix.com/GPX/1/0"',
      ),
    );
    expect(route.segments.single.map((p) => p.ele), [null, 10]);
  });

  group('errors', () {
    final cases = {
      'empty': ('', 'kosong'),
      'whitespace': ('  \n ', 'kosong'),
      'not xml': ('hello world', 'rusak'),
      'truncated': (gpx('<trk><trkseg>${pt(1, 1)}').substring(0, 60), 'rusak'),
      'kml root': ('<kml><Placemark/></kml>', 'bukan GPX'),
      'no points': (gpx('<trk><trkseg></trkseg></trk>'), 'tidak berisi titik'),
      'one point': (
        gpx('<trk><trkseg>${pt(1, 1)}</trkseg></trk>'),
        'minimal 2',
      ),
      'lat > 90': (
        gpx('<trk><trkseg>${pt(1, 1)}${pt(91, 1)}</trkseg></trk>'),
        'titik ke-2',
      ),
      'lon not a number': (
        gpx('<trk><trkseg>${pt(1, 'abc')}${pt(1, 1)}</trkseg></trk>'),
        'titik ke-1',
      ),
      'lat missing': (
        gpx('<trk><trkseg>${pt(1, 1)}<trkpt lon="1"/></trkseg></trk>'),
        'titik ke-2',
      ),
      'NaN': (
        gpx('<trk><trkseg>${pt('NaN', 1)}${pt(1, 1)}</trkseg></trk>'),
        'titik ke-1',
      ),
    };
    cases.forEach((name, c) {
      test(name, () => expect(err(c.$1), contains(c.$2)));
    });
  });

  test('never throws on mangled input', () {
    final valid = dataFile('routes/contoh-sintetis.gpx').readAsStringSync();
    final rnd = Random(42);
    for (var i = 0; i < 300; i++) {
      final a = rnd.nextInt(valid.length), b = rnd.nextInt(valid.length);
      final chars = valid.split('')..[rnd.nextInt(valid.length)] = '<"&'[i % 3];
      for (final s in [valid.substring(min(a, b), max(a, b)), chars.join()]) {
        expect(parseGpx(s), isA<GpxResult>());
      }
    }
  });

  test('team sample file in data/routes parses', () {
    final route = ok(dataFile('routes/contoh-sintetis.gpx').readAsStringSync());
    expect(route.name, contains('SINTETIS'));
    expect(route.segments.single, hasLength(6));
  });

  test('OSM Merbabu routes parse and preserve mapped discontinuity', () {
    final selo = ok(dataFile('routes/merbabu-selo.gpx').readAsStringSync());
    expect(selo.name, contains('Merbabu via Selo-Gancik'));
    expect(selo.segments, hasLength(1));

    final suwanting = ok(
      dataFile('routes/merbabu-suwanting.gpx').readAsStringSync(),
    );
    expect(suwanting.name, contains('Merbabu via Suwanting'));
    expect(suwanting.segments, hasLength(2));
    expect(selo.waypoints.length, greaterThanOrEqualTo(4));
    expect(selo.waypoints.first.name, 'Pos 1');
  });

  test(
    'buildRouteSummary calculates points, segments, distance and elevation',
    () {
      final route = ok(
        gpx(
          '<trk><trkseg>'
          '${pt(-7.45, 110.43, 1500)}'
          '${pt(-7.46, 110.44, 1520)}'
          '${pt(-7.47, 110.45, 1490)}'
          '</trkseg><trkseg>'
          '${pt(-7.48, 110.46, 1510)}'
          '${pt(-7.49, 110.47, 1530)}'
          '</trkseg></trk>',
        ),
      );

      final summary = buildRouteSummary(route);

      expect(summary.pointCount, 5);
      expect(summary.segmentCount, 2);
      expect(summary.distanceMeters, greaterThan(0));
      expect(summary.minElevation, 1490);
      expect(summary.maxElevation, 1530);
      expect(summary.startTime, isNull);
      expect(summary.endTime, isNull);
    },
  );

  test('buildRouteSummary handles missing elevation and time', () {
    final route = ok(
      gpx(
        '<trk><trkseg>'
        '${pt(1, 1)}${pt(1, 2)}'
        '</trkseg></trk>',
      ),
    );

    final summary = buildRouteSummary(route);

    expect(summary.pointCount, 2);
    expect(summary.segmentCount, 1);
    expect(summary.distanceMeters, greaterThan(0));
    expect(summary.minElevation, isNull);
    expect(summary.maxElevation, isNull);
    expect(summary.startTime, isNull);
    expect(summary.endTime, isNull);
  });

  test('buildRouteSummary uses earliest and latest GPX time', () {
    final route = ok(
      gpx(
        '<trk><trkseg>'
        '<trkpt lat="-7.45" lon="110.43"><time>2026-12-05T14:30:00Z</time></trkpt>'
        '<trkpt lat="-7.46" lon="110.44"><time>2026-12-05T14:32:00Z</time></trkpt>'
        '</trkseg></trk>',
      ),
    );

    final summary = buildRouteSummary(route);

    expect(summary.startTime, DateTime.parse('2026-12-05T14:30:00Z').toUtc());
    expect(summary.endTime, DateTime.parse('2026-12-05T14:32:00Z').toUtc());
  });

  test('buildRouteSummary handles empty route', () {
    final summary = buildRouteSummary(const Route(null, []));

    expect(summary.pointCount, 0);
    expect(summary.segmentCount, 0);
    expect(summary.distanceMeters, 0);
    expect(summary.minElevation, isNull);
    expect(summary.maxElevation, isNull);
    expect(summary.startTime, isNull);
    expect(summary.endTime, isNull);
  });
}
