import 'package:flutter/material.dart';
import 'core/state/smart_soil_scope.dart';
import 'ui/auth/views/auth_gate_screen.dart';
import 'ui/core/app_theme.dart';

void main() {
  runApp(const SmartSoilApp());
}

/// Root Smart Soil Application Widget
class SmartSoilApp extends StatelessWidget {
  const SmartSoilApp({super.key});

  @override
  Widget build(BuildContext context) {
    return SmartSoilAppState(
      initialLiveNetwork: true,
      child: MaterialApp(
        title: 'Smart Soil',
        debugShowCheckedModeBanner: false,
        theme: SmartSoilTheme.lightTheme,
        home: const AuthGateScreen(),
      ),
    );
  }
}
