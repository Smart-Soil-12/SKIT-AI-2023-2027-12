import 'package:flutter/material.dart';
import '../../../core/services/agronomic_advisory_service.dart';
import '../../../core/state/smart_soil_scope.dart';
import '../../../data/models/crop_recommendation_model.dart';
import '../../core/app_theme.dart';
import '../../dashboard/widgets/crop_recommendation_card.dart';
import '../widgets/fertilizer_dosage_card.dart';
import '../widgets/irrigation_advisory_card.dart';
import '../widgets/soil_health_breakdown_card.dart';

/// Dedicated Recommendation, Soil Health, Irrigation & Fertilizer Advisory Screen.
/// Fulfills Form-2 Sprint 8 ("develop recommendation screen, soil health display, irrigation, fertilizers").
class RecommendationAdvisoryScreen extends StatefulWidget {
  final List<Widget Function(
    BuildContext context,
    CropRecommendationItem? selectedCrop,
    bool isHindi,
  )> extraSections;

  const RecommendationAdvisoryScreen({
    super.key,
    this.extraSections = const [],
  });

  @override
  State<RecommendationAdvisoryScreen> createState() =>
      _RecommendationAdvisoryScreenState();
}

class _RecommendationAdvisoryScreenState
    extends State<RecommendationAdvisoryScreen> {
  static const List<String> _seasons = [
    'All',
    'Kharif',
    'Rabi',
    'Zaid',
    'Perennial',
  ];

  String _selectedSeason = 'All';
  int _selectedCropIndex = 0;
  final AgronomicAdvisoryService _advisoryService =
      const AgronomicAdvisoryService();

  @override
  Widget build(BuildContext context) {
    final scope = SmartSoilScope.of(context);
    final isHindi = scope.language.currentLocale == 'hi';
    final lang = scope.language;
    final soil = scope.dashboard.reading;
    final crops = scope.cropVm.top3Crops;

    final filteredCrops = _selectedSeason == 'All'
        ? crops
        : crops
            .where((c) => c.season.toLowerCase() == _selectedSeason.toLowerCase())
            .toList();

    final displayList = filteredCrops.isNotEmpty ? filteredCrops : crops;
    final activeCrop = displayList.isNotEmpty
        ? displayList[_selectedCropIndex.clamp(0, displayList.length - 1)]
        : null;

    final breakdown = _advisoryService.evaluateSoilBreakdown(
      reading: soil,
      target: activeCrop?.optimalConditions,
    );

    final scopedResult = scope.cropVm.result;

    return Scaffold(
      appBar: AppBar(
        title: Text(lang.tr('advisory_screen_title')),
        backgroundColor: SmartSoilTheme.forestGreen,
        foregroundColor: Colors.white,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: _seasons.map((season) {
                final selected = _selectedSeason == season;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(season),
                    selected: selected,
                    selectedColor: SmartSoilTheme.forestGreen.withOpacity(0.18),
                    onSelected: (_) {
                      setState(() {
                        _selectedSeason = season;
                        _selectedCropIndex = 0;
                      });
                    },
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 12),
          if (displayList.isNotEmpty) ...[
            Text(
              isHindi
                  ? 'लक्ष्य फसल चुनें (${displayList.length})'
                  : 'Select Crop for Detailed Plan',
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.bold,
                color: SmartSoilTheme.textDark,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: List.generate(displayList.length, (i) {
                final item = displayList[i];
                final isSelected =
                    _selectedCropIndex.clamp(0, displayList.length - 1) == i;
                return ChoiceChip(
                  label: Text(
                    '#${i + 1} ${item.cropName} (${item.suitabilityPercentage}%)',
                  ),
                  selected: isSelected,
                  selectedColor: Colors.green.shade100,
                  onSelected: (_) => setState(() => _selectedCropIndex = i),
                );
              }),
            ),
            const SizedBox(height: 14),
          ],
          if (scopedResult != null)
            CropRecommendationCard(
              recommendationResult: CropRecommendationResult(
                farmerId: scopedResult.farmerId,
                generatedAt: scopedResult.generatedAt,
                soilParametersUsed: scopedResult.soilParametersUsed,
                recommendations: displayList,
              ),
              onRefresh: () => scope.cropVm.loadRecommendations(
                'farmer_chaitanya_01',
                temperature: scope.weather.forecast.temperature,
                humidity: scope.weather.forecast.humidity,
              ),
            ),
          const SizedBox(height: 14),
          SoilHealthBreakdownCard(
            cropName: activeCrop?.cropName ?? 'Wheat',
            healthScore: soil.healthScore,
            breakdown: breakdown,
            isHindi: isHindi,
          ),
          const SizedBox(height: 14),
          IrrigationAdvisoryCard(
            reading: soil,
            weather: scope.weather.forecast,
            selectedCrop: activeCrop,
            isHindi: isHindi,
          ),
          const SizedBox(height: 14),
          FertilizerDosageCard(
            reading: soil,
            selectedCrop: activeCrop,
            isHindi: isHindi,
          ),
          for (final builder in widget.extraSections) ...[
            const SizedBox(height: 14),
            builder(context, activeCrop, isHindi),
          ],
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}
