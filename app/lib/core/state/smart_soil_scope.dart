import 'dart:async';
import 'package:flutter/material.dart';
import '../localization/language_provider.dart';
import '../services/hardware_bridge_service.dart';
import '../services/ml_engine_service.dart';
import '../../domain/models/auth_state.dart';
import '../../data/models/backend_models.dart';
import '../../data/repositories/auth_repository.dart';
import '../../data/repositories/soil_telemetry_repository.dart';
import '../../data/repositories/crop_recommendation_repository.dart';
import '../../data/services/auth_service.dart';
import '../../data/services/backend_api_client.dart';
import '../../data/services/firebase_rest_auth_service.dart';
import '../../domain/models/farmer_user.dart';
import '../../ui/dashboard/view_models/crop_recommendation_view_model.dart';
import '../../ui/dashboard/view_models/dashboard_view_model.dart';
import '../../ui/home/view_models/weather_view_model.dart';
import '../../ui/scan/view_models/scan_view_model.dart';
import '../../ui/yield/view_models/yield_view_model.dart';
import '../../ui/ai_chat/view_models/ai_chat_view_model.dart';

/// Switchable auth facade allowing runtime switching between real Firebase
/// Identity Toolkit REST authentication and offline development demo mode.
class AdaptiveAuthService implements AuthService {
  final MockAuthService _mockService = MockAuthService();
  final FirebaseRestAuthService _firebaseService;
  final StreamController<FarmerUser?> _controller =
      StreamController<FarmerUser?>.broadcast();

  bool _preferFirebase;
  FarmerUser? _currentUser;

  AdaptiveAuthService({
    String initialFirebaseApiKey = '',
  })  : _preferFirebase = initialFirebaseApiKey.trim().isNotEmpty,
        _firebaseService = FirebaseRestAuthService(
          apiKey: initialFirebaseApiKey.trim(),
        ) {
    _mockService.authStateChanges.listen((u) {
      if (!usingFirebase) {
        _currentUser = u;
        _controller.add(u);
      }
    });
    _firebaseService.authStateChanges.listen((u) {
      if (usingFirebase) {
        _currentUser = u;
        _controller.add(u);
      }
    });
  }

  bool get usingFirebase => _preferFirebase && _firebaseService.isConfigured;
  String get firebaseApiKey => _firebaseService.apiKey;

  void configureFirebase({String? apiKey, bool? useFirebase}) {
    if (apiKey != null) {
      _firebaseService.updateApiKey(apiKey);
      if (apiKey.trim().isNotEmpty && useFirebase == null) {
        _preferFirebase = true;
      } else if (apiKey.trim().isEmpty && useFirebase == null) {
        _preferFirebase = false;
      }
    }
    if (useFirebase != null) {
      _preferFirebase = useFirebase;
    }
  }

  @override
  FarmerUser? get currentUser => _currentUser;

  @override
  Stream<FarmerUser?> get authStateChanges => _controller.stream;

  @override
  Future<FarmerUser> signInWithEmailPassword(String email, String password) async {
    final user = usingFirebase
        ? await _firebaseService.signInWithEmailPassword(email, password)
        : await _mockService.signInWithEmailPassword(email, password);
    _currentUser = user;
    _controller.add(user);
    return user;
  }

  @override
  Future<FarmerUser> registerWithEmailPassword(
    String email,
    String password, {
    String? displayName,
    String? phoneNumber,
  }) async {
    final user = usingFirebase
        ? await _firebaseService.registerWithEmailPassword(
            email,
            password,
            displayName: displayName,
            phoneNumber: phoneNumber,
          )
        : await _mockService.registerWithEmailPassword(
            email,
            password,
            displayName: displayName,
            phoneNumber: phoneNumber,
          );
    _currentUser = user;
    _controller.add(user);
    return user;
  }

  @override
  Future<bool> verifyToken(String idToken) {
    return usingFirebase
        ? _firebaseService.verifyToken(idToken)
        : _mockService.verifyToken(idToken);
  }

  @override
  Future<FarmerUser?> refreshIdToken() async {
    final user = usingFirebase
        ? await _firebaseService.refreshIdToken()
        : await _mockService.refreshIdToken();
    _currentUser = user;
    _controller.add(user);
    return user;
  }

