import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_soil/core/services/agronomic_advisory_service.dart';
import 'package:smart_soil/core/state/smart_soil_scope.dart';
import 'package:smart_soil/data/models/crop_recommendation_model.dart';
import 'package:smart_soil/data/models/soil_reading_model.dart';
import 'package:smart_soil/data/models/weather_forecast_model.dart';
import 'package:smart_soil/data/services/backend_api_client.dart';
import 'package:smart_soil/data/services/http_transport.dart';
import 'package:smart_soil/ui/ai_chat/view_models/ai_chat_view_model.dart';
import 'package:smart_soil/ui/ai_chat/views/agronomic_chat_screen.dart';
import 'package:smart_soil/ui/recommendations/widgets/fertilizer_dosage_card.dart';

void main() {
  group('Sprint 8 Week 3 & Sprint 9 Week 1: Fertilizer Calculator & Multi-Agent AI Flow', () {
    const service = AgronomicAdvisoryService();

    const wheatCrop = CropRecommendationItem(
      cropName: 'Wheat',
      suitabilityScore: 0.94,
      season: 'Rabi',
      confidenceLevel: 'High',
      agronomicHighlights: ['Balanced NPK response'],
      optimalConditions: CropOptimalConditions(
        minN: 70,
        maxN: 105,
        minP: 34,
        maxP: 55,
        minK: 36,
        maxK: 60,
        minPh: 6.2,
        maxPh: 7.4,
        minTemp: 15,
        maxTemp: 26,
        minHumidity: 45,
        maxHumidity: 75,
        minRainfall: 60,
        maxRainfall: 140,
      ),
    );

    test('calculateFertilizerPlan computes Urea, DAP, MOP, Lime & scales linearly with acreage', () {
      final deficientSoil = SoilReadingModel.fromJson(const {
        'ph': 5.3,
        'moisture': 45.0,
        'nitrogen': 35.0,
        'phosphorus': 18.0,
        'potassium': 22.0,
        'temperature': 22.0,
        'humidity': 55.0,
      });

      final plan1Ac = service.calculateFertilizerPlan(
        reading: deficientSoil,
        selectedCrop: wheatCrop,
        farmAcres: 1.0,
      );
      final plan5Ac = service.calculateFertilizerPlan(
        reading: deficientSoil,
        selectedCrop: wheatCrop,
        farmAcres: 5.0,
      );

      expect(plan1Ac.isSoilBalanced, isFalse);
      expect(plan1Ac.items.length, 4); // Urea + DAP + MOP + Lime
      expect(
        plan5Ac.totalFertilizerKg,
        closeTo(plan1Ac.totalFertilizerKg * 5.0, 1.0),
      );

      final balancedSoil = SoilReadingModel.fromJson(const {
        'ph': 6.8,
        'moisture': 55.0,
        'nitrogen': 85.0,
        'phosphorus': 42.0,
        'potassium': 50.0,
        'temperature': 22.0,
        'humidity': 55.0,
      });
      final balancedPlan = service.calculateFertilizerPlan(
        reading: balancedSoil,
        selectedCrop: wheatCrop,
        farmAcres: 2.0,
      );
      expect(balancedPlan.isSoilBalanced, isTrue);
      expect(balancedPlan.items, isEmpty);
    });

    test('buildAgentInsights produces SoilAnalystReport and WeatherPlannerReport', () {
      final lowNSoil = SoilReadingModel.fromJson(const {
        'ph': 6.6,
        'moisture': 52.0,
        'nitrogen': 32.0,
        'phosphorus': 38.0,
        'potassium': 140.0,
        'temperature': 24.0,
        'humidity': 62.0,
      });
      const highHumidityWeather = WeatherForecastModel(
        temperature: 25.0,
        humidity: 90.0,
        rainfall: 18.0,
        rainfallPeriod: '16-day forecast (mm)',
        time: '2026-12-12',
      );

      final bundle = service.buildAgentInsights(
        reading: lowNSoil,
        weather: highHumidityWeather,
        topCrop: wheatCrop,
      );

      expect(bundle.topCropName, 'Wheat');
      expect(bundle.soilAnalyst.findingsEn.first, contains('Nitrogen low'));
      expect(bundle.weatherPlanner.riskLevel, WeatherRiskLevel.high);
      expect(bundle.weatherPlanner.outlookEn, contains('fungal blight'));
    });

    testWidgets('FertilizerDosageCard updates total dose when acreage preset chip is tapped', (
      WidgetTester tester,
    ) async {
      final soil = SoilReadingModel.fromJson(const {
        'ph': 6.5,
        'moisture': 55.0,
        'nitrogen': 40.0,
        'phosphorus': 38.0,
        'potassium': 50.0,
        'temperature': 24.0,
        'humidity': 60.0,
      });

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: FertilizerDosageCard(
                reading: soil,
                selectedCrop: wheatCrop,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('NPK & pH Fertilizer Calculator'), findsOneWidget);
      expect(find.text('Farm Acreage: 2.0 Acres'), findsOneWidget);

      await tester.tap(find.text('5 ac'));
      await tester.pumpAndSettle();
      expect(find.text('Farm Acreage: 5.0 Acres'), findsOneWidget);
      expect(find.text('Urea (46% N)'), findsOneWidget);
    });

    testWidgets('AgronomicChatScreen displays Soil Analyst & Weather Planner cards and refreshes', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        const SmartSoilAppState(
          child: MaterialApp(
            home: Scaffold(body: AgronomicChatScreen()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Soil Analyst Agent'), findsOneWidget);
      expect(find.text('Weather Planner Agent'), findsOneWidget);

      await tester.tap(find.text('Soil Analyst Agent'));
      await tester.pumpAndSettle();
      expect(find.text('Soil Analyst Agent Report'), findsOneWidget);
      Navigator.of(tester.element(find.text('Soil Analyst Agent Report'))).pop();
      await tester.pumpAndSettle();

      await tester.tap(find.text('Refresh Agents'));
      await tester.pumpAndSettle();

      final scope = SmartSoilScope.of(
        tester.element(find.byType(AgronomicChatScreen)),
      );
      expect(scope.chat.latestAgentInsights, isNotNull);

      // Switch locale to Hindi and verify multi-agent labels update
      scope.language.setLocale('hi');
      await tester.pumpAndSettle();
      expect(find.text('मृदा विश्लेषक एजेंट'), findsOneWidget);
      expect(find.text('मौसम योजना एजेंट'), findsOneWidget);
    });

    test('AiChatViewModel.refreshAgentInsights consumes cloud /api/ai/agents JSON & falls back offline', () async {
      final soil = SoilReadingModel.fromJson(const {
        'ph': 6.8,
        'moisture': 55.0,
        'nitrogen': 90.0,
        'phosphorus': 40.0,
        'potassium': 170.0,
        'temperature': 25.0,
        'humidity': 60.0,
      });
      const weather = WeatherForecastModel(
        temperature: 26.0,
        humidity: 60.0,
        rainfall: 10.0,
        rainfallPeriod: '16-day forecast (mm)',
        time: '2026-12-18',
      );

      final cloudClient = BackendApiClient(
        enableLiveNetwork: true,
        statusHttpExecutor: ({
          required String method,
          required Uri uri,
          Map<String, String>? headers,
          String? body,
          Duration timeout = const Duration(seconds: 4),
        }) async {
          if (uri.path == '/api/ai/agents') {
            return HttpTransportResult(
              statusCode: 200,
              body: jsonEncode({
                'top_crop': 'Mustard',
                'soil_analyst': {
                  'health_score': 92,
                  'status_en': 'Balanced Cloud Telemetry',
                  'findings_en': ['Cloud Nitrogen reserve optimal for Rabi sowing.'],
                },
                'weather_planner': {
                  'risk_level': 'moderate',
                  'outlook_en': 'Cloud Forecast: Light showers expected next week.',
                  'window_advice_en': 'Ideal foliar spray window in 48 hours.',
                },
              }),
            );
          }
          return null;
        },
      );

      final cloudVm = AiChatViewModel(apiClient: cloudClient);
      final cloudBundle = await cloudVm.refreshAgentInsights(
        soil: soil,
        weather: weather,
        topCrop: wheatCrop,
      );
      expect(cloudBundle.isFromCloudAgent, isTrue);
      expect(cloudBundle.topCropName, 'Mustard');
      expect(cloudBundle.soilAnalyst.healthScore, 92);
      expect(cloudBundle.weatherPlanner.riskLevel, WeatherRiskLevel.moderate);

      final offlineVm = AiChatViewModel(
        apiClient: BackendApiClient(enableLiveNetwork: false),
      );
      final offlineBundle = await offlineVm.refreshAgentInsights(
        soil: soil,
        weather: weather,
        topCrop: wheatCrop,
      );
      expect(offlineBundle.isFromCloudAgent, isFalse);
      expect(offlineBundle.topCropName, 'Wheat');
    });
  });
}
