import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_soil/core/state/smart_soil_scope.dart';
import 'package:smart_soil/data/repositories/auth_repository.dart';
import 'package:smart_soil/data/services/backend_api_client.dart';
import 'package:smart_soil/data/services/firebase_rest_auth_service.dart';
import 'package:smart_soil/data/services/http_transport.dart';
import 'package:smart_soil/ui/auth/views/auth_gate_screen.dart';
import 'package:smart_soil/ui/core/backend_status_banner.dart';
import 'package:smart_soil/ui/main_navigation_scaffold.dart';

void main() {
  group('Firebase REST Auth & Multi-Tenant Live Backend Session Tests', () {
    test('FirebaseRestAuthService signs up, signs in, verifies, refreshes, and maps errors', () async {
      final calls = <String>[];
      final authService = FirebaseRestAuthService(
        apiKey: 'TEST_FIREBASE_KEY',
        statusHttpExecutor: ({
          required String method,
          required Uri uri,
          Map<String, String>? headers,
          String? body,
          Duration timeout = const Duration(seconds: 4),
        }) async {
          calls.add('${uri.host}${uri.path}');
          final req = body != null ? jsonDecode(body) as Map<String, dynamic> : {};

          if (uri.path.endsWith('accounts:signUp')) {
            if (req['email'] == 'exists@farm.in') {
              return HttpTransportResult(
                statusCode: 400,
                body: jsonEncode({
                  'error': {'message': 'EMAIL_EXISTS'}
                }),
              );
            }
            return HttpTransportResult(
              statusCode: 200,
              body: jsonEncode({
                'localId': 'uid_farmer_a',
                'email': req['email'],
                'idToken': 'fb_id_token_a1',
                'refreshToken': 'fb_refresh_a',
                'expiresIn': '3600',
              }),
            );
          }

          if (uri.path.endsWith('accounts:signInWithPassword')) {
            return HttpTransportResult(
              statusCode: 200,
              body: jsonEncode({
                'localId': 'uid_farmer_a',
                'email': req['email'],
                'idToken': 'fb_id_token_login',
                'refreshToken': 'fb_refresh_a',
                'expiresIn': '3600',
              }),
            );
          }

          if (uri.path.endsWith('accounts:lookup')) {
            return HttpTransportResult(
              statusCode: 200,
              body: jsonEncode({
                'users': [
                  {'localId': 'uid_farmer_a'}
                ]
              }),
            );
          }

          if (uri.path.endsWith('/v1/token')) {
            return HttpTransportResult(
              statusCode: 200,
              body: jsonEncode({
                'id_token': 'fb_id_token_refreshed',
                'refresh_token': 'fb_refresh_a2',
                'expires_in': '3600',
              }),
            );
          }

          return null;
        },
      );

      final regUser = await authService.registerWithEmailPassword(
        'farmerA@farm.in',
        'Secret123',
      );
      expect(regUser.uid, 'uid_farmer_a');
      expect(regUser.idToken, 'fb_id_token_a1');
      expect(regUser.refreshToken, 'fb_refresh_a');

      expect(await authService.verifyToken('fb_id_token_a1'), isTrue);

      final refreshed = await authService.refreshIdToken();
      expect(refreshed?.idToken, 'fb_id_token_refreshed');

      await expectLater(
        () => authService.registerWithEmailPassword('exists@farm.in', 'Secret123'),
        throwsA(predicate((e) => e.toString().contains('already exists'))),
      );

      final signedIn = await authService.signInWithEmailPassword(
        'farmerA@farm.in',
        'Secret123',
      );
      expect(signedIn.idToken, 'fb_id_token_login');
      authService.dispose();
    });

    testWidgets('AuthGateScreen initializes farmer profile, switches between two farmers, handles 401 refresh & logout', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      bool simulate401Once = true;
      final apiLog = <String>[];

      final firebaseAuth = FirebaseRestAuthService(
        apiKey: 'TEST_FIREBASE_KEY',
        statusHttpExecutor: ({
          required String method,
          required Uri uri,
          Map<String, String>? headers,
          String? body,
          Duration timeout = const Duration(seconds: 4),
        }) async {
          final req = body != null ? jsonDecode(body) as Map<String, dynamic> : {};
          if (uri.path.endsWith('accounts:signInWithPassword')) {
            final email = req['email']?.toString() ?? '';
            final isFarmerA = email.contains('farmera');
            return HttpTransportResult(
              statusCode: 200,
              body: jsonEncode({
                'localId': isFarmerA ? 'uid_A' : 'uid_B',
                'email': email,
                'idToken': isFarmerA ? 'token_A_old' : 'token_B',
                'refreshToken': isFarmerA ? 'ref_A' : 'ref_B',
                'expiresIn': '3600',
              }),
            );
          }
          if (uri.path.endsWith('/v1/token')) {
            return HttpTransportResult(
              statusCode: 200,
              body: jsonEncode({
                'id_token': 'token_A_fresh',
                'refresh_token': 'ref_A2',
                'expires_in': '3600',
              }),
            );
          }
          return null;
        },
      );

      final apiClient = BackendApiClient(
        enableLiveNetwork: true,
        statusHttpExecutor: ({
          required String method,
          required Uri uri,
          Map<String, String>? headers,
          String? body,
          Duration timeout = const Duration(seconds: 4),
        }) async {
          final authHeader = headers?['Authorization'] ?? '';
          apiLog.add('$method ${uri.path} [$authHeader]');

          if (uri.path == '/health') {
            return HttpTransportResult(
              statusCode: 200,
              body: jsonEncode({'status': 'ok', 'service': 'SmartSoil AI API'}),
            );
          }

          // Simulate expired token on first Farmer A profile initialize to test 401 refresh
          if (uri.path == '/api/farmer/profile/initialize' &&
              authHeader == 'Bearer token_A_old' &&
              simulate401Once) {
            simulate401Once = false;
            return HttpTransportResult(
              statusCode: 401,
              body: jsonEncode({'detail': 'Token expired'}),
            );
          }

          final isFarmerA = authHeader.contains('token_A');
          final farmerId = isFarmerA ? 'F_CLOUD_A01' : 'F_CLOUD_B02';
          final uid = isFarmerA ? 'uid_A' : 'uid_B';
          final email = isFarmerA ? 'farmera@farm.in' : 'farmerb@farm.in';

          if (uri.path == '/api/farmer/profile/initialize' ||
              uri.path == '/api/farmer/profile') {
            return HttpTransportResult(
              statusCode: 200,
              body: jsonEncode({
                'uid': uid,
                'farmer_id': farmerId,
                'email': email,
              }),
            );
          }

          if (uri.path == '/api/devices') {
            return HttpTransportResult(
              statusCode: 200,
              body: jsonEncode({
                'total_devices': isFarmerA ? 1 : 0,
                'devices': isFarmerA
                    ? [
                        {
                          'device_id': 'ESP32_FIELD_A',
                          'owner_uid': 'uid_A',
                          'farmer_id': 'F_CLOUD_A01',
                          'status': 'paired',
                        }
                      ]
                    : [],
              }),
            );
          }

          if (uri.path == '/api/dashboard') {
            if (!isFarmerA) {
              return HttpTransportResult(
                statusCode: 200,
                body: jsonEncode({
                  'farmer': {'uid': uid, 'farmer_id': farmerId, 'email': email},
                  'soil': null,
                  'weather': null,
                  'crops': null,
                }),
              );
            }
            return HttpTransportResult(
              statusCode: 200,
              body: jsonEncode({
                'farmer': {'uid': uid, 'farmer_id': farmerId, 'email': email},
                'soil': {
                  'id': 'soil_A_01',
                  'farmer_id': farmerId,
                  'device_id': 'ESP32_FIELD_A',
                  'timestamp': '2026-12-25T10:00:00Z',
                  'pH': 6.7,
                  'moisture': 60.0,
                  'N': 90.0,
                  'P': 44.0,
                  'K': 170.0,
                  'temperature': 24.0,
                },
                'weather': {
                  'temperature': 24.5,
                  'humidity': 58.0,
                  'rainfall': 10.2,
                  'rainfall_period': '16-day forecast (mm)',
                  'time': '2026-12-25',
                },
                'crops': {
                  'recommendations': [
                    {'crop': 'wheat', 'confidence': 89.0},
                    {'crop': 'maize', 'confidence': 8.0},
                    {'crop': 'chickpea', 'confidence': 3.0},
                  ],
                },
              }),
            );
          }

          if (uri.path == '/api/soil/history') {
            return HttpTransportResult(
              statusCode: 200,
              body: jsonEncode({'total_readings': 0, 'readings': []}),
            );
          }

          return null;
        },
      );

      final authRepo = AuthRepository(authService: firebaseAuth);
      addTearDown(() {
        authRepo.dispose();
        firebaseAuth.dispose();
      });

      await tester.pumpWidget(
        SmartSoilAppState(
          apiClientOverride: apiClient,
          authRepositoryOverride: authRepo,
          initialLiveNetwork: true,
          child: const MaterialApp(
            home: AuthGateScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Initially renders AuthGateScreen login view
      expect(find.byType(AuthGateScreen), findsOneWidget);
      expect(find.byType(MainNavigationScaffold), findsNothing);

      // Sign in as Farmer A
      await tester.enterText(find.widgetWithText(TextField, 'Email'), 'farmerA@farm.in');
      await tester.enterText(find.widgetWithText(TextField, 'Password'), 'Password123');
      await tester.tap(find.widgetWithText(FilledButton, 'Sign In'));
      await tester.pumpAndSettle();

      // Routed to MainNavigationScaffold with backend-assigned farmer_id
      expect(find.byType(MainNavigationScaffold), findsOneWidget);
      expect(find.textContaining('F_CLOUD_A01'), findsOneWidget);
      expect(find.textContaining('Wheat', skipOffstage: false), findsAtLeastNWidgets(1));
      expect(apiLog, contains('POST /api/farmer/profile/initialize [Bearer token_A_fresh]'));

      final scopeA = SmartSoilScope.of(tester.element(find.byType(MainNavigationScaffold)));
      expect(scopeA.activeFarmerId, 'F_CLOUD_A01');
      expect(scopeA.pairedDevices.map((d) => d.deviceId), ['ESP32_FIELD_A']);

      // Sign out and sign in as Farmer B to verify isolation + nullable dashboard handling
      await scopeA.onLogout();
      await tester.pumpAndSettle();
      expect(find.byType(MainNavigationScaffold), findsNothing);

      await tester.enterText(find.widgetWithText(TextField, 'Email'), 'farmerB@farm.in');
      await tester.enterText(find.widgetWithText(TextField, 'Password'), 'Password123');
      await tester.tap(find.widgetWithText(FilledButton, 'Sign In'));
      await tester.pumpAndSettle();

      expect(find.textContaining('F_CLOUD_B02'), findsOneWidget);
      expect(find.byType(BackendStatusBanner), findsOneWidget);
      expect(find.textContaining('No soil readings uploaded yet'), findsOneWidget);
    });
  });
}