  @override
  Future<void> signOut() async {
    await _firebaseService.signOut();
    await _mockService.signOut();
    _currentUser = null;
    _controller.add(null);
  }

  void dispose() {
    _firebaseService.dispose();
    _mockService.dispose();
    _controller.close();
  }
}

/// Top-level state container providing reactivity, Firebase authentication,
/// FastAPI session lifecycle, and cross-team service injection.
class SmartSoilAppState extends StatefulWidget {
  final Widget child;
  final BackendApiClient? apiClientOverride;
  final AuthRepository? authRepositoryOverride;
  final bool initialLiveNetwork;

  const SmartSoilAppState({
    super.key,
    required this.child,
    this.apiClientOverride,
    this.authRepositoryOverride,
    this.initialLiveNetwork = false,
  });

  @override
  State<SmartSoilAppState> createState() => _SmartSoilAppStateState();
}

class _SmartSoilAppStateState extends State<SmartSoilAppState> {
  static const String _envFirebaseApiKey =
      String.fromEnvironment('FIREBASE_WEB_API_KEY');

  late final LanguageProvider language;
  late final BackendApiClient backendClient;
  late final AdaptiveAuthService? _adaptiveAuth;
  late final AuthRepository authRepo;
  late final SoilTelemetryRepository telemetryRepo;
  late final CropRecommendationRepository cropRepo;
  late final HardwareBridgeService hardwareBridge;
  late final MLEngineService mlEngine;

  late final DashboardViewModel dashboard;
  late final CropRecommendationViewModel cropVm;
  late final WeatherViewModel weather;
  late final ScanViewModel scan;
  late final YieldViewModel yieldVm;
  late final AiChatViewModel chat;

  StreamSubscription<AuthState>? _authSub;
  FarmerProfileModel? _farmerProfile;
  List<PairedDeviceModel> _pairedDevices = const [];
  DeviceOwnershipStatus? _activeOwnership;
  String? _sessionError;
  bool _inOfflineDemoMode = false;
  bool _isSyncingSession = false;

  @override
  void initState() {
    super.initState();
    language = LanguageProvider()..addListener(_onStateChanged);
    backendClient = widget.apiClientOverride ??
        BackendApiClient(
          baseUrl: BackendApiClient.resolveDefaultBaseUrl(),
          enableLiveNetwork: widget.initialLiveNetwork,
        );

    if (widget.authRepositoryOverride != null) {
      _adaptiveAuth = null;
      authRepo = widget.authRepositoryOverride!;
    } else {
      final adaptive = AdaptiveAuthService(
        initialFirebaseApiKey: _envFirebaseApiKey,
      );
      _adaptiveAuth = adaptive;
      authRepo = AuthRepository(authService: adaptive);
    }

    telemetryRepo = SoilTelemetryRepository(apiClient: backendClient);
    cropRepo = CropRecommendationRepository(
      telemetryRepository: telemetryRepo,
      apiClient: backendClient,
    );
    hardwareBridge = HardwareBridgeService();
    mlEngine = MLEngineService();

    dashboard = DashboardViewModel(
      telemetryRepo: telemetryRepo,
      hardwareBridge: hardwareBridge,
    )..addListener(_onStateChanged);
    cropVm = CropRecommendationViewModel(repository: cropRepo)
      ..addListener(_onStateChanged);
    weather = WeatherViewModel(apiClient: backendClient)
      ..addListener(_onStateChanged);
    scan = ScanViewModel()..addListener(_onStateChanged);
    yieldVm = YieldViewModel()..addListener(_onStateChanged);
    chat = AiChatViewModel(apiClient: backendClient)..addListener(_onStateChanged);

    _authSub = authRepo.authStateStream.listen((_) => _onStateChanged());
  }

  void _onStateChanged() {
    if (mounted) setState(() {});
  }

  bool get isAuthenticated =>
      authRepo.currentState.status == AuthStatus.authenticated;

  bool get isUsingFirebaseAuth => _adaptiveAuth?.usingFirebase ?? true;

  bool get isLiveBackendMode =>
      !_inOfflineDemoMode && backendClient.enableLiveNetwork;

