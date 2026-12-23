import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_soil/core/services/agronomic_advisory_service.dart';
import 'package:smart_soil/data/models/crop_recommendation_model.dart';
import 'package:smart_soil/data/models/soil_reading_model.dart';
import 'package:smart_soil/data/models/weather_forecast_model.dart';
import 'package:smart_soil/data/services/backend_api_client.dart';
import 'package:smart_soil/data/services/http_transport.dart';
import 'package:smart_soil/ui/ai_chat/view_models/ai_chat_view_model.dart';

void main() {
  group('Multi-Agent Context Payload Builder & POST Sync', () {
    const service = AgronomicAdvisoryService();

    final sampleSoil = SoilReadingModel.fromJson(const {
      'ph': 6.65,
      'moisture': 54.2,
      'nitrogen': 76.4,
      'phosphorus': 39.0,
      'potassium': 162.5,
      'temperature': 24.5,
      'humidity': 61.0,
    });

    const sampleWeather = WeatherForecastModel(
      temperature: 27.3,
      humidity: 68.0,
      rainfall: 14.25,
      rainfallPeriod: '16-day forecast (mm)',
      time: '2026-12-23',
    );

    const sampleCrop = CropRecommendationItem(
      cropName: 'Chickpea',
      suitabilityScore: 0.91,
      season: 'Rabi',
      confidenceLevel: 'High',
      agronomicHighlights: ['Low water need'],
      optimalConditions: AgronomicAdvisoryService.defaultConditions,
    );

    test('buildAgentContextPayload serializes soil, weather, top_crop and locale', () {
      final payload = service.buildAgentContextPayload(
        reading: sampleSoil,
        weather: sampleWeather,
        topCrop: sampleCrop,
        locale: 'hi',
      );

      expect(payload['locale'], 'hi');
      expect(payload['top_crop'], 'Chickpea');

      final soilMap = payload['soil'] as Map<String, dynamic>;
      expect(soilMap['N'], 76.4);
      expect(soilMap['P'], 39.0);
      expect(soilMap['K'], 162.5);
      expect(soilMap['pH'], 6.65);
      expect(soilMap['moisture'], 54.2);
      expect(soilMap['health_score'], sampleSoil.healthScore);

      final weatherMap = payload['weather'] as Map<String, dynamic>;
      expect(weatherMap['temperature'], 27.3);
      expect(weatherMap['humidity'], 68.0);
      expect(weatherMap['rainfall'], 14.25);
      expect(weatherMap['risk_level'], 'low');
    });

    test('AiChatViewModel posts serialized context payload to POST /api/ai/agents', () async {
      Map<String, dynamic>? capturedBody;

      final client = BackendApiClient(
        enableLiveNetwork: true,
        statusHttpExecutor: ({
          required String method,
          required Uri uri,
          Map<String, String>? headers,
          String? body,
          Duration timeout = const Duration(seconds: 4),
        }) async {
          if (method == 'POST' && uri.path == '/api/ai/agents') {
            capturedBody = jsonDecode(body!) as Map<String, dynamic>;
            return HttpTransportResult(
              statusCode: 200,
              body: jsonEncode({
                'top_crop': 'Chickpea',
                'soil_analyst': {
                  'health_score': 88,
                  'status_hi': 'संतुलित मृदा',
                  'findings_hi': ['चना बुवाई के लिए पोषक तत्व अनुकूल हैं।'],
                },
                'weather_planner': {
                  'risk_level': 'low',
                  'outlook_hi': 'मौसम पूरी तरह अनुकूल है।',
                  'window_advice_hi': 'सुबह हल्की सिंचाई करें।',
                },
              }),
            );
          }
          return null;
        },
      );

      final chatVm = AiChatViewModel(apiClient: client);
      final result = await chatVm.refreshAgentInsights(
        soil: sampleSoil,
        weather: sampleWeather,
        topCrop: sampleCrop,
        locale: 'hi',
      );

      expect(capturedBody, isNotNull);
      expect(capturedBody!['locale'], 'hi');
      expect(capturedBody!['top_crop'], 'Chickpea');
      expect((capturedBody!['soil'] as Map)['N'], 76.4);
      expect(result.isFromCloudAgent, isTrue);
      expect(result.soilAnalyst.healthScore, 88);
    });
  });
}
