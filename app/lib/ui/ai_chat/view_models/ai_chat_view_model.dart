import 'package:flutter/material.dart';
import '../../../core/services/agronomic_advisory_service.dart';
import '../../../core/services/ml_engine_service.dart';
import '../../../data/models/crop_recommendation_model.dart';
import '../../../data/models/weather_forecast_model.dart';
import '../../../data/services/backend_api_client.dart';
import '../../../domain/models/soil_reading.dart';

class ChatMessage {
  final String sender; // 'user' or 'ai'
  final String text;
  final DateTime timestamp;

  ChatMessage({
    required this.sender,
    required this.text,
    DateTime? timestamp,
  }) : timestamp = timestamp ?? DateTime.now();

  bool get isUser => sender == 'user';
}

class AiChatViewModel extends ChangeNotifier {
  final MLEngineService _mlEngine;
  final AgronomicAdvisoryService _advisoryService;
  final BackendApiClient? _apiClient;
  final List<ChatMessage> _messages = [];
  MultiAgentInsightBundle? _latestAgentInsights;
  bool _isRefreshingAgents = false;

  List<ChatMessage> get messages => List.unmodifiable(_messages);
  MultiAgentInsightBundle? get latestAgentInsights => _latestAgentInsights;
  bool get isRefreshingAgents => _isRefreshingAgents;

  AiChatViewModel({
    MLEngineService? mlEngine,
    AgronomicAdvisoryService? advisoryService,
    BackendApiClient? apiClient,
  })  : _mlEngine = mlEngine ?? MLEngineService(),
        _advisoryService = advisoryService ?? const AgronomicAdvisoryService(),
        _apiClient = apiClient {
    _messages.add(
      ChatMessage(
        sender: 'ai',
        text: 'Hello! I am your Smart Soil AI Assistant. Ask me anything about crop diseases, soil fertility, or fertilizer schedules. / नमस्ते! मैं आपका स्मार्ट सॉइल एआई सहायक हूँ।',
      ),
    );
  }

  /// Generates structured Soil Analyst and Weather Planner agent outputs,
  /// preferring backend `/api/ai/agents` when connected with seamless offline fallback.
  Future<MultiAgentInsightBundle> refreshAgentInsights({
    required SoilReading soil,
    required WeatherForecastModel weather,
    CropRecommendationItem? topCrop,
    String locale = 'en',
  }) async {
    _isRefreshingAgents = true;
    notifyListeners();

    try {
      final client = _apiClient;
      if (client != null) {
        final contextPayload = _advisoryService.buildAgentContextPayload(
          reading: soil,
          weather: weather,
          topCrop: topCrop,
          locale: locale,
        );
        final cloudJson = await client.requestMultiAgentInsights(contextPayload);
        if (cloudJson != null &&
            cloudJson['soil_analyst'] is Map &&
            cloudJson['weather_planner'] is Map) {
          final parsed = MultiAgentInsightBundle.fromJson(cloudJson);
          _latestAgentInsights = parsed;
          notifyListeners();
          return parsed;
        }
      }
    } catch (_) {
      // Fall back smoothly to on-device multi-agent advisory engine
    } finally {
      _isRefreshingAgents = false;
    }

    final bundle = _advisoryService.buildAgentInsights(
      reading: soil,
      weather: weather,
      topCrop: topCrop,
    );
    _latestAgentInsights = bundle;
    notifyListeners();
    return bundle;
  }

  void sendMessage(String query, {SoilReading? currentSoil}) {
    if (query.trim().isEmpty) return;

    _messages.add(ChatMessage(sender: 'user', text: query));
    notifyListeners();

    Future.delayed(const Duration(milliseconds: 500), () {
      final responseText = currentSoil != null
          ? _mlEngine.generateAgronomicAdvice(query: query, currentSoil: currentSoil)
          : 'Based on live Smart Soil telemetry, your soil conditions are being actively monitored. Maintain adequate irrigation and scheduled fertilization according to your crop calendar.';
      _messages.add(ChatMessage(sender: 'ai', text: responseText));
      notifyListeners();
    });
  }
}
