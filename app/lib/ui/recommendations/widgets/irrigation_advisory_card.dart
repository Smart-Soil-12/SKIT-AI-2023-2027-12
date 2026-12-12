import 'package:flutter/material.dart';
import '../../../core/services/agronomic_advisory_service.dart';
import '../../../data/models/crop_recommendation_model.dart';
import '../../../data/models/weather_forecast_model.dart';
import '../../../domain/models/soil_reading.dart';
import '../../core/app_theme.dart';

/// Interactive Smart Irrigation Planner & Pump Control Card.
/// Combines live moisture (ESP32), 16-day rainfall forecast (Open-Meteo),
/// and selected crop demand for actionable field water management.
class IrrigationAdvisoryCard extends StatefulWidget {
  final SoilReading reading;
  final WeatherForecastModel weather;
  final CropRecommendationItem? selectedCrop;
  final bool isHindi;

  const IrrigationAdvisoryCard({
    super.key,
    required this.reading,
    required this.weather,
    this.selectedCrop,
    this.isHindi = false,
  });

  @override
  State<IrrigationAdvisoryCard> createState() => _IrrigationAdvisoryCardState();
}

class _IrrigationAdvisoryCardState extends State<IrrigationAdvisoryCard> {
  final AgronomicAdvisoryService _service = const AgronomicAdvisoryService();
  double _targetMoisture = 55.0;
  bool _manualPumpOverride = false;

  @override
  Widget build(BuildContext context) {
    final advisory = _service.evaluateIrrigation(
      reading: widget.reading,
      weather: widget.weather,
      selectedCrop: widget.selectedCrop,
      customTargetMoisturePct: _targetMoisture,
    );

    final badgeStyle = _styleForAction(advisory.action);
    final isPumpRunning =
        advisory.action != IrrigationAction.haltWaterlogged &&
            (_manualPumpOverride || advisory.needsPumpOn);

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
                          color: badgeStyle.color.withOpacity(0.12),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(
                          Icons.water_drop_rounded,
                          color: badgeStyle.color,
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
                                  ? 'स्मार्ट सिंचाई सलाहकार'
                                  : 'Smart Irrigation Advisory',
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                                color: SmartSoilTheme.textDark,
                              ),
                            ),
                            Text(
                              widget.isHindi
                                  ? 'वर्षा पूर्वानुमान + जड़ नमी'
                                  : 'Root Moisture + Rainfall Sync',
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
                const SizedBox(width: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: badgeStyle.color.withOpacity(0.14),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    widget.isHindi ? badgeStyle.labelHi : badgeStyle.labelEn,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: badgeStyle.color,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _buildStatBox(
                    widget.isHindi ? 'वर्तमान नमी' : 'Soil Moisture',
                    '${advisory.currentMoisturePct.toStringAsFixed(0)}%',
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _buildStatBox(
                    widget.isHindi ? 'बारिश अनुमान' : 'Forecast Rain',
                    '${advisory.rainfallForecastMm.toStringAsFixed(1)} mm',
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _buildStatBox(
                    widget.isHindi ? 'सिंचाई मात्रा' : 'Water Depth',
                    advisory.recommendedDepthMm > 0
                        ? '${advisory.recommendedDepthMm} mm'
                        : (widget.isHindi ? '0 mm (रोकें)' : '0 mm'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: badgeStyle.color.withOpacity(0.08),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: badgeStyle.color.withOpacity(0.25)),
              ),
              child: Text(
                widget.isHindi ? advisory.summaryHi : advisory.summaryEn,
                style: const TextStyle(
                  fontSize: 12,
                  color: SmartSoilTheme.textDark,
                  height: 1.35,
                ),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  widget.isHindi
                      ? 'लक्ष्य मिट्टी नमी: ${_targetMoisture.round()}%'
                      : 'Target Moisture Threshold: ${_targetMoisture.round()}%',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: SmartSoilTheme.textDark,
                  ),
                ),
                Text(
                  widget.selectedCrop?.cropName ?? 'Field',
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: SmartSoilTheme.forestGreen,
                  ),
                ),
              ],
            ),
            Slider(
              value: _targetMoisture,
              min: 40,
              max: 75,
              divisions: 7,
              activeColor: SmartSoilTheme.forestGreen,
              label: '${_targetMoisture.round()}%',
              onChanged: (v) => setState(() => _targetMoisture = v),
            ),
            const Divider(height: 12),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              title: Text(
                widget.isHindi ? 'सिंचाई पंप रिले' : 'Irrigation Pump Relay',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: SmartSoilTheme.textDark,
                ),
              ),
              subtitle: Text(
                isPumpRunning
                    ? (widget.isHindi
                        ? 'स्थिति: पंप चालू (सक्रिय सिंचाई)'
                        : 'Status: PUMP ON (Active Cycle)')
                    : (widget.isHindi
                        ? 'स्थिति: पंप बंद (स्टैंडबाय)'
                        : 'Status: PUMP OFF (Standby)'),
                style: TextStyle(
                  fontSize: 11.5,
                  color: isPumpRunning
                      ? AppTheme.statusOptimal
                      : SmartSoilTheme.textMuted,
                ),
              ),
              value: isPumpRunning,
              activeColor: SmartSoilTheme.forestGreen,
              onChanged: advisory.action == IrrigationAction.haltWaterlogged
                  ? null
                  : (val) => setState(() => _manualPumpOverride = val),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatBox(String label, String value) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: SmartSoilTheme.creamBackground,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.black.withOpacity(0.05)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 10, color: SmartSoilTheme.textMuted),
          ),
          const SizedBox(height: 3),
          Text(
            value,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.bold,
              color: SmartSoilTheme.textDark,
            ),
          ),
        ],
      ),
    );
  }

  _ActionBadgeStyle _styleForAction(IrrigationAction action) {
    switch (action) {
      case IrrigationAction.haltWaterlogged:
        return const _ActionBadgeStyle(
          color: AppTheme.statusCritical,
          labelEn: 'Halt Pump',
          labelHi: 'पंप रोकें',
        );
      case IrrigationAction.deferRainExpected:
        return const _ActionBadgeStyle(
          color: Colors.blue,
          labelEn: 'Rain Pause',
          labelHi: 'बारिश प्रतीक्षा',
        );
      case IrrigationAction.urgentIrrigate:
        return const _ActionBadgeStyle(
          color: AppTheme.statusCritical,
          labelEn: 'Urgent Cycle',
          labelHi: 'तत्काल सिंचाई',
        );
      case IrrigationAction.scheduleIrrigate:
        return const _ActionBadgeStyle(
          color: AppTheme.statusWarning,
          labelEn: 'Schedule Drip',
          labelHi: 'सिंचाई तय करें',
        );
      case IrrigationAction.optimal:
        return const _ActionBadgeStyle(
          color: AppTheme.statusOptimal,
          labelEn: 'Optimal',
          labelHi: 'संतुलित',
        );
    }
  }
}

class _ActionBadgeStyle {
  final Color color;
  final String labelEn;
  final String labelHi;

  const _ActionBadgeStyle({
    required this.color,
    required this.labelEn,
    required this.labelHi,
  });
}
