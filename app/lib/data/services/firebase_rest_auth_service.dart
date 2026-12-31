import 'dart:async';
import 'dart:convert';
import '../../domain/models/farmer_user.dart';
import 'auth_service.dart';
import 'backend_api_client.dart';
import 'http_transport.dart';

/// Real Firebase Authentication client using Firebase Auth Identity Toolkit REST APIs.
/// Matches Chetan's `backend/scripts/test_live_auth.py` and issues genuine
/// Firebase ID tokens accepted by FastAPI `Authorization: Bearer <FIREBASE_ID_TOKEN>`.
class FirebaseRestAuthService implements AuthService {
  String _apiKey;
  final ApiStatusHttpExecutor? _statusHttpExecutor;
  final StreamController<FarmerUser?> _authController =
      StreamController<FarmerUser?>.broadcast();
  FarmerUser? _currentUser;

  FirebaseRestAuthService({
    required String apiKey,
    ApiStatusHttpExecutor? statusHttpExecutor,
  })  : _apiKey = apiKey.trim(),
        _statusHttpExecutor = statusHttpExecutor;

  String get apiKey => _apiKey;
  bool get isConfigured => _apiKey.isNotEmpty;

  void updateApiKey(String newKey) {
    _apiKey = newKey.trim();
  }

  @override
  FarmerUser? get currentUser => _currentUser;

  @override
  Stream<FarmerUser?> get authStateChanges => _authController.stream;

  Future<HttpTransportResult?> _executePost(Uri uri, Map<String, dynamic> body) {
    final exec = _statusHttpExecutor;
    if (exec != null) {
      return exec(
        method: 'POST',
        uri: uri,
        headers: const {'Content-Type': 'application/json'},
        body: jsonEncode(body),
      );
    }
    return executeHttpWithStatus(
      method: 'POST',
      uri: uri,
      headers: const {'Content-Type': 'application/json'},
      body: jsonEncode(body),
      timeout: const Duration(seconds: 10),
    );
  }

  Future<Map<String, dynamic>> _postIdentityToolkit(
    String endpoint,
    Map<String, dynamic> payload,
  ) async {
    if (_apiKey.isEmpty) {
      throw const AuthException(
        'Firebase Web API key is not configured. Open Connection Settings to add it or use Offline Demo.',
        code: 'missing_api_key',
      );
    }

    final uri = Uri.https(
      'identitytoolkit.googleapis.com',
      '/v1/$endpoint',
      {'key': _apiKey},
    );
    final result = await _executePost(uri, payload);
    if (result == null) {
      throw const AuthException(
        'Unable to reach Firebase Authentication servers. Check internet connection.',
        code: 'network_error',
      );
    }

    Map<String, dynamic> decoded = {};
    try {
      final raw = jsonDecode(result.body);
      if (raw is Map<String, dynamic>) decoded = raw;
    } catch (_) {}

    if (result.isSuccess) {
      return decoded;
    }

    final errorCode =
        (decoded['error'] as Map<String, dynamic>?)?['message']?.toString() ??
            'AUTH_ERROR';
    throw AuthException(
      _mapFirebaseError(errorCode),
      code: errorCode.toLowerCase(),
    );
  }

  @override
  Future<FarmerUser> registerWithEmailPassword(
    String email,
    String password, {
    String? displayName,
    String? phoneNumber,
  }) async {
    final cleanEmail = email.trim().toLowerCase();
    if (!FarmerUser.isValidEmail(cleanEmail)) {
      throw const AuthException('Invalid email address format.', code: 'invalid_email');
    }
    if (!FarmerUser.isValidPassword(password)) {
      throw const AuthException('Password must be at least 6 characters.', code: 'weak_password');
    }

    final data = await _postIdentityToolkit('accounts:signUp', {
      'email': cleanEmail,
      'password': password,
      'returnSecureToken': true,
    });

    final user = _userFromAuthResponse(
      data,
      fallbackEmail: cleanEmail,
      displayName: displayName,
      phoneNumber: phoneNumber,
    );
    _currentUser = user;
    _authController.add(user);
    return user;
  }

