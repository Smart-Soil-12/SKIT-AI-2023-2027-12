import 'package:flutter/material.dart';
import '../core/state/smart_soil_scope.dart';
import 'core/app_theme.dart';
import 'home/views/home_screen.dart';
import 'yield/views/yield_prediction_screen.dart';
import 'ai_chat/views/agronomic_chat_screen.dart';
import 'farm_soil/views/farm_soil_telemetry_screen.dart';

/// Central 4-Tab Navigation Scaffold with Language Selector & Greeting Header.
class MainNavigationScaffold extends StatefulWidget {
  const MainNavigationScaffold({super.key});

  @override
  State<MainNavigationScaffold> createState() => _MainNavigationScaffoldState();
}

class _MainNavigationScaffoldState extends State<MainNavigationScaffold> {
  int _currentIndex = 0;

  void _onTabSelected(int index) {
    setState(() {
      _currentIndex = index;
    });
  }

  void _showAccountSheet(BuildContext context, SmartSoilScope scope) {
    final lang = scope.language;
    final user = scope.authRepo.currentFarmer;
    final profile = scope.farmerProfile;

    showModalBottomSheet<void>(
      context: context,
      builder: (sheetCtx) {
        return Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    backgroundColor: SmartSoilTheme.forestGreen,
                    child: Text(
                      scope.activeFarmerName.isNotEmpty
                          ? scope.activeFarmerName[0].toUpperCase()
                          : 'F',
                      style: const TextStyle(color: Colors.white),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          scope.activeFarmerName,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          profile?.email ?? user?.email ?? 'Offline Demo Session',
                          style: const TextStyle(
                            fontSize: 12,
                            color: SmartSoilTheme.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Chip(
                    label: Text(
                      scope.isLiveBackendMode
                          ? lang.tr('live_mode_badge')
                          : lang.tr('simulated_badge'),
                      style: const TextStyle(fontSize: 11),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                '${lang.tr('farmer_id_label')}: ${scope.activeFarmerId}',
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 4),
              Text(
                'Backend URL: ${scope.backendClient.baseUrl}',
                style: const TextStyle(fontSize: 12, color: SmartSoilTheme.textMuted),
              ),
              const SizedBox(height: 4),
              Text(
                '${lang.tr('paired_devices')}: ${scope.pairedDevices.length}',
                style: const TextStyle(fontSize: 12, color: SmartSoilTheme.textMuted),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        Navigator.of(sheetCtx).pop();
                        await scope.onRefreshSession();
                      },
                      icon: const Icon(Icons.sync_rounded, size: 18),
                      label: const Text('Sync Profile & Dashboard'),
                    ),
                  ),
                  if (scope.isAuthenticated) ...[
                    const SizedBox(width: 10),
                    FilledButton.icon(
                      onPressed: () async {
                        Navigator.of(sheetCtx).pop();
                        await scope.onLogout();
                      },
                      style: FilledButton.styleFrom(
                        backgroundColor: AppTheme.statusCritical,
                      ),
                      icon: const Icon(Icons.logout_rounded, size: 18),
                      label: Text(lang.tr('logout')),
                    ),
                  ],
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final scope = SmartSoilScope.of(context);
    final lang = scope.language;
    final farmerInitial = scope.activeFarmerName.isNotEmpty
        ? scope.activeFarmerName[0].toUpperCase()
        : 'C';

    final screens = [
      HomeScreen(
        onNavigateToFarm: () => _onTabSelected(3),
      ),
      const YieldPredictionScreen(),
      const AgronomicChatScreen(),
      const FarmSoilTelemetryScreen(),
    ];

    return Scaffold(
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(68),
        child: AppBar(
          backgroundColor: Colors.white,
          elevation: 0.5,
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                '${lang.tr('greeting_prefix')} ${scope.activeFarmerName}',
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: SmartSoilTheme.textDark,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                scope.farmerProfile != null
                    ? 'ID: ${scope.farmerProfile!.farmerId}'
                    : lang.tr('welcome_subtitle'),
                style: const TextStyle(
                  fontSize: 11,
                  color: SmartSoilTheme.textMuted,
                ),
              ),
            ],
          ),
          actions: [
            Container(
              margin: const EdgeInsets.symmetric(vertical: 14, horizontal: 4),
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                color: SmartSoilTheme.creamBackground,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.black.withOpacity(0.08)),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  value: lang.currentLocale,
                  icon: const Icon(Icons.arrow_drop_down_rounded, size: 20, color: SmartSoilTheme.forestGreen),
                  items: const [
                    DropdownMenuItem(
                      value: 'en',
                      child: Text('🌐 English', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                    ),
                    DropdownMenuItem(
                      value: 'hi',
                      child: Text('🌐 हिन्दी', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                    ),
                  ],
                  onChanged: (val) {
                    if (val != null) lang.setLocale(val);
                  },
                ),
              ),
            ),
            Container(
              margin: const EdgeInsets.only(right: 14, left: 4),
              child: InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: () => _showAccountSheet(context, scope),
                child: CircleAvatar(
                  backgroundColor: SmartSoilTheme.forestGreen,
                  radius: 17,
                  child: Text(
                    farmerInitial,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
      body: screens[_currentIndex],
      bottomNavigationBar: NavigationBar(
        selectedIndex: _currentIndex,
        onDestinationSelected: _onTabSelected,
        destinations: [
          NavigationDestination(
            icon: const Icon(Icons.home_outlined),
            selectedIcon: const Icon(Icons.home_rounded, color: SmartSoilTheme.forestGreen),
            label: lang.tr('tab_home'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.trending_up_rounded),
            selectedIcon: const Icon(Icons.trending_up_rounded, color: SmartSoilTheme.forestGreen),
            label: lang.tr('tab_yield'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.smart_toy_outlined),
            selectedIcon: const Icon(Icons.smart_toy_rounded, color: SmartSoilTheme.forestGreen),
            label: lang.tr('tab_ai'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.eco_outlined),
            selectedIcon: const Icon(Icons.eco_rounded, color: SmartSoilTheme.forestGreen),
            label: lang.tr('tab_farm'),
          ),
        ],
      ),
    );
  }
}
