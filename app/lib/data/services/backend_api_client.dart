import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform, kIsWeb;
import '../models/backend_models.dart';
import '../models/cloud_soil_record_model.dart';
import '../models/weather_forecast_model.dart';
import 'http_transport.dart';

/// Custom HTTP execution callback for dependency injection in tests and live builds.
typedef ApiHttpExecutor = Future<String?> Function({
  required String method,
  required Uri uri,
  Map<String, String>? headers,
  String? body,
  Duration timeout,
});

/// Status-aware HTTP execution callback supporting structured HTTP error handling.
typedef ApiStatusHttpExecutor = Future<HttpTransportResult?> Function({
  required String method,
  required Uri uri,
  Map<String, String>? headers,
  String? body,
  Duration timeout,
});

/// HTTP Client that interacts with Chetan Singh's FastAPI / Firebase Cloud Backend.
/// Matches all 12 endpoints documented in `backend/docs/API_INTEGRATION.md`,
/// `backend/src/api.py`, and `backend/src/response_models.py`.
class BackendApiClient {
  static const String _envBackendUrl = String.fromEnvironment('BACKEND_URL');

  String _baseUrl;
  bool _enableLiveNetwork;
  final ApiHttpExecutor? _httpExecutor;
  final ApiStatusHttpExecutor? _statusHttpExecutor;
  String? _authToken;
  BackendApiException? _lastError;
  bool _lastNetworkFailed = false;