  String get firebaseApiKey => _adaptiveAuth?.firebaseApiKey ?? '';

  String get activeFarmerId {
    if (_farmerProfile != null && _farmerProfile!.farmerId.isNotEmpty) {
      return _farmerProfile!.farmerId;
    }
    final user = authRepo.currentFarmer;
    if (user != null && user.uid.isNotEmpty) {
      return user.uid;
    }
    return 'farmer_chaitanya_01';
  }

  String get activeFarmerName {
    final user = authRepo.currentFarmer;
    if (user != null) {
      if (user.displayName != null && user.displayName!.trim().isNotEmpty) {
        return user.displayName!.trim();
      }
      if (user.email.trim().isNotEmpty) {
        return user.email.split('@').first;
      }
    }
    if (_farmerProfile?.email != null && _farmerProfile!.email!.isNotEmpty) {
      return _farmerProfile!.email!.split('@').first;
    }
    return 'Chaitanya Sharma';
  }

  void configureConnection({
    String? baseUrl,
    bool? enableLiveNetwork,
    String? firebaseApiKey,
  }) {
    backendClient.configureConnection(
      baseUrl: baseUrl,
      enableLiveNetwork: enableLiveNetwork,
    );
    if (firebaseApiKey != null && _adaptiveAuth != null) {
      _adaptiveAuth!.configureFirebase(apiKey: firebaseApiKey);
    }
    _sessionError = null;
    _onStateChanged();
  }

  /// Signs in an existing farmer, attaches Firebase ID token to [BackendApiClient],
  /// initializes the backend farmer profile (`POST /api/farmer/profile/initialize`),
  /// and fetches unified live dashboard & device state.
  Future<bool> loginFarmer({
    required String email,
    required String password,
  }) async {
    _inOfflineDemoMode = false;
    _sessionError = null;
    if (_adaptiveAuth != null && _adaptiveAuth!.firebaseApiKey.isNotEmpty) {
      _adaptiveAuth!.configureFirebase(useFirebase: true);
    }
    _onStateChanged();

    final ok = await authRepo.login(email: email, password: password);
    if (!ok) {
      _sessionError =
          authRepo.currentState.errorMessage ?? 'Authentication failed.';
      _onStateChanged();
      return false;
    }

    return _completeAuthenticatedSetup();
  }

  /// Registers a new farmer account and initializes their backend farmer ID.
  Future<bool> registerFarmer({
    required String email,
    required String password,
    String? displayName,
    String? phoneNumber,
  }) async {
    _inOfflineDemoMode = false;
    _sessionError = null;
    if (_adaptiveAuth != null && _adaptiveAuth!.firebaseApiKey.isNotEmpty) {
      _adaptiveAuth!.configureFirebase(useFirebase: true);
    }
    _onStateChanged();

    final ok = await authRepo.register(
      email: email,
      password: password,
      displayName: displayName,
      phoneNumber: phoneNumber,
    );
    if (!ok) {
      _sessionError =
          authRepo.currentState.errorMessage ?? 'Registration failed.';
      _onStateChanged();
      return false;
    }

    return _completeAuthenticatedSetup();
  }

  /// Enters explicit offline simulation mode for viva/demo without backend connectivity.
  Future<void> enterOfflineDemoMode() async {
    _inOfflineDemoMode = true;
    _sessionError = null;
    _adaptiveAuth?.configureFirebase(useFirebase: false);
    backendClient.configureConnection(enableLiveNetwork: false);
    backendClient.setAuthToken(null);

    await authRepo.login(
      email: 'chaitanya@smartsoil.org',
      password: r'Farmer@123',
    );
    _farmerProfile = null;
    _pairedDevices = const [];
    _activeOwnership = null;
    telemetryRepo.resetSession(seedDemoRecord: true);
    dashboard.updateIdentity(
      farmerId: 'farmer_chaitanya_01',
      farmerName: 'Chaitanya Sharma',
      deviceId: 'ESP32_AI12_NODE_01',
      isSimulated: true,
    );
    await cropVm.loadRecommendations('farmer_chaitanya_01');
    _onStateChanged();
  }