  @override
  Future<FarmerUser> signInWithEmailPassword(String email, String password) async {
    final cleanEmail = email.trim().toLowerCase();
    if (!FarmerUser.isValidEmail(cleanEmail)) {
      throw const AuthException('Invalid email address format.', code: 'invalid_email');
    }
    if (password.isEmpty) {
      throw const AuthException('Password cannot be empty.', code: 'missing_password');
    }

    final data = await _postIdentityToolkit('accounts:signInWithPassword', {
      'email': cleanEmail,
      'password': password,
      'returnSecureToken': true,
    });

    final user = _userFromAuthResponse(
      data,
      fallbackEmail: cleanEmail,
    );
    _currentUser = user;
    _authController.add(user);
    return user;
  }

  @override
  Future<bool> verifyToken(String idToken) async {
    if (idToken.trim().isEmpty || _apiKey.isEmpty) return false;
    try {
      final data = await _postIdentityToolkit('accounts:lookup', {
        'idToken': idToken,
      });
      final users = data['users'];
      return users is List && users.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<FarmerUser?> refreshIdToken() async {
    final existing = _currentUser;
    final refreshToken = existing?.refreshToken;
    if (existing == null || refreshToken == null || refreshToken.isEmpty || _apiKey.isEmpty) {
      return null;
    }

    final uri = Uri.https(
      'securetoken.googleapis.com',
      '/v1/token',
      {'key': _apiKey},
    );
    final result = await _executePost(uri, {
      'grant_type': 'refresh_token',
      'refresh_token': refreshToken,
    });
    if (result == null || !result.isSuccess) {
      return null;
    }

    try {
      final decoded = jsonDecode(result.body) as Map<String, dynamic>;
      final newIdToken = decoded['id_token']?.toString();
      final newRefresh = decoded['refresh_token']?.toString() ?? refreshToken;
      final expiresSec = int.tryParse(decoded['expires_in']?.toString() ?? '') ?? 3600;
      if (newIdToken == null || newIdToken.isEmpty) return null;

      final updated = existing.copyWith(
        idToken: newIdToken,
        refreshToken: newRefresh,
        tokenExpiresAt: DateTime.now().add(Duration(seconds: expiresSec)),
      );
      _currentUser = updated;
      _authController.add(updated);
      return updated;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> signOut() async {
    _currentUser = null;
    _authController.add(null);
  }

  FarmerUser _userFromAuthResponse(
    Map<String, dynamic> data, {
    required String fallbackEmail,
    String? displayName,
    String? phoneNumber,
  }) {
    final uid = data['localId']?.toString() ?? '';
    final email = data['email']?.toString() ?? fallbackEmail;
    final idToken = data['idToken']?.toString();
    final refreshToken = data['refreshToken']?.toString();
    final expiresIn = int.tryParse(data['expiresIn']?.toString() ?? '') ?? 3600;

    return FarmerUser(
      uid: uid,
      email: email,
      displayName: displayName ??
          (data['displayName']?.toString().isNotEmpty == true
              ? data['displayName'].toString()
              : email.split('@').first),
      phoneNumber: phoneNumber,
      idToken: idToken,
      refreshToken: refreshToken,
      tokenExpiresAt: DateTime.now().add(Duration(seconds: expiresIn)),
      createdAt: DateTime.now(),
      lastLoginAt: DateTime.now(),
    );
  }

  static String _mapFirebaseError(String code) {
    final normalized = code.split(' ').first.trim();
    switch (normalized) {
      case 'EMAIL_EXISTS':
        return 'An account already exists with this email.';
      case 'INVALID_EMAIL':
        return 'Please enter a valid email address.';
      case 'WEAK_PASSWORD':
        return 'Password must be at least 6 characters.';
      case 'EMAIL_NOT_FOUND':
        return 'No farmer account found with this email.';
      case 'INVALID_PASSWORD':
      case 'INVALID_LOGIN_CREDENTIALS':
        return 'Invalid email or password. Please check your credentials.';
      case 'USER_DISABLED':
        return 'This account has been disabled.';
      case 'TOO_MANY_ATTEMPTS_TRY_LATER':
        return 'Too many failed attempts. Please wait a moment and try again.';
      case 'API_KEY_INVALID':
        return 'Invalid Firebase Web API key.';
      default:
        return 'Firebase authentication failed ($code).';
    }
  }

  void dispose() {
    _authController.close();
  }
}
