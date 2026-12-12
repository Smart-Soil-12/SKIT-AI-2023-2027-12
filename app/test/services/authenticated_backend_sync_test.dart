import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_soil/data/repositories/soil_telemetry_repository.dart';
import 'package:smart_soil/data/services/backend_api_client.dart';
import 'package:smart_soil/data/services/http_transport.dart';

void main() {
  group('Sprint 7 Week 2: Authenticated FastAPI Contracts & Device Pairing', () {
    test('Authenticates requests with Bearer token across profile, soil & dashboard', () async {
      final recordedHeaders = <String, Map<String, String>>{};
      final client = BackendApiClient(
        enableLiveNetwork: true,
        statusHttpExecutor: ({
          required String method,
          required Uri uri,
          Map<String, String>? headers,
          String? body,
          Duration timeout = const Duration(seconds: 4),
        }) async {
          recordedHeaders['$method ${uri.path}'] = headers ?? {};

          if (uri.path == '/api/farmer/profile/initialize' ||
              uri.path == '/api/farmer/profile') {
            return HttpTransportResult(
              statusCode: 200,
              body: jsonEncode({
                'uid': 'SAMPLE_FIREBASE_UID',
                'farmer_id': 'F_SAMPLE_001',
                'email': 'farmer@example.com',
              }),
            );
          }

          if (uri.path == '/api/soil/latest') {
            return HttpTransportResult(
              statusCode: 200,
              body: jsonEncode({
                'id': 'SAMPLE_READING_001',
                'farmer_id': 'F_SAMPLE_001',
                'device_id': 'ESP32_SAMPLE_001',
                'timestamp': '2026-12-10T07:00:00Z',
                'pH': 6.9,
                'moisture': 56.0,
                'N': 82.0,
                'P': 44.0,
                'K': 72.0,
                'temperature': 28.0,
              }),
            );
          }

          if (uri.path == '/api/soil/history') {
            return HttpTransportResult(
              statusCode: 200,
              body: jsonEncode({
                'total_readings': 2,
                'readings': [
                  {
                    'id': 'SAMPLE_READING_001',
                    'farmer_id': 'F_SAMPLE_001',
                    'device_id': 'ESP32_SAMPLE_001',
                    'timestamp': '2026-12-10T07:00:00Z',
                    'pH': 6.9,
                    'moisture': 56.0,
                    'N': 82.0,
                    'P': 44.0,
                    'K': 72.0,
                    'temperature': 28.0,
                  },
                  {
                    'id': 'SAMPLE_READING_002',
                    'farmer_id': 'F_SAMPLE_001',
                    'device_id': 'ESP32_SAMPLE_001',
                    'timestamp': '2026-12-10T06:00:00Z',
                    'pH': 6.7,
                    'moisture': 52.0,
                    'N': 75.0,
                    'P': 42.0,
                    'K': 65.0,
                    'temperature': 27.0,
                  },
                ],
              }),
            );
          }

          if (uri.path == '/api/dashboard') {
            return HttpTransportResult(
              statusCode: 200,
              body: jsonEncode({
                'farmer': {
                  'uid': 'SAMPLE_FIREBASE_UID',
                  'farmer_id': 'F_SAMPLE_001',
                  'email': 'farmer@example.com',
                },
                'soil': null,
                'weather': null,
                'crops': null,
              }),
            );
          }

          return null;
        },
      );

      client.setAuthToken('FIREBASE_TEST_JWT');

      final profile = await client.initializeFarmerProfile();
      expect(profile, isNotNull);
      expect(profile!.farmerId, 'F_SAMPLE_001');
      expect(
        recordedHeaders['POST /api/farmer/profile/initialize']?['Authorization'],
        'Bearer FIREBASE_TEST_JWT',
      );

      final fetchedProfile = await client.fetchFarmerProfile();
      expect(fetchedProfile?.uid, 'SAMPLE_FIREBASE_UID');

      final latestSoil = await client.fetchLatestSoilReading();
      expect(latestSoil, isNotNull);
      expect(latestSoil!.reading.ph, 6.9);
      expect(latestSoil.deviceId, 'ESP32_SAMPLE_001');

      final history = await client.fetchSoilHistory();
      expect(history.length, 2);
      expect(history.first.id, 'SAMPLE_READING_001');

      // Partial dashboard with nullable soil/weather/crops must not crash
      final dashboard = await client.fetchFarmerDashboard();
      expect(dashboard, isNotNull);
      expect(dashboard!.farmer.farmerId, 'F_SAMPLE_001');
      expect(dashboard.hasCompleteTelemetry, isFalse);
      expect(dashboard.soil, isNull);
      expect(dashboard.weather, isNull);
      expect(dashboard.crops, isNull);

      // SoilTelemetryRepository integrates live /api/soil/latest cleanly
      final repo = SoilTelemetryRepository(apiClient: client);
      final synced = await repo.getLatestReading(
        farmerId: 'F_SAMPLE_001',
        deviceId: 'ESP32_SAMPLE_001',
      );
      expect(synced?.reading.nitrogen, 82.0);
      repo.dispose();
    });

    test('Handles /api/devices/pair, /api/devices, and ownership verification', () async {
      final client = BackendApiClient(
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
            expect(decoded['device_id'], 'ESP32_SAMPLE_001');
            expect(decoded['pairing_code'], 'PAIR-9981');
            return HttpTransportResult(
              statusCode: 200,
              body: jsonEncode({
                'device_id': 'ESP32_SAMPLE_001',
                'owner_uid': 'SAMPLE_FIREBASE_UID',
                'farmer_id': 'F_SAMPLE_001',
                'status': 'paired',
              }),
            );
          }

          if (method == 'GET' && uri.path == '/api/devices') {
            return HttpTransportResult(
              statusCode: 200,
              body: jsonEncode({
                'total_devices': 1,
                'devices': [
                  {
                    'device_id': 'ESP32_SAMPLE_001',
                    'owner_uid': 'SAMPLE_FIREBASE_UID',
                    'farmer_id': 'F_SAMPLE_001',
                    'status': 'paired',
                    'created_at': '2026-12-10T06:00:00Z',
                    'paired_at': '2026-12-10T06:05:00Z',
                  }
                ],
              }),
            );
          }

          if (method == 'GET' &&
              uri.path == '/api/devices/ESP32_SAMPLE_001/ownership') {
            return HttpTransportResult(
              statusCode: 200,
              body: jsonEncode({
                'device_id': 'ESP32_SAMPLE_001',
                'is_owner': true,
              }),
            );
          }
          return null;
        },
      )..setAuthToken('TOKEN');

      final paired = await client.pairDevice(
        deviceId: 'ESP32_SAMPLE_001',
        pairingCode: 'PAIR-9981',
      );
      expect(paired, isNotNull);
      expect(paired!.isPaired, isTrue);

      final devices = await client.fetchFarmerDevices();
      expect(devices.length, 1);
      expect(devices.first.pairedAt, isNotNull);

      final ownership = await client.verifyDeviceOwnership('ESP32_SAMPLE_001');
      expect(ownership?.isOwner, isTrue);
    });

    test('Parses FastAPI ErrorResponse string and Pydantic list formats (401/404/422/503)', () async {
      int mockStatus = 401;
      String mockBody = jsonEncode({'detail': 'Invalid or expired authentication token.'});

      final client = BackendApiClient(
        enableLiveNetwork: true,
        statusHttpExecutor: ({
          required String method,
          required Uri uri,
          Map<String, String>? headers,
          String? body,
          Duration timeout = const Duration(seconds: 4),
        }) async {
          return HttpTransportResult(statusCode: mockStatus, body: mockBody);
        },
      );

      expect(await client.fetchFarmerProfile(), isNull);
      expect(client.lastError?.isAuthExpired, isTrue);
      expect(
        client.lastError?.message,
        'Invalid or expired authentication token.',
      );

      mockStatus = 422;
      mockBody = jsonEncode({
        'detail': [
          {
            'type': 'missing',
            'loc': ['body', 'N'],
            'msg': 'Field required',
          }
        ],
      });
      await client.checkHealth();
      expect(client.lastError?.isValidationError, isTrue);
      expect(client.lastError?.message, 'body.N: Field required');

      mockStatus = 503;
      mockBody = jsonEncode({'detail': 'Crop prediction model unavailable.'});
      await client.fetchFarmerProfile();
      expect(client.lastError?.isServiceUnavailable, isTrue);
    });
  });
}
