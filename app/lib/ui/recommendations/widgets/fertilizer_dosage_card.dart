import 'package:flutter/material.dart';
import '../../../core/services/agronomic_advisory_service.dart';
import '../../../data/models/crop_recommendation_model.dart';
import '../../../domain/models/soil_reading.dart';
import '../../core/app_theme.dart';

/// Interactive NPK & pH Fertilizer Dosage Calculator Card.
/// Computes per-acre and total farm fertilizer requirements (Urea, DAP, MOP, Lime/Gypsum).
class FertilizerDosageCard extends StatefulWidget {
  final SoilReading reading;
  final CropRecommendationItem? selectedCrop;
  final bool isHindi;

  const FertilizerDosageCard({
    super.key,
    required this.reading,
    this.selectedCrop,
    this.isHindi = false,
  });

  @override
  State<FertilizerDosageCard> createState() => _FertilizerDosageCardState();
}

class _FertilizerDosageCardState extends State<FertilizerDosageCard> {
  final AgronomicAdvisoryService _service = const AgronomicAdvisoryService();
  double _acres = 2.0;

  @override
  Widget build(BuildContext context) {
    final plan = _service.calculateFertilizerPlan(
      reading: widget.reading,
      selectedCrop: widget.selectedCrop,
      farmAcres: _acres,
    );

    return Card(
      elevation: 1.5,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: SmartSoilTheme.forestGreen.withOpacity(0.12),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(
                          Icons.science_rounded,
                          color: SmartSoilTheme.forestGreen,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              widget.isHindi
                                  ? 'एनपीके और पीएच खाद कैलकुलेटर'
                                  : 'NPK & pH Fertilizer Calculator',
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                                color: SmartSoilTheme.textDark,
                              ),
                            ),
                            Text(
                              widget.isHindi
                                  ? 'फसल: ${plan.cropName} • कुल क्षेत्र: ${_acres.toStringAsFixed(1)} एकड़'
                                  : 'Target Crop: ${plan.cropName} • ${_acres.toStringAsFixed(1)} Acres',
                              style: const TextStyle(
                                fontSize: 11,
                                color: SmartSoilTheme.textMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: plan.isSoilBalanced
                        ? AppTheme.statusOptimal.withOpacity(0.14)
                        : Colors.amber.shade100,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    plan.isSoilBalanced
                        ? (widget.isHindi ? 'संतुलित' : 'Balanced')
                        : '${plan.totalFertilizerKg.toStringAsFixed(1)} kg Total',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: plan.isSoilBalanced
                          ? AppTheme.statusOptimal
                          : Colors.amber.shade900,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  widget.isHindi
                      ? 'खेत का आकार: ${_acres.toStringAsFixed(1)} एकड़'
                      : 'Farm Acreage: ${_acres.toStringAsFixed(1)} Acres',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: SmartSoilTheme.textDark,
                  ),
                ),
                Wrap(
                  spacing: 6,
                  children: [1.0, 2.0, 5.0].map((preset) {
                    final selected = (_acres - preset).abs() < 0.05;
                    return ChoiceChip(
                      label: Text('${preset.toStringAsFixed(0)} ac',
                          style: const TextStyle(fontSize: 11)),
                      selected: selected,
                      visualDensity: VisualDensity.compact,
                      onSelected: (_) => setState(() => _acres = preset),
                    );
                  }).toList(),
                ),
              ],
            ),
            Slider(
              value: _acres,
              min: 0.5,
              max: 10.0,
              divisions: 19,
              activeColor: SmartSoilTheme.forestGreen,
              label: '${_acres.toStringAsFixed(1)} acres',
              onChanged: (v) => setState(() => _acres = v),
            ),
            if (plan.isSoilBalanced)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppTheme.statusOptimal.withOpacity(0.08),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: AppTheme.statusOptimal.withOpacity(0.25),
                  ),
                ),
                child: Text(
                  widget.isHindi
                      ? 'सभी मुख्य पोषक तत्व (N, P, K और pH) इस फसल के लिए संतुलित हैं। अतिरिक्त रासायनिक खाद की आवश्यकता नहीं है।'
                      : 'All macronutrients (N, P, K & pH) meet optimal crop targets. No synthetic amendment dose required.',
                  style: const TextStyle(
                    fontSize: 12,
                    color: SmartSoilTheme.textDark,
                  ),
                ),
              )
            else
              ...plan.items.map(_buildDoseTile),
          ],
        ),
      ),
    );
  }

  Widget _buildDoseTile(FertilizerDoseItem item) {
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: SmartSoilTheme.creamBackground,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.black.withOpacity(0.06)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  widget.isHindi ? item.nameHi : item.nameEn,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: SmartSoilTheme.textDark,
                  ),
                ),
              ),
              Text(
                '${item.totalKg.toStringAsFixed(1)} kg (${item.kgPerAcre.toStringAsFixed(1)} kg/ac)',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: SmartSoilTheme.forestGreen,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            item.nutrientTarget,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: SmartSoilTheme.textMuted,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            widget.isHindi ? item.timingHi : item.timingEn,
            style: const TextStyle(
              fontSize: 11.5,
              color: SmartSoilTheme.textDark,
              height: 1.3,
            ),
          ),
        ],
      ),
    );
  }
}
