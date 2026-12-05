// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hikenav_mobile/core/platform/gnss_channel.dart';
import 'package:hikenav_mobile/features/gnss/widgets/compass_widget.dart';

void main() {
  group('CompassMath', () {
    test('normalizes degrees and formats Indonesian cardinal labels', () {
      expect(CompassMath.normalizeDegrees(-30), 330);
      expect(CompassMath.normalizeDegrees(365), 5);
      expect(CompassMath.formatBearing(0), '0° U');
      expect(CompassMath.formatBearing(45), '45° TL');
      expect(CompassMath.formatBearing(90), '90° T');
      expect(CompassMath.formatBearing(225), '225° BD');
      expect(
        CompassMath.relativeAngleDegrees(
          targetBearingDegrees: 30,
          headingDegrees: 350,
        ),
        40,
      );
    });
  });

  group('CompassCard', () {
    testWidgets('displays heading degrees and cardinal direction', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CompassCard(
              reading: CompassReading(
                azimuthDegrees: 92,
                accuracy: CompassAccuracy.high,
                hasMagnetometer: true,
                timestamp: DateTime(2026, 11, 29),
              ),
            ),
          ),
        ),
      );

      expect(find.byKey(const ValueKey('compass_dial')), findsOneWidget);
      expect(find.text('92°'), findsOneWidget);
      expect(find.text('Timur'), findsOneWidget);
      expect(find.text('92° T'), findsOneWidget);
    });

    testWidgets('shows route bearing guide when off-route', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CompassCard(
              reading: CompassReading(
                azimuthDegrees: 180,
                accuracy: CompassAccuracy.high,
                hasMagnetometer: true,
                timestamp: DateTime(2026, 11, 29),
              ),
              isOffRoute: true,
              targetBearingDegrees: 45,
              targetDistanceMeters: 52.4,
            ),
          ),
        ),
      );

      expect(find.byKey(const ValueKey('compass_dial')), findsOneWidget);
      expect(find.text('Arah ke jalur: 45° TL (52 m)'), findsOneWidget);
    });

    testWidgets(
      'hides compass dial and keeps bearing text when magnetometer is missing',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: CompassCard(
                reading: CompassReading(
                  azimuthDegrees: null,
                  accuracy: CompassAccuracy.unavailable,
                  hasMagnetometer: false,
                  timestamp: DateTime(2026, 11, 29),
                ),
                isOffRoute: true,
                targetBearingDegrees: 135,
                targetDistanceMeters: 38,
              ),
            ),
          ),
        );

        expect(find.byKey(const ValueKey('compass_dial')), findsNothing);
        expect(find.text('135° TG'), findsOneWidget);
        expect(find.text('(38 m)'), findsOneWidget);
        expect(
          find.text('Sensor magnetometer tidak tersedia di perangkat ini.'),
          findsOneWidget,
        );
      },
    );

    testWidgets('shows figure-8 calibration hint on low accuracy', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CompassCard(
              reading: CompassReading(
                azimuthDegrees: 12,
                accuracy: CompassAccuracy.low,
                hasMagnetometer: true,
                timestamp: DateTime(2026, 11, 29),
              ),
            ),
          ),
        ),
      );

      expect(find.textContaining('membentuk angka 8'), findsOneWidget);
    });

    testWidgets('renders without overflow at 360dp width and 2.0 text scale', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 720);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(2.0)),
            child: Scaffold(
              body: SingleChildScrollView(
                child: CompassCard(
                  reading: CompassReading(
                    azimuthDegrees: 315,
                    accuracy: CompassAccuracy.unreliable,
                    hasMagnetometer: true,
                    timestamp: DateTime(2026, 11, 29),
                  ),
                  isOffRoute: true,
                  targetBearingDegrees: 15,
                  targetDistanceMeters: 80,
                ),
              ),
            ),
          ),
        ),
      );

      expect(tester.takeException(), isNull);
    });
  });
}