  Future<bool> _completeAuthenticatedSetup() async {
    final token = authRepo.currentFarmer?.idToken;
    backendClient.setAuthToken(token);
    _farmerProfile = null;
    _pairedDevices = const [];
    _activeOwnership = null;
    telemetryRepo.resetSession(seedDemoRecord: !isLiveBackendMode);

    if (isLiveBackendMode) {
      final initialized = await _executeWith401Retry(
        () => backendClient.initializeFarmerProfile(),
      );
      if (initialized == null && !isAuthenticated) {
        return false;
      }

      final fetched = await _executeWith401Retry(
        () => backendClient.fetchFarmerProfile(),
      );
      _farmerProfile = fetched ?? initialized;

      if (_farmerProfile == null) {
        _sessionError = backendClient.readableErrorMessage ??
            'Could not initialize farmer profile on backend.';
      }
    }

    dashboard.updateIdentity(
      farmerId: activeFarmerId,
      farmerName: activeFarmerName,
      deviceId: isLiveBackendMode ? 'No Paired Node' : 'ESP32_AI12_NODE_01',
      isSimulated: !isLiveBackendMode,
    );

    if (isLiveBackendMode) {
      await refreshAuthenticatedDashboard();
    } else {
      await cropVm.loadRecommendations(activeFarmerId);
    }

    _onStateChanged();
    return isAuthenticated;
  }

  /// Wraps protected FastAPI calls with automatic Firebase ID token refresh on HTTP 401.
  Future<T?> _executeWith401Retry<T>(Future<T?> Function() request) async {
    final first = await request();
    if (backendClient.lastError?.isAuthExpired == true) {
      final refreshed = await authRepo.refreshSession();
      if (refreshed?.idToken != null && refreshed!.idToken!.isNotEmpty) {
        backendClient.setAuthToken(refreshed.idToken);
        return request();
      }
      await logoutFarmer(
        expiredMessage: 'Session expired (401). Please sign in again.',
      );
      return null;
    }
    return first;
  }

  /// Fetches `/api/dashboard`, `/api/devices`, and `/api/soil/history` using the
  /// authenticated farmer identity and handles nullable dashboard fields safely.
  Future<void> refreshAuthenticatedDashboard({
    double latitude = 26.9124,
    double longitude = 75.7873,
  }) async {
    if (!isLiveBackendMode) {
      await Future.wait([
        weather.loadWeather(latitude: latitude, longitude: longitude),
        dashboard.refreshData(farmerId: activeFarmerId),
        telemetryRepo.fetchHistoricalTimeSeries(activeFarmerId),
        cropVm.loadRecommendations(
          activeFarmerId,
          temperature: weather.forecast.temperature,
          humidity: weather.forecast.humidity,
        ),
      ]);
      return;
    }

    _isSyncingSession = true;
    _sessionError = null;
    _onStateChanged();

    try {
      final devices = await _executeWith401Retry(
        () => backendClient.fetchFarmerDevices(),
      );
      if (!isAuthenticated) return;
      if (devices != null) {
        _pairedDevices = devices;
      }

      final payload = await _executeWith401Retry(
        () => backendClient.fetchFarmerDashboard(
          latitude: latitude,
          longitude: longitude,
        ),
      );
      if (!isAuthenticated) return;

      final history = await _executeWith401Retry(
            () => backendClient.fetchSoilHistory(),
          ) ??
          const [];
      if (!isAuthenticated) return;

      if (payload != null) {
        _farmerProfile = payload.farmer;
        final preferredDevice = payload.soil?.deviceId ??
            (_pairedDevices.isNotEmpty
                ? _pairedDevices.first.deviceId
                : 'No Paired Node');

        dashboard.updateIdentity(
          farmerId: payload.farmer.farmerId.isNotEmpty
              ? payload.farmer.farmerId
              : activeFarmerId,
          farmerName: activeFarmerName,
          deviceId: preferredDevice,
        );

        telemetryRepo.applyDashboardSoil(payload.soil, isLiveMode: true);
        if (history.isNotEmpty) {
          telemetryRepo.replaceHistoryForFarmer(activeFarmerId, history);
        }

        if (payload.soil != null) {
          dashboard.applyCloudSoilRecord(payload.soil);
        } else {
          dashboard.applyCloudSoilRecord(
            null,
            noReadingsYet: true,
            errorMessage: 'No soil readings uploaded yet for this farmer.',
          );
        }

        weather.applyDashboardWeather(
          payload.weather,
          isLiveMode: true,
          errorMessage: payload.weather == null
              ? 'Weather service temporarily unavailable.'
              : null,
        );
        cropVm.applyDashboardCrops(
          payload.crops,
          isLiveMode: true,
          unavailableReason: payload.soil == null
              ? 'Crop predictions require at least one soil reading (HTTP 404).'
              : null,
        );
      } else {
        _sessionError = backendClient.readableErrorMessage;
        dashboard.applyCloudSoilRecord(
          null,
          noReadingsYet: backendClient.lastError?.isNotFound ?? false,
          errorMessage: _sessionError,
        );
        await weather.loadWeather(latitude: latitude, longitude: longitude);
      }
    } finally {
      _isSyncingSession = false;
      _onStateChanged();
    }
  }

