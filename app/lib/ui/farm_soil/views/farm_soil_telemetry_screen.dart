import 'package:flutter/material.dart';
import '../../core/app_theme.dart';
import '../../core/backend_status_banner.dart';
import '../../../core/state/smart_soil_scope.dart';
import '../../dashboard/widgets/soil_health_gauge_card.dart';
import '../../dashboard/widgets/sensor_metric_card.dart';
import '../../dashboard/widgets/soil_telemetry_trend_card.dart';
import '../../recommendations/widgets/irrigation_advisory_card.dart';

/// Full Multi-Sensor Farm Telemetry & IoT Node Screen.
class FarmSoilTelemetryScreen extends StatelessWidget {
  const FarmSoilTelemetryScreen({super.key});

  Future<void> _syncTelemetryAndCrops(SmartSoilScope scope) async {
    await Future.wait([
      scope.dashboard.refreshData(farmerId: scope.activeFarmerId),
      scope.telemetryRepo.fetchHistoricalTimeSeries(scope.activeFarmerId),
      scope.cropVm.refreshFromLatestCloud(scope.activeFarmerId),
    ]);
  }

  Future<void> _showDevicePairingDialog(
    BuildContext context,
    SmartSoilScope scope,
  ) async {
    final deviceController = TextEditingController();
    final codeController = TextEditingController();
    final isHindi = scope.language.currentLocale == 'hi';

    await showDialog<void>(
      context: context,
      builder: (dialogCtx) {
        String? statusMessage;
        bool isError = false;
        bool isSubmitting = false;

        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            return AlertDialog(
              title: Text(
                isHindi ? 'ESP32 सेंसर नोड जोड़ें' : 'Pair ESP32 Sensor Node',
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: deviceController,
                    decoration: const InputDecoration(
                      labelText: 'Device ID',
                      hintText: 'e.g. ESP32_SAMPLE_001',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: codeController,
                    obscureText: true,
                    decoration: const InputDecoration(
                      labelText: 'Pairing Code',
                      hintText: 'Enter node pairing code',
                    ),
                  ),
                  if (statusMessage != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      statusMessage!,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: isError
                            ? AppTheme.statusCritical
                            : AppTheme.statusOptimal,
                      ),
                    ),
                  ],
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogCtx).pop(),
                  child: Text(isHindi ? 'बंद करें' : 'Close'),
                ),
                ElevatedButton(
                  onPressed: isSubmitting
                      ? null
                      : () async {
                          final devId = deviceController.text.trim();
                          final code = codeController.text.trim();
                          if (devId.isEmpty || code.isEmpty) {
                            setDialogState(() {
                              isError = true;
                              statusMessage =
                                  'Enter both Device ID and Pairing Code.';
                            });
                            return;
                          }

                          setDialogState(() {
                            isSubmitting = true;
                            statusMessage = null;
                          });
                          final ok = await scope.onPairDevice(
                            deviceId: devId,
                            pairingCode: code,
                          );
                          setDialogState(() {
                            isSubmitting = false;
                            if (ok) {
                              isError = false;
                              statusMessage = 'Paired $devId (paired)';
                            } else {
                              isError = true;
                              statusMessage =
                                  scope.backendClient.readableErrorMessage ??
                                      scope.backendClient.lastError?.message ??
                                      'Pairing queued in offline simulation mode.';
                            }
                          });
                        },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: SmartSoilTheme.forestGreen,
                    foregroundColor: Colors.white,
                  ),
                  child: Text(isHindi ? 'जोड़ें' : 'Pair Node'),
                ),
              ],
            );
          },
        );
      },
    );
    deviceController.dispose();
    codeController.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scope = SmartSoilScope.of(context);
    final lang = scope.language;
    final vm = scope.dashboard;
    final reading = vm.reading;

    return RefreshIndicator(
      onRefresh: () => _syncTelemetryAndCrops(scope),
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          BackendStatusBanner(onRetry: () => _syncTelemetryAndCrops(scope)),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.black.withOpacity(0.06)),
            ),
            child: Row(
              children: [
                Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    color: vm.isSimulated
                        ? SmartSoilTheme.warningOrange
                        : SmartSoilTheme.emeraldGreen,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        lang.tr('device_status'),
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: SmartSoilTheme.textDark,
                        ),
                      ),
                      Text(
                        '${vm.deviceId} • ${vm.isSimulated ? lang.tr('simulated_badge') : lang.tr('status_online')}',
                        style: const TextStyle(
                          fontSize: 11,
                          color: SmartSoilTheme.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.link_rounded, color: SmartSoilTheme.forestGreen),
                  tooltip: lang.tr('pair_device'),
                  onPressed: () => _showDevicePairingDialog(context, scope),
                ),
                IconButton(
                  icon: const Icon(Icons.cloud_sync_rounded, color: SmartSoilTheme.forestGreen),
                  tooltip: 'Sync Live Cloud Telemetry',
                  onPressed: vm.isLoading ? null : () => _syncTelemetryAndCrops(scope),
                ),
                PopupMenuButton<String>(
                  icon: const Icon(Icons.science_outlined, color: SmartSoilTheme.forestGreen),
                  tooltip: 'Viva Simulation Scenarios',
                  onSelected: (s) => vm.selectScenario(s),
                  itemBuilder: (_) => [
                    PopupMenuItem(
                      value: 'Optimal Agronomic Soil',
                      child: Text(lang.tr('scenario_optimal')),
                    ),
                    PopupMenuItem(
                      value: 'Acidic Drought Alert',
                      child: Text(lang.tr('scenario_drought')),
                    ),
                    PopupMenuItem(
                      value: 'Waterlogged & High NPK',
                      child: Text(lang.tr('scenario_waterlogged')),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          if (scope.pairedDevices.isNotEmpty) ...[
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${lang.tr('paired_devices')} (${scope.pairedDevices.length})',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: scope.pairedDevices.map((dev) {
                        final isSelected = dev.deviceId == vm.deviceId;
                        return ActionChip(
                          avatar: Icon(
                            isSelected ? Icons.verified_rounded : Icons.memory_rounded,
                            size: 16,
                            color: SmartSoilTheme.forestGreen,
                          ),
                          label: Text('${dev.deviceId} (${dev.status})'),
                          onPressed: () =>
                              scope.onVerifyDeviceOwnership(dev.deviceId),
                        );
                      }).toList(),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
          ],
          SoilHealthGaugeCard(viewModel: vm),
          const SizedBox(height: 14),
          SoilTelemetryTrendCard(
            historicalData: scope.telemetryRepo.buildTrendSeries(scope.activeFarmerId),
          ),
          const SizedBox(height: 14),
          IrrigationAdvisoryCard(
            reading: reading,
            weather: scope.weather.forecast,
            selectedCrop:
                scope.cropVm.top3Crops.isNotEmpty ? scope.cropVm.top3Crops.first : null,
            isHindi: lang.currentLocale == 'hi',
          ),
          const SizedBox(height: 14),
          SensorMetricCard(
            title: lang.tr('soil_moisture'),
            formattedValue: reading.formattedMoisture,
            status: reading.moistureStatus,
            icon: Icons.water_drop_outlined,
            referenceRange: '40 - 70 %',
            subtitle: 'Target: 50-70%',
          ),
          const SizedBox(height: 10),
          SensorMetricCard(
            title: lang.tr('soil_ph'),
            formattedValue: reading.formattedPh,
            status: reading.phStatus,
            icon: Icons.science_outlined,
            referenceRange: '6.0 - 7.5 pH',
            subtitle: 'Target: 6.5-7.0',
          ),
          const SizedBox(height: 10),
          SensorMetricCard(
            title: lang.tr('nitrogen'),
            formattedValue: reading.formattedNitrogen,
            status: reading.nitrogenStatus,
            icon: Icons.grass_outlined,
            referenceRange: '50 - 140 mg/kg',
            subtitle: 'Soil Nitrate Pool',
          ),
          const SizedBox(height: 10),
          SensorMetricCard(
            title: lang.tr('phosphorus'),
            formattedValue: reading.formattedPhosphorus,
            status: reading.phosphorusStatus,
            icon: Icons.bubble_chart_outlined,
            referenceRange: '20 - 50 mg/kg',
            subtitle: 'Available Phosphate',
          ),
          const SizedBox(height: 10),
          SensorMetricCard(
            title: lang.tr('potassium'),
            formattedValue: reading.formattedPotassium,
            status: reading.potassiumStatus,
            icon: Icons.shield_outlined,
            referenceRange: '100 - 250 mg/kg',
            subtitle: 'Available Potash',
          ),
          const SizedBox(height: 10),
          SensorMetricCard(
            title: lang.tr('climate'),
            formattedValue: '${reading.formattedTemperature} • ${reading.formattedHumidity}',
            status: reading.temperatureStatus,
            icon: Icons.thermostat_outlined,
            referenceRange: '18 - 30 °C',
            subtitle: 'ESP32 Ambient Probes',
          ),
          const SizedBox(height: 20),
        ],
      ),
    );
  }
}
