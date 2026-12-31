import 'package:flutter/material.dart';
import '../../../core/state/smart_soil_scope.dart';
import '../../core/app_theme.dart';
import '../../main_navigation_scaffold.dart';

/// Authentication gate that routes signed-in farmers to [MainNavigationScaffold]
/// and presents Firebase Sign In / Registration + FastAPI connectivity setup when signed out.
class AuthGateScreen extends StatefulWidget {
  const AuthGateScreen({super.key});

  @override
  State<AuthGateScreen> createState() => _AuthGateScreenState();
}

class _AuthGateScreenState extends State<AuthGateScreen> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _nameController = TextEditingController();
  late TextEditingController _urlController;
  late TextEditingController _firebaseKeyController;

  bool _isRegisterMode = false;
  bool _isSubmitting = false;
  bool _showConnectionSettings = false;
  bool _initializedControllers = false;
  String? _healthStatus;
  bool? _healthOk;
  String? _formError;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initializedControllers) {
      final scope = SmartSoilScope.of(context);
      _urlController = TextEditingController(text: scope.backendClient.baseUrl);
      _firebaseKeyController = TextEditingController(text: scope.firebaseApiKey);
      _initializedControllers = true;
    }
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _nameController.dispose();
    if (_initializedControllers) {
      _urlController.dispose();
      _firebaseKeyController.dispose();
    }
    super.dispose();
  }

  Future<void> _testHealth(SmartSoilScope scope) async {
    scope.onConfigureConnection(
      baseUrl: _urlController.text.trim(),
      enableLiveNetwork: true,
      firebaseApiKey: _firebaseKeyController.text.trim(),
    );
    setState(() {
      _healthStatus = 'Checking /health...';
      _healthOk = null;
    });
    final ok = await scope.backendClient.checkHealth();
    if (!mounted) return;
    setState(() {
      _healthOk = ok;
      _healthStatus = ok
          ? 'Connected to FastAPI (${scope.backendClient.baseUrl})'
          : (scope.backendClient.readableErrorMessage ??
              'Could not reach ${scope.backendClient.baseUrl}/health');
    });
  }

  Future<void> _submitAuth(SmartSoilScope scope) async {
    final email = _emailController.text.trim();
    final password = _passwordController.text;

    if (email.isEmpty || password.isEmpty) {
      setState(() {
        _formError = 'Please enter your email and password.';
      });
      return;
    }

    scope.onConfigureConnection(
      baseUrl: _urlController.text.trim(),
      enableLiveNetwork: true,
      firebaseApiKey: _firebaseKeyController.text.trim(),
    );

    setState(() {
      _isSubmitting = true;
      _formError = null;
    });

    final ok = _isRegisterMode
        ? await scope.onRegisterFarmer(
            email: email,
            password: password,
            displayName: _nameController.text.trim().isEmpty
                ? null
                : _nameController.text.trim(),
          )
        : await scope.onLoginFarmer(
            email: email,
            password: password,
          );

    if (!mounted) return;
    setState(() {
      _isSubmitting = false;
      if (!ok) {
        _formError = scope.sessionError ??
            scope.authRepo.currentState.errorMessage ??
            'Authentication failed.';
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final scope = SmartSoilScope.of(context);
    if (scope.isAuthenticated) {
      return const MainNavigationScaffold();
    }

    final lang = scope.language;
    final bannerError = _formError ?? scope.sessionError;

    return Scaffold(
      backgroundColor: SmartSoilTheme.creamBackground,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(22),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: SmartSoilTheme.forestGreen.withOpacity(0.12),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Icon(
                              Icons.eco_rounded,
                              color: SmartSoilTheme.forestGreen,
                              size: 28,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  lang.tr('app_title'),
                                  style: const TextStyle(
                                    fontSize: 20,
                                    fontWeight: FontWeight.bold,
                                    color: SmartSoilTheme.textDark,
                                  ),
                                ),
                                Text(
                                  scope.isUsingFirebaseAuth
                                      ? 'Firebase Cloud Farmer Login'
                                      : 'SmartSoil Cloud & Demo Access',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: SmartSoilTheme.textMuted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          DropdownButtonHideUnderline(
                            child: DropdownButton<String>(
                              value: lang.currentLocale,
                              items: const [
                                DropdownMenuItem(value: 'en', child: Text('EN')),
                                DropdownMenuItem(value: 'hi', child: Text('हिं')),
                              ],
                              onChanged: (v) {
                                if (v != null) lang.setLocale(v);
                              },
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 18),
                      SegmentedButton<bool>(
                        segments: [
                          ButtonSegment(
                            value: false,
                            label: Text(lang.tr('sign_in')),
                            icon: const Icon(Icons.login_rounded, size: 18),
                          ),
                          ButtonSegment(
                            value: true,
                            label: Text(lang.tr('register')),
                            icon: const Icon(Icons.person_add_outlined, size: 18),
                          ),
                        ],
                        selected: {_isRegisterMode},
                        onSelectionChanged: (s) {
                          setState(() {
                            _isRegisterMode = s.first;
                            _formError = null;
                          });
                        },
                      ),
                      const SizedBox(height: 16),
                      if (_isRegisterMode) ...[
                        TextField(
                          controller: _nameController,
                          decoration: const InputDecoration(
                            labelText: 'Farmer Name (optional)',
                            prefixIcon: Icon(Icons.person_outline_rounded),
                            border: OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 12),
                      ],
                      TextField(
                        controller: _emailController,
                        keyboardType: TextInputType.emailAddress,
                        decoration: const InputDecoration(
                          labelText: 'Email',
                          hintText: 'farmer@example.com',
                          prefixIcon: Icon(Icons.email_outlined),
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _passwordController,
                        obscureText: true,
                        decoration: const InputDecoration(
                          labelText: 'Password',
                          prefixIcon: Icon(Icons.lock_outline_rounded),
                          border: OutlineInputBorder(),
                        ),
                      ),
                      if (bannerError != null && bannerError.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: Colors.red.shade50,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: Colors.red.shade200),
                          ),
                          child: Text(
                            bannerError,
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppTheme.statusCritical,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 16),
                      FilledButton(
                        onPressed: _isSubmitting ? null : () => _submitAuth(scope),
                        style: FilledButton.styleFrom(
                          backgroundColor: SmartSoilTheme.forestGreen,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                        child: _isSubmitting
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : Text(
                                _isRegisterMode
                                    ? lang.tr('register')
                                    : lang.tr('sign_in'),
                                style: const TextStyle(fontWeight: FontWeight.bold),
                              ),
                      ),
                      const SizedBox(height: 10),
                      OutlinedButton.icon(
                        onPressed: _isSubmitting
                            ? null
                            : () => scope.onEnterDemoMode(),
                        icon: const Icon(Icons.science_outlined, size: 18),
                        label: Text(lang.tr('demo_mode_btn')),
                      ),
                      const SizedBox(height: 8),
                      TextButton.icon(
                        onPressed: () {
                          setState(() {
                            _showConnectionSettings = !_showConnectionSettings;
                          });
                        },
                        icon: Icon(
                          _showConnectionSettings
                              ? Icons.expand_less
                              : Icons.settings_ethernet_rounded,
                          size: 18,
                        ),
                        label: const Text('FastAPI & Firebase Connection Settings'),
                      ),
                      if (_showConnectionSettings) ...[
                        const Divider(),
                        TextField(
                          controller: _urlController,
                          decoration: const InputDecoration(
                            labelText: 'FastAPI Backend URL',
                            hintText: 'http://10.0.2.2:8000',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            ActionChip(
                              label: const Text('Emulator (10.0.2.2)'),
                              onPressed: () =>
                                  _urlController.text = 'http://10.0.2.2:8000',
                            ),
                            ActionChip(
                              label: const Text('Desktop (127.0.0.1)'),
                              onPressed: () =>
                                  _urlController.text = 'http://127.0.0.1:8000',
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: _firebaseKeyController,
                          obscureText: true,
                          decoration: const InputDecoration(
                            labelText: 'Firebase Web API Key (for live Auth)',
                            hintText: 'AIzaSy... (or use --dart-define)',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            OutlinedButton.icon(
                              onPressed: () => _testHealth(scope),
                              icon: const Icon(Icons.health_and_safety_outlined, size: 16),
                              label: const Text('Test /health'),
                            ),
                            const SizedBox(width: 8),
                            if (_healthStatus != null)
                              Expanded(
                                child: Text(
                                  _healthStatus!,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: _healthOk == true
                                        ? AppTheme.statusOptimal
                                        : (_healthOk == false
                                            ? AppTheme.statusCritical
                                            : SmartSoilTheme.textMuted),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
