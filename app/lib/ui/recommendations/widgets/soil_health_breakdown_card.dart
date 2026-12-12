import 'package:flutter/material.dart';
import '../../../core/services/agronomic_advisory_service.dart';
import '../../core/app_theme.dart';

/// Displays live field Moisture, pH, and NPK against the selected crop's optimal range.
class SoilHealthBreakdownCard extends StatelessWidget {
  final String cropName;
  final int healthScore;
  final List<SoilNutrientBreakdown> breakdown;
  final bool isHindi;

  const SoilHealthBreakdownCard({
    super.key,
    required this.cropName,
    required this.healthScore,
    required this.breakdown,
    this.isHindi = false,
  });

  @override
  Widget build(BuildContext context) {
    final scoreColor = healthScore >= 80
        ? AppTheme.statusOptimal
        : healthScore >= 55
            ? AppTheme.statusWarning
            : AppTheme.statusCritical;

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
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isHindi
                            ? 'मृदा स्वास्थ्य और पोषक लक्ष्य'
                            : 'Soil Health & Nutrient Target Fit',
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                          color: SmartSoilTheme.textDark,
                        ),
                      ),
                      Text(
                        isHindi
                            ? 'चयनित फसल: $cropName'
                            : 'Compared vs. $cropName Optimal Bounds',
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: SmartSoilTheme.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: scoreColor.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    'Score $healthScore/100',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: scoreColor,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            ...breakdown.map((item) => _buildRow(item)),
          ],
        ),
      ),
    );
  }

  Widget _buildRow(SoilNutrientBreakdown item) {
    final statusColor = item.status == NutrientAlignmentStatus.optimal
        ? AppTheme.statusOptimal
        : item.status == NutrientAlignmentStatus.deficit
            ? AppTheme.statusCritical
            : AppTheme.statusWarning;
    final statusLabel = item.status == NutrientAlignmentStatus.optimal
        ? (isHindi ? 'इष्टतम' : 'Optimal')
        : item.status == NutrientAlignmentStatus.deficit
            ? (isHindi ? 'कमी' : 'Deficit')
            : (isHindi ? 'अधिक' : 'Excess');

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                isHindi ? item.labelHi : item.labelEn,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: SmartSoilTheme.textDark,
                ),
              ),
              Row(
                children: [
                  Text(
                    '${item.currentValue.toStringAsFixed(1)} ${item.unit}',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: statusColor.withOpacity(0.12),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      statusLabel,
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: statusColor,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 5),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: item.progressRatio,
              minHeight: 7,
              backgroundColor: Colors.grey.shade200,
              valueColor: AlwaysStoppedAnimation<Color>(statusColor),
            ),
          ),
          const SizedBox(height: 3),
          Text(
            'Target: ${item.minOptimal.toStringAsFixed(1)} – ${item.maxOptimal.toStringAsFixed(1)} ${item.unit}',
            style: const TextStyle(fontSize: 10.5, color: SmartSoilTheme.textMuted),
          ),
        ],
      ),
    );
  }
}
