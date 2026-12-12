import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_soil/core/services/agronomic_advisory_service.dart';
import 'package:smart_soil/data/models/soil_reading_model.dart';
import 'package:smart_soil/data/models/weather_forecast_model.dart';
import 'package:smart_soil/ui/recommendations/widgets/irrigation_advisory_card.dart';

void main() {
  group('Sprint 8 Week 2: Smart Irrigation Advisory & Pump Relay Tests', () {
    const service = AgronomicAdvisoryService();

    WeatherForecastModel buildWeather({required double rainMm}) =>
        WeatherForecastModel(
          temperature: 26.0,
          humidity: 60.0,
          rainfall: rainMm,
          rainfallPeriod: '16-day forecast (mm)',
          time: '2026-12-12',
        );

    SoilReadingModel buildSoil({required double moisture}) =>
        SoilReadingModel.fromJson({
          'moisture': moisture,
          'ph': 6.8,
          'nitrogen': 85.0,
          'phosphorus': 38.0,
          'potassium': 180.0,
          'temperature': 25.0,
          'humidity': 62.0,
        });

    test('evaluates all 5 irrigation states accurately based on moisture & rainfall', () {
      // 1. Waterlogged -> Halt Pump
      final waterlogged = service.evaluateIrrigation(
        reading: buildSoil(moisture: 86.0),
        weather: buildWeather(rainMm: 5.0),
      );
      expect(waterlogged.action, IrrigationAction.haltWaterlogged);
      expect(waterlogged.needsPumpOn, isFalse);

      // 2. Dry soil + heavy forecast rain -> Defer irrigation
      final rainPause = service.evaluateIrrigation(
        reading: buildSoil(moisture: 40.0),
        weather: buildWeather(rainMm: 32.0),
      );
      expect(rainPause.action, IrrigationAction.deferRainExpected);
      expect(rainPause.needsPumpOn, isFalse);

      // 3. Severe drought + dry weather -> Urgent Irrigate
      final urgent = service.evaluateIrrigation(
        reading: buildSoil(moisture: 22.0),
        weather: buildWeather(rainMm: 4.0),
      );
      expect(urgent.action, IrrigationAction.urgentIrrigate);
      expect(urgent.needsPumpOn, isTrue);
      expect(urgent.recommendedDepthMm, greaterThan(20.0));

      // 4. Slight deficit -> Schedule Drip
      final schedule = service.evaluateIrrigation(
        reading: buildSoil(moisture: 46.0),
        weather: buildWeather(rainMm: 2.0),
        customTargetMoisturePct: 58.0,
      );
      expect(schedule.action, IrrigationAction.scheduleIrrigate);
      expect(schedule.needsPumpOn, isTrue);

      // 5. Balanced moisture -> Optimal
      final optimal = service.evaluateIrrigation(
        reading: buildSoil(moisture: 58.0),
        weather: buildWeather(rainMm: 5.0),
      );
      expect(optimal.action, IrrigationAction.optimal);
      expect(optimal.needsPumpOn, isFalse);
    });

    testWidgets('IrrigationAdvisoryCard renders bilingual state and handles pump toggle', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: IrrigationAdvisoryCard(
                reading: buildSoil(moisture: 58.0),
                weather: buildWeather(rainMm: 8.5),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Smart Irrigation Advisory'), findsOneWidget);
      expect(find.text('Status: PUMP OFF (Standby)'), findsOneWidget);

      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      expect(find.text('Status: PUMP ON (Active Cycle)'), findsOneWidget);

      // Waterlogged safety lockout disables pump toggle even in Hindi mode
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: IrrigationAdvisoryCard(
                reading: buildSoil(moisture: 88.0),
                weather: buildWeather(rainMm: 40.0),
                isHindi: true,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('स्मार्ट सिंचाई सलाहकार'), findsOneWidget);
      expect(find.text('पंप रोकें'), findsOneWidget);
    });
  });
}
