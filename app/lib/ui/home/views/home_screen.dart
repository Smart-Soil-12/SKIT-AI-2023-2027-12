import 'package:flutter/material.dart';
import '../../../core/state/smart_soil_scope.dart';
import '../../core/app_theme.dart';
import '../../core/backend_status_banner.dart';
import '../../dashboard/widgets/crop_recommendation_card.dart';
import '../../recommendations/views/recommendation_advisory_screen.dart';
import '../widgets/weather_risk_card.dart';
import '../widgets/soil_telemetry_summary.dart';
import '../widgets/farmers_news_section.dart';

/// Primary Smart Soil Home Screen displaying Weather Risk, Crop Recommendations,
/// Soil Telemetry Summary, and Agronomy News.
class HomeScreen extends StatelessWidget {
  final VoidCallback onNavigateToFarm;

  const HomeScreen({
    super.key,
    required this.onNavigateToFarm,
  });

  Future<void> _refreshHomeFeed(SmartSoilScope scope) async {
    await scope.onRefreshSession();
  }

  @override
  Widget build(BuildContext context) {
    final scope = SmartSoilScope.of(context);
    final cropVm = scope.cropVm;

    return RefreshIndicator(
      onRefresh: () => _refreshHomeFeed(scope),
      child: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        children: [
          BackendStatusBanner(onRetry: () => _refreshHomeFeed(scope)),
          const WeatherRiskCard(),
          const SizedBox(height: 16),
          if (cropVm.result != null) ...[
            CropRecommendationCard(
              recommendationResult: cropVm.result!,
              onRefresh: () => cropVm.loadRecommendations(
                scope.activeFarmerId,
                temperature: scope.weather.forecast.temperature,
                humidity: scope.weather.forecast.humidity,
              ),
              onOpenFullAdvisory: () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const RecommendationAdvisoryScreen(),
                  ),
                );
              },
            ),
            const SizedBox(height: 16),
          ] else if (cropVm.errorMessage != null) ...[
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    const Icon(Icons.spa_outlined, color: SmartSoilTheme.warningOrange),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        cropVm.errorMessage!,
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
          ],
          SoilTelemetrySummary(onViewFullTelemetry: onNavigateToFarm),
          const SizedBox(height: 20),
          const FarmersNewsSection(),
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}