  /// Resolves the appropriate FastAPI base URL for the host runtime platform.
  static String resolveDefaultBaseUrl() {
    if (_envBackendUrl.trim().isNotEmpty) {
      return _envBackendUrl.trim();
    }
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      return 'http://10.0.2.2:8000';
    }
    return 'http://127.0.0.1:8000';
  }

  /// Exact 6-feature ML bounds from `backend/src/ml/predict_crop.py` (`FEATURE_RANGES`).
  static const Map<String, List<double>> mlFeatureRanges = {
    'N': [0.0, 140.0],
    'P': [5.0, 145.0],
    'K': [5.0, 205.0],
    'temperature': [8.825675, 43.675493],
    'humidity': [14.258040, 99.981876],
    'ph': [3.504752, 9.935091],
  };

  BackendApiClient({
    String? baseUrl,
    bool enableLiveNetwork = false,
    ApiHttpExecutor? httpExecutor,
    ApiStatusHttpExecutor? statusHttpExecutor,
  })  : _baseUrl = (baseUrl ?? 'http://10.0.2.2:8000').trim(),
        _enableLiveNetwork = enableLiveNetwork,
        _httpExecutor = httpExecutor,
        _statusHttpExecutor = statusHttpExecutor;

  String get baseUrl => _baseUrl;
  bool get enableLiveNetwork => _enableLiveNetwork;
  bool get lastNetworkFailed => _lastNetworkFailed;

  /// Updates the active backend base URL and live-network flag at runtime.
  void configureConnection({
    String? baseUrl,
    bool? enableLiveNetwork,
  }) {
    if (baseUrl != null && baseUrl.trim().isNotEmpty) {
      _baseUrl = baseUrl.trim();
    }
    if (enableLiveNetwork != null) {
      _enableLiveNetwork = enableLiveNetwork;
    }
    _lastError = null;
    _lastNetworkFailed = false;
  }

  void setAuthToken(String? token) {
    _authToken = token;
  }

  void clearLastError() {
    _lastError = null;
    _lastNetworkFailed = false;
  }

  String? get authToken => _authToken;
  BackendApiException? get lastError => _lastError;

  /// Returns a farmer-friendly message for the last HTTP or transport failure.
  String? get readableErrorMessage {
    if (_lastError != null) {
      switch (_lastError!.statusCode) {
        case 401:
          return 'Session expired or invalid token (401). Please sign in again.';
        case 403:
          return 'Access denied (403): ${_lastError!.message}';
        case 404:
          return 'No soil readings available yet (404).';
        case 422:
          return 'Validation error (422): ${_lastError!.message}';
        case 502:
          return 'Weather service unavailable (502). Please retry later.';
        case 503:
          return 'Crop prediction service unavailable (503). Please retry later.';
        default:
          return _lastError!.message;
      }
    }
    if (_lastNetworkFailed) {
      return 'Unable to reach SmartSoil backend at $_baseUrl.';
    }
    return null;
  }

  Map<String, String> get headers => {
        'Content-Type': 'application/json',
        if (_authToken != null && _authToken!.isNotEmpty)
          'Authorization': 'Bearer $_authToken',
      };

  Future<String?> _performRequest(
    String method,
    String path, {
    Map<String, String>? queryParams,
    Map<String, dynamic>? body,
  }) async {
    if (!_enableLiveNetwork &&
        _httpExecutor == null &&
        _statusHttpExecutor == null) {
      _lastError = null;
      _lastNetworkFailed = false;
      return null;
    }
    final parsed = Uri.parse(_baseUrl);
    final uri = Uri(
      scheme: parsed.scheme,
      host: parsed.host,
      port: parsed.hasPort ? parsed.port : null,
      path: path,
      queryParameters: queryParams,
    );
    final encodedBody = body != null ? jsonEncode(body) : null;

    final statusExec = _statusHttpExecutor;
    if (statusExec != null) {
      final result = await statusExec(
        method: method,
        uri: uri,
        headers: headers,
        body: encodedBody,
      );
      _lastNetworkFailed = result == null;
      return _unwrapTransportResult(result);
    }

    final httpExec = _httpExecutor;
    if (httpExec != null) {
      _lastError = null;
      _lastNetworkFailed = false;
      return httpExec(
        method: method,
        uri: uri,
        headers: headers,
        body: encodedBody,
      );
    }

    final result = await executeHttpWithStatus(
      method: method,
      uri: uri,
      headers: headers,
      body: encodedBody,
    );
    _lastNetworkFailed = result == null;
    return _unwrapTransportResult(result);
  }

  String? _unwrapTransportResult(HttpTransportResult? result) {
    if (result == null) return null;
    if (result.isSuccess) {
      _lastError = null;
      return result.body;
    }
    dynamic detail;
    try {
      final decoded = jsonDecode(result.body);
      if (decoded is Map<String, dynamic>) {
        detail = decoded['detail'];
      }
    } catch (_) {
      detail = result.body;
    }
    _lastError = BackendApiException(
      statusCode: result.statusCode,
      message: BackendApiException.extractDetail(detail, result.statusCode),
    );
    return null;
  }

  Future<Map<String, dynamic>?> _performJsonMapRequest(
    String method,
    String path, {
    Map<String, String>? queryParams,
    Map<String, dynamic>? body,
  }) async {
    final raw = await _performRequest(
      method,
      path,
      queryParams: queryParams,
      body: body,
    );
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      return decoded is Map<String, dynamic> ? decoded : null;
    } catch (_) {
      return null;
    }
  }

  /// Validates and clamps the 6 inputs required by FastAPI `CropPredictionRequest`.
  Map<String, double> buildSixFeaturePayload(Map<String, double> soilFeatures) {
    double clampFeature(String key, double fallback) {
      final range = mlFeatureRanges[key]!;
      final raw = soilFeatures[key] ??
          (key == 'ph' ? soilFeatures['pH'] : null) ??
          fallback;
      return raw.clamp(range[0], range[1]).toDouble();
    }

    return {
      'N': clampFeature('N', 80.0),
      'P': clampFeature('P', 40.0),
      'K': clampFeature('K', 45.0),
      'temperature': clampFeature('temperature', 25.0),
      'humidity': clampFeature('humidity', 65.0),
      'ph': clampFeature('ph', 6.8),
    };
  }

  /// Queries `GET /health` on `backend/src/api.py`.
  Future<bool> checkHealth() async {
    final raw = await _performRequest('GET', '/health');
    if (raw == null) return false;
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      return decoded['status'] == 'ok';
    } catch (_) {
      return false;
    }
  }

  /// Queries `GET /api/weather/current` on `backend/src/api.py`.
  /// Falls back cleanly to Jaipur initial telemetry if the backend is offline.
  Future<WeatherForecastModel> fetchCurrentWeather({
    double latitude = 26.9124,
    double longitude = 75.7873,
  }) async {
    final raw = await _performRequest(
      'GET',
      '/api/weather/current',
      queryParams: {
        'latitude': latitude.toString(),
        'longitude': longitude.toString(),
      },
    );

    if (raw != null) {
      try {
        final decoded = jsonDecode(raw) as Map<String, dynamic>;
        return WeatherForecastModel.fromJson(decoded, isFromLiveApi: true);
      } catch (_) {
        // Fallback if malformed
      }
    }

    await Future.delayed(const Duration(milliseconds: 120));
    return WeatherForecastModel.initialDefault();
  }

  /// Queries `POST /api/crops/predict` using Chetan's exact 6-feature payload
  /// (`N`, `P`, `K`, `temperature`, `humidity`, `ph`).
  Future<Map<String, dynamic>> predictCropsSixFeatures({
    required String farmerId,
    required Map<String, double> soilFeatures,
  }) async {
    final payload = buildSixFeaturePayload(soilFeatures);
    final raw = await _performRequest(
      'POST',
      '/api/crops/predict',
      body: payload,
    );

    if (raw != null) {
      try {
        final decoded = jsonDecode(raw) as Map<String, dynamic>;
        if (decoded['recommendations'] is List) {
          return {
            'farmer_id': farmerId,
            'generated_at': DateTime.now().toUtc().toIso8601String(),
            'soil_parameters_used': payload,
            'source': 'live_fastapi_ml',
            'recommendations': decoded['recommendations'],
          };
        }
      } catch (_) {
        // Fall through to offline resilience payload
      }
    }

    return fetchCropRecommendationsFromCloud(
      farmerId: farmerId,
      soilFeatures: payload,
    );
  }

  /// Queries `GET /api/crops/predict/latest` combining Firebase soil telemetry & live weather.
  Future<Map<String, dynamic>?> fetchLatestCropPredictions({
    required String farmerId,
    double latitude = 26.9124,
    double longitude = 75.7873,
  }) async {
    final raw = await _performRequest(
      'GET',
      '/api/crops/predict/latest',
      queryParams: {
        'latitude': latitude.toString(),
        'longitude': longitude.toString(),
      },
    );

    if (raw == null) return null;
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      if (decoded['recommendations'] is List) {
        return {
          'farmer_id': farmerId,
          'generated_at': DateTime.now().toUtc().toIso8601String(),
          'source': 'live_fastapi_latest',
          'recommendations': decoded['recommendations'],
        };
      }
    } catch (_) {
      return null;
    }
    return null;
  }

  /// Queries `POST /api/farmer/profile/initialize` using Bearer Firebase ID token.
  Future<FarmerProfileModel?> initializeFarmerProfile() async {
    final decoded =
        await _performJsonMapRequest('POST', '/api/farmer/profile/initialize');
    if (decoded == null) return null;
    return FarmerProfileModel.fromJson(decoded);
  }

  /// Queries `GET /api/farmer/profile` using Bearer Firebase ID token.
  Future<FarmerProfileModel?> fetchFarmerProfile() async {
    final decoded = await _performJsonMapRequest('GET', '/api/farmer/profile');
    if (decoded == null) return null;
    return FarmerProfileModel.fromJson(decoded);
  }

  /// Queries `GET /api/soil/latest` for the authenticated farmer's latest telemetry.
  Future<CloudSoilRecordModel?> fetchLatestSoilReading() async {
    final decoded = await _performJsonMapRequest('GET', '/api/soil/latest');
    if (decoded == null) return null;
    return CloudSoilRecordModel.fromFirestore(
      decoded,
      decoded['id']?.toString() ?? 'latest',
    );
  }

  /// Queries `GET /api/soil/history` returning newest-to-oldest soil readings.
  Future<List<CloudSoilRecordModel>> fetchSoilHistory({int limit = 20}) async {
    final decoded = await _performJsonMapRequest('GET', '/api/soil/history');
    if (decoded == null) return const [];
    final rawReadings = decoded['readings'];
    if (rawReadings is! List) return const [];
    return rawReadings
        .whereType<Map<String, dynamic>>()
        .take(limit)
        .map(
          (item) => CloudSoilRecordModel.fromFirestore(
            item,
            item['id']?.toString() ?? 'hist_item',
          ),
        )
        .toList();
  }

  /// Queries `GET /api/dashboard` combining farmer, soil, weather, and crops.
  /// Handles nullable `soil`, `weather`, and `crops` per API_INTEGRATION.md.
  Future<DashboardPayloadModel?> fetchFarmerDashboard({
    double latitude = 26.9124,
    double longitude = 75.7873,
  }) async {
    final decoded = await _performJsonMapRequest(
      'GET',
      '/api/dashboard',
      queryParams: {
        'latitude': latitude.toString(),
        'longitude': longitude.toString(),
      },
    );
    if (decoded == null) return null;
    return DashboardPayloadModel.fromJson(decoded);
  }

  /// Pairs an ESP32 node with the authenticated farmer via `POST /api/devices/pair`.
  Future<PairedDeviceModel?> pairDevice({
    required String deviceId,
    required String pairingCode,
  }) async {
    final decoded = await _performJsonMapRequest(
      'POST',
      '/api/devices/pair',
      body: {
        'device_id': deviceId.trim(),
        'pairing_code': pairingCode.trim(),
      },
    );
    if (decoded == null) return null;
    return PairedDeviceModel.fromJson(decoded);
  }

  /// Lists paired devices owned by the authenticated farmer via `GET /api/devices`.
  Future<List<PairedDeviceModel>> fetchFarmerDevices() async {
    final decoded = await _performJsonMapRequest('GET', '/api/devices');
    if (decoded == null) return const [];
    final rawDevices = decoded['devices'];
    if (rawDevices is! List) return const [];
    return rawDevices
        .whereType<Map<String, dynamic>>()
        .map(PairedDeviceModel.fromJson)
        .toList();
  }

  /// Checks device ownership via `GET /api/devices/{device_id}/ownership`.
  Future<DeviceOwnershipStatus?> verifyDeviceOwnership(String deviceId) async {
    final encodedId = Uri.encodeComponent(deviceId.trim());
    final decoded = await _performJsonMapRequest(
      'GET',
      '/api/devices/$encodedId/ownership',
    );
    if (decoded == null) return null;
    return DeviceOwnershipStatus.fromJson(decoded);
  }

  /// Queries multi-agent Soil Analyst & Weather Planner outputs (`GET /api/ai/agents`).
  /// Returns null cleanly when unavailable so client advisory fallback executes.
  Future<Map<String, dynamic>?> fetchMultiAgentInsightsMap({
    double latitude = 26.9124,
    double longitude = 75.7873,
  }) async {
    return _performJsonMapRequest(
      'GET',
      '/api/ai/agents',
      queryParams: {
        'latitude': latitude.toString(),
        'longitude': longitude.toString(),
      },
    );
  }

  /// Sends live soil & weather context to `POST /api/ai/agents`, falling back
  /// to `GET /api/ai/agents` when only GET endpoint is enabled.
  Future<Map<String, dynamic>?> requestMultiAgentInsights(
    Map<String, dynamic> contextPayload, {
    double latitude = 26.9124,
    double longitude = 75.7873,
  }) async {
    final postResult = await _performJsonMapRequest(
      'POST',
      '/api/ai/agents',
      queryParams: {
        'latitude': latitude.toString(),
        'longitude': longitude.toString(),
      },
      body: contextPayload,
    );
    if (postResult != null) return postResult;
    return fetchMultiAgentInsightsMap(
      latitude: latitude,
      longitude: longitude,
    );
  }

  /// Fetches the latest soil record from FastAPI (`GET /api/soil/latest`) when
  /// reachable, falling back seamlessly to offline resilience data.
  Future<Map<String, dynamic>?> fetchLatestReadingFromCloud({
    required String farmerId,
    required String deviceId,
  }) async {
    final liveMap = await _performJsonMapRequest('GET', '/api/soil/latest');
    if (liveMap != null && liveMap['pH'] != null) {
      return liveMap;
    }
    if (_lastError != null || _lastNetworkFailed) {
      return null;
    }
    await Future.delayed(const Duration(milliseconds: 150));
    return {
      'id': 'doc_${DateTime.now().millisecondsSinceEpoch}',
      'farmer_id': farmerId,
      'device_id': deviceId,
      'timestamp': DateTime.now().toUtc().toIso8601String(),
      'pH': 6.8,
      'moisture': 58.5,
      'N': 88.0,
      'P': 36.5,
      'K': 175.0,
      'temperature': 25.2,
      'humidity': 64.0,
      'is_simulated': true,
    };
  }

  /// Simulates posting a validated telemetry record to Chetan's `save_soil_reading()`.
  Future<String> postSoilReadingToCloud(CloudSoilRecordModel record) async {
    await Future.delayed(const Duration(milliseconds: 150));
    final payload = {
      'farmer_id': record.farmerId,
      'device_id': record.deviceId,
      'timestamp': record.timestamp.toIso8601String(),
      'pH': record.reading.ph,
      'moisture': record.reading.moisture,
      'N': record.reading.nitrogen,
      'P': record.reading.phosphorus,
      'K': record.reading.potassium,
      'temperature': record.reading.temperature,
    };
    return 'doc_${DateTime.now().millisecondsSinceEpoch}_${payload["farmer_id"]}';
  }

  /// Fetches historical soil readings from FastAPI (`GET /api/soil/history`)
  /// when live, falling back cleanly to offline cached history.
  Future<List<Map<String, dynamic>>> fetchFarmerHistoricalReadingsFromCloud({
    required String farmerId,
    int limit = 10,
  }) async {
    final liveHistory = await _performJsonMapRequest('GET', '/api/soil/history');
    if (liveHistory != null && liveHistory['readings'] is List) {
      final list = (liveHistory['readings'] as List)
          .whereType<Map<String, dynamic>>()
          .take(limit)
          .toList();
      return list;
    }
    if (_lastError != null || _lastNetworkFailed) {
      return const [];
    }
    await Future.delayed(const Duration(milliseconds: 150));
    final now = DateTime.now().toUtc();
    return [
      {
        'id': 'hist_${farmerId}_01',
        'farmer_id': farmerId,
        'device_id': 'ESP32_AI12_NODE_01',
        'timestamp': now.subtract(const Duration(hours: 1)).toIso8601String(),
        'pH': 6.8,
        'moisture': 58.0,
        'N': 85.0,
        'P': 38.0,
        'K': 180.0,
        'temperature': 25.5,
        'humidity': 64.0,
      },
      {
        'id': 'hist_${farmerId}_02',
        'farmer_id': farmerId,
        'device_id': 'ESP32_AI12_NODE_01',
        'timestamp': now.subtract(const Duration(hours: 6)).toIso8601String(),
        'pH': 6.7,
        'moisture': 54.0,
        'N': 82.0,
        'P': 37.0,
        'K': 178.0,
        'temperature': 26.2,
        'humidity': 62.0,
      },
      {
        'id': 'hist_${farmerId}_03',
        'farmer_id': farmerId,
        'device_id': 'ESP32_AI12_NODE_01',
        'timestamp': now.subtract(const Duration(hours: 12)).toIso8601String(),
        'pH': 6.9,
        'moisture': 61.0,
        'N': 87.0,
        'P': 39.0,
        'K': 182.0,
        'temperature': 24.8,
        'humidity': 66.0,
      },
    ].take(limit).toList();
  }

  /// Simulates calling the backend crop recommendation inference API (`POST /api/crops/predict`).
  Future<Map<String, dynamic>> fetchCropRecommendationsFromCloud({
    required String farmerId,
    required Map<String, double> soilFeatures,
  }) async {
    await Future.delayed(const Duration(milliseconds: 400));
    final n = soilFeatures['N'] ?? 80.0;
    final ph = soilFeatures['pH'] ?? soilFeatures['ph'] ?? 6.8;

    return {
      'farmer_id': farmerId,
      'generated_at': DateTime.now().toUtc().toIso8601String(),
      'soil_parameters_used': soilFeatures,
      'recommendations': [
        {
          'crop_name': ph >= 6.5 && n >= 70 ? 'Wheat' : 'Rice',
          'suitability_score': 0.94,
          'season': 'Rabi',
          'confidence_level': 'High',
          'agronomic_highlights': [
            'Optimal soil pH balance for root nutrition.',
            'Balanced NPK ratio supports vigorous tillering.',
          ],
        },
        {
          'crop_name': 'Maize',
          'suitability_score': 0.86,
          'season': 'Kharif',
          'confidence_level': 'High',
          'agronomic_highlights': [
            'Good nitrogen buffer in current field profile.',
          ],
        },
        {
          'crop_name': 'Chickpea',
          'suitability_score': 0.78,
          'season': 'Rabi',
          'confidence_level': 'Moderate',
          'agronomic_highlights': [
            'Leguminous crop suitable for soil nitrogen fixation.',
          ],
        },
      ],
    };
  }
}