  Future<bool> pairAndRefreshDevice({
    required String deviceId,
    required String pairingCode,
  }) async {
    final paired = await _executeWith401Retry(
      () => backendClient.pairDevice(
        deviceId: deviceId,
        pairingCode: pairingCode,
      ),
    );
    if (paired == null || !paired.isPaired) {
      _sessionError = backendClient.readableErrorMessage;
      _onStateChanged();
      return false;
    }

    final devices = await _executeWith401Retry(
      () => backendClient.fetchFarmerDevices(),
    );
    if (devices != null) {
      _pairedDevices = devices;
    } else if (!_pairedDevices.any((d) => d.deviceId == paired.deviceId)) {
      _pairedDevices = [paired, ..._pairedDevices];
    }

    dashboard.updateIdentity(deviceId: paired.deviceId);
    _sessionError = null;
    _onStateChanged();
    return true;
  }

  Future<DeviceOwnershipStatus?> verifyAndSelectDevice(String deviceId) async {
    final status = await _executeWith401Retry(
      () => backendClient.verifyDeviceOwnership(deviceId),
    );
    _activeOwnership = status;
    if (status != null && status.isOwner) {
      dashboard.updateIdentity(deviceId: status.deviceId);
      _sessionError = null;
    } else if (backendClient.lastError != null ||
        backendClient.lastNetworkFailed) {
      _sessionError = backendClient.readableErrorMessage;
    }
    _onStateChanged();
    return status;
  }

  Future<void> logoutFarmer({String? expiredMessage}) async {
    backendClient.setAuthToken(null);
    backendClient.clearLastError();
    _inOfflineDemoMode = false;
    _farmerProfile = null;
    _pairedDevices = const [];
    _activeOwnership = null;
    _sessionError = expiredMessage;
    telemetryRepo.resetSession(seedDemoRecord: !widget.initialLiveNetwork);
    dashboard.updateIdentity(
      farmerId: 'farmer_chaitanya_01',
      farmerName: 'Chaitanya Sharma',
      deviceId: 'ESP32_AI12_NODE_01',
      isSimulated: true,
    );
    await authRepo.logout();
    _onStateChanged();
  }

