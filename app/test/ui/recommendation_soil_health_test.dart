import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_soil/core/services/agronomic_advisory_service.dart';
import 'package:smart_soil/core/state/smart_soil_scope.dart';
import 'package:smart_soil/data/models/crop_recommendation_model.dart';
import 'package:smart_soil/data/models/soil_reading_model.dart';
import 'package:smart_soil/data/services/backend_api_client.dart';
import 'package:smart_soil/data/services/http_transport.dart';
import 'package:smart_soil/ui/farm_soil/views/farm_soil_telemetry_screen.dart';
import 'package:smart_soil/ui/recommendations/views/recommendation_advisory_screen.dart';
import 'package:smart_soil/ui/recommendations/widgets/soil_health_breakdown_card.dart';

void main() {
  group('Sprint 8 Week 1: Recommendation Screen, Soil Health & Node Pairing', () {
    test('AgronomicAdvisoryService.evaluateSoilBreakdown classifies Deficit, Optimal, and Excess', () {
      const service = AgronomicAdvisoryService();
      final reading = SoilReadingModel.fromJson(const {
        'moisture': 25.0, // Deficit (< 45)
        'ph': 6.6, // Optimal (6.0-7.5)
        'nitrogen': 35.0, // Deficit (< 70)
        'phosphorus': 40.0, // Optimal (30-50)
        'potassium': 220.0, // Excess (> 100)
        'temperature': 25.0,
        'humidity': 60.0,
      });

      const target = CropOptimalConditions(
        minN: 70,
        maxN: 110,
        minP: 30,
        maxP: 50,
        minK: 40,
        maxK: 100,
        minPh: 6.0,
        maxPh: 7.5,
        minTemp: 18,
        maxTemp: 30,
        minHumidity: 40,
        maxHumidity: 80,
        minRainfall: 60,
        maxRainfall: 140,
      );

      final items = service.evaluateSoilBreakdown(
        reading: reading,
        target: target,
      );
      expect(items.length, 5);
      expect(items[0].status, NutrientAlignmentStatus.deficit);
      expect(items[1].status, NutrientAlignmentStatus.optimal);
      expect(items[2].status, NutrientAlignmentStatus.deficit);
      expect(items[2].deficitAmount, closeTo(35.0, 0.01));
      expect(items[3].status, NutrientAlignmentStatus.optimal);
      expect(items[4].status, NutrientAlignmentStatus.excess);
    });

    testWidgets('RecommendationAdvisoryScreen renders season filters and SoilHealthBreakdownCard', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        const SmartSoilAppState(
          child: MaterialApp(
            home: RecommendationAdvisoryScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Kharif'), findsOneWidget);
      expect(find.text('Rabi'), findsOneWidget);

      await tester.tap(find.text('Rabi'));
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.byType(SoilHealthBreakdownCard),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.byType(SoilHealthBreakdownCard), findsOneWidget);
    });

    testWidgets('FarmSoilTelemetryScreen Pair Node dialog posts to /api/devices/pair', (
      WidgetTester tester,
    ) async {
      String? pairedDeviceRequested;
      final mockClient = BackendApiClient(
        enableLiveNetwork: true,
        statusHttpExecutor: ({
          required String method,
          required Uri uri,
          Map<String, String>? headers,
          String? body,
          Duration timeout = const Duration(seconds: 4),
        }) async {
          if (method == 'POST' && uri.path == '/api/devices/pair') {
            final decoded = jsonDecode(body!) as Map<String, dynamic>;
            pairedDeviceRequested = decoded['device_id']?.toString();
            return HttpTransportResult(
              statusCode: 200,
              body: jsonEncode({
                'device_id': pairedDeviceRequested,
                'owner_uid': 'UID_01',
                'farmer_id': 'F_SAMPLE_001',
                'status': 'paired',
              }),
            );
          }
          return null;
        },
      )..setAuthToken('JWT_TOKEN');

      await tester.pumpWidget(
        SmartSoilAppState(
          apiClientOverride: mockClient,
          child: const MaterialApp(
            home: Scaffold(body: FarmSoilTelemetryScreen()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.link_rounded));
      await tester.pumpAndSettle();
      expect(find.text('Pair ESP32 Sensor Node'), findsOneWidget);

      await tester.enterText(find.byType(TextField).first, 'ESP32_SAMPLE_001');
      await tester.enterText(find.byType(TextField).last, 'PAIR-1234');
      await tester.tap(find.text('Pair Node'));
      await tester.pumpAndSettle();

      expect(pairedDeviceRequested, 'ESP32_SAMPLE_001');
      expect(find.textContaining('Paired ESP32_SAMPLE_001'), findsOneWidget);
    });
  });
}