  @override
  void dispose() {
    _authSub?.cancel();
    language.removeListener(_onStateChanged);
    dashboard.removeListener(_onStateChanged);
    cropVm.removeListener(_onStateChanged);
    weather.removeListener(_onStateChanged);
    scan.removeListener(_onStateChanged);
    yieldVm.removeListener(_onStateChanged);
    chat.removeListener(_onStateChanged);

    language.dispose();
    dashboard.dispose();
    cropVm.dispose();
    weather.dispose();
    scan.dispose();
    yieldVm.dispose();
    chat.dispose();
    telemetryRepo.dispose();
    _adaptiveAuth?.dispose();
    if (widget.authRepositoryOverride == null) {
      authRepo.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SmartSoilScope(
      language: language,
      backendClient: backendClient,
      authRepo: authRepo,
      telemetryRepo: telemetryRepo,
      cropRepo: cropRepo,
      hardwareBridge: hardwareBridge,
      mlEngine: mlEngine,
      dashboard: dashboard,
      cropVm: cropVm,
      weather: weather,
      scan: scan,
      yieldVm: yieldVm,
      chat: chat,
      isAuthenticated: isAuthenticated,
      isLiveBackendMode: isLiveBackendMode,
      isUsingFirebaseAuth: isUsingFirebaseAuth,
      isSyncingSession: _isSyncingSession,
      firebaseApiKey: firebaseApiKey,
      farmerProfile: _farmerProfile,
      pairedDevices: List.unmodifiable(_pairedDevices),
      activeOwnership: _activeOwnership,
      activeFarmerId: activeFarmerId,
      activeFarmerName: activeFarmerName,
      sessionError: _sessionError,
      onConfigureConnection: configureConnection,
      onLoginFarmer: loginFarmer,
      onRegisterFarmer: registerFarmer,
      onEnterDemoMode: enterOfflineDemoMode,
      onRefreshSession: refreshAuthenticatedDashboard,
      onPairDevice: pairAndRefreshDevice,
      onVerifyDeviceOwnership: verifyAndSelectDevice,
      onLogout: logoutFarmer,
      child: widget.child,
    );
  }
}

/// InheritedWidget making all Smart Soil services and session actions
/// accessible cleanly across the entire widget tree.
class SmartSoilScope extends InheritedWidget {
  final LanguageProvider language;
  final BackendApiClient backendClient;
  final AuthRepository authRepo;
  final SoilTelemetryRepository telemetryRepo;
  final CropRecommendationRepository cropRepo;
  final HardwareBridgeService hardwareBridge;
  final MLEngineService mlEngine;

  final DashboardViewModel dashboard;
  final CropRecommendationViewModel cropVm;
  final WeatherViewModel weather;
  final ScanViewModel scan;
  final YieldViewModel yieldVm;
  final AiChatViewModel chat;

  final bool isAuthenticated;
  final bool isLiveBackendMode;
  final bool isUsingFirebaseAuth;
  final bool isSyncingSession;
  final String firebaseApiKey;
  final FarmerProfileModel? farmerProfile;
  final List<PairedDeviceModel> pairedDevices;
  final DeviceOwnershipStatus? activeOwnership;
  final String activeFarmerId;
  final String activeFarmerName;
  final String? sessionError;

  final void Function({
    String? baseUrl,
    bool? enableLiveNetwork,
    String? firebaseApiKey,
  }) onConfigureConnection;
  final Future<bool> Function({
    required String email,
    required String password,
  }) onLoginFarmer;
  final Future<bool> Function({
    required String email,
    required String password,
    String? displayName,
    String? phoneNumber,
  }) onRegisterFarmer;
  final Future<void> Function() onEnterDemoMode;
  final Future<void> Function({double latitude, double longitude})
      onRefreshSession;
  final Future<bool> Function({
    required String deviceId,
    required String pairingCode,
  }) onPairDevice;
  final Future<DeviceOwnershipStatus?> Function(String deviceId)
      onVerifyDeviceOwnership;
  final Future<void> Function({String? expiredMessage}) onLogout;

  const SmartSoilScope({
    super.key,
    required this.language,
    required this.backendClient,
    required this.authRepo,
    required this.telemetryRepo,
    required this.cropRepo,
    required this.hardwareBridge,
    required this.mlEngine,
    required this.dashboard,
    required this.cropVm,
    required this.weather,
    required this.scan,
    required this.yieldVm,
    required this.chat,
    required this.isAuthenticated,
    required this.isLiveBackendMode,
    required this.isUsingFirebaseAuth,
    required this.isSyncingSession,
    required this.firebaseApiKey,
    required this.farmerProfile,
    required this.pairedDevices,
    required this.activeOwnership,
    required this.activeFarmerId,
    required this.activeFarmerName,
    required this.sessionError,
    required this.onConfigureConnection,
    required this.onLoginFarmer,
    required this.onRegisterFarmer,
    required this.onEnterDemoMode,
    required this.onRefreshSession,
    required this.onPairDevice,
    required this.onVerifyDeviceOwnership,
    required this.onLogout,
    required super.child,
  });

  static SmartSoilScope of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<SmartSoilScope>();
    assert(scope != null, 'No SmartSoilScope found in context');
    return scope!;
  }

  @override
  bool updateShouldNotify(SmartSoilScope oldWidget) => true;
}
