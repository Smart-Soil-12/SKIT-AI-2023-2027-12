import '../../data/models/crop_recommendation_model.dart';
import '../../data/models/weather_forecast_model.dart';
import '../../domain/models/soil_reading.dart';

enum NutrientAlignmentStatus { optimal, deficit, excess }

/// Breakdown of a single soil parameter compared against crop optimal bounds.
class SoilNutrientBreakdown {
  final String labelEn;
  final String labelHi;
  final String unit;
  final double currentValue;
  final double minOptimal;
  final double maxOptimal;
  final NutrientAlignmentStatus status;

  const SoilNutrientBreakdown({
    required this.labelEn,
    required this.labelHi,
    required this.unit,
    required this.currentValue,
    required this.minOptimal,
    required this.maxOptimal,
    required this.status,
  });

  double get targetMid => (minOptimal + maxOptimal) / 2.0;

  double get deficitAmount =>
      currentValue < minOptimal ? (minOptimal - currentValue) : 0.0;

  double get progressRatio {
    if (maxOptimal <= 0) return 0.5;
    return (currentValue / maxOptimal).clamp(0.05, 1.0).toDouble();
  }
}

enum IrrigationAction {
  haltWaterlogged,
  deferRainExpected,
  urgentIrrigate,
  scheduleIrrigate,
  optimal,
}

/// Actionable irrigation guidance derived from soil moisture, crop target, and rainfall.
class IrrigationAdvisory {
  final IrrigationAction action;
  final double currentMoisturePct;
  final double targetMoisturePct;
  final double rainfallForecastMm;
  final double recommendedDepthMm;
  final String summaryEn;
  final String summaryHi;

  const IrrigationAdvisory({
    required this.action,
    required this.currentMoisturePct,
    required this.targetMoisturePct,
    required this.rainfallForecastMm,
    required this.recommendedDepthMm,
    required this.summaryEn,
    required this.summaryHi,
  });

  bool get needsPumpOn =>
      action == IrrigationAction.urgentIrrigate ||
      action == IrrigationAction.scheduleIrrigate;
}

/// Single fertilizer / soil amendment dose recommendation.
class FertilizerDoseItem {
  final String nameEn;
  final String nameHi;
  final String nutrientTarget;
  final double kgPerAcre;
  final double totalKg;
  final String timingEn;
  final String timingHi;

  const FertilizerDoseItem({
    required this.nameEn,
    required this.nameHi,
    required this.nutrientTarget,
    required this.kgPerAcre,
    required this.totalKg,
    required this.timingEn,
    required this.timingHi,
  });
}

/// Complete fertilizer & pH amendment plan for a farmer's field area.
class FertilizerDosagePlan {
  final String cropName;
  final double farmAcres;
  final List<FertilizerDoseItem> items;
  final bool isSoilBalanced;

  const FertilizerDosagePlan({
    required this.cropName,
    required this.farmAcres,
    required this.items,
    required this.isSoilBalanced,
  });

  double get totalFertilizerKg =>
      items.fold<double>(0.0, (sum, item) => sum + item.totalKg);
}

/// Structured output from Sprint 9's Soil Analyst Agent.
class SoilAnalystReport {
  final int healthScore;
  final String statusEn;
  final String statusHi;
  final List<String> findingsEn;
  final List<String> findingsHi;

  const SoilAnalystReport({
    required this.healthScore,
    required this.statusEn,
    required this.statusHi,
    required this.findingsEn,
    required this.findingsHi,
  });

  factory SoilAnalystReport.fromJson(Map<String, dynamic> json) {
    final findingsEnRaw =
        (json['findings_en'] ?? json['findings']) as List<dynamic>? ?? const [];
    final findingsHiRaw =
        (json['findings_hi'] ?? json['findings']) as List<dynamic>? ?? const [];
    return SoilAnalystReport(
      healthScore: (json['health_score'] as num?)?.round().clamp(0, 100) ?? 75,
      statusEn: json['status_en']?.toString() ??
          json['status']?.toString() ??
          'Soil Analysis Ready',
      statusHi: json['status_hi']?.toString() ??
          json['status']?.toString() ??
          'मृदा विश्लेषण तैयार',
      findingsEn: findingsEnRaw.map((e) => e.toString()).toList(),
      findingsHi: findingsHiRaw.map((e) => e.toString()).toList(),
    );
  }
}

/// Structured output from Sprint 9's Weather Planner Agent.
class WeatherPlannerReport {
  final WeatherRiskLevel riskLevel;
  final String outlookEn;
  final String outlookHi;
  final String windowAdviceEn;
  final String windowAdviceHi;

  const WeatherPlannerReport({
    required this.riskLevel,
    required this.outlookEn,
    required this.outlookHi,
    required this.windowAdviceEn,
    required this.windowAdviceHi,
  });

  factory WeatherPlannerReport.fromJson(Map<String, dynamic> json) {
    final rawRisk = (json['risk_level']?.toString() ?? 'low').toLowerCase();
    final risk = rawRisk == 'high'
        ? WeatherRiskLevel.high
        : rawRisk == 'moderate'
            ? WeatherRiskLevel.moderate
            : WeatherRiskLevel.low;

    return WeatherPlannerReport(
      riskLevel: risk,
      outlookEn: json['outlook_en']?.toString() ??
          json['outlook']?.toString() ??
          'Weather conditions stable.',
      outlookHi: json['outlook_hi']?.toString() ??
          json['outlook']?.toString() ??
          'मौसम की स्थिति स्थिर है।',
      windowAdviceEn: json['window_advice_en']?.toString() ??
          json['window_advice']?.toString() ??
          'Maintain scheduled field operations.',
      windowAdviceHi: json['window_advice_hi']?.toString() ??
          json['window_advice']?.toString() ??
          'निर्धारित कृषि कार्य जारी रखें।',
    );
  }
}

/// Unified Sprint 9 Multi-Agent Insight Bundle (Soil Analyst + Weather Planner).
class MultiAgentInsightBundle {
  final SoilAnalystReport soilAnalyst;
  final WeatherPlannerReport weatherPlanner;
  final String topCropName;
  final DateTime generatedAt;
  final bool isFromCloudAgent;

  const MultiAgentInsightBundle({
    required this.soilAnalyst,
    required this.weatherPlanner,
    required this.topCropName,
    required this.generatedAt,
    this.isFromCloudAgent = false,
  });

  factory MultiAgentInsightBundle.fromJson(
    Map<String, dynamic> json, {
    bool isFromCloudAgent = true,
  }) {
    final soilJson = json['soil_analyst'] as Map<String, dynamic>? ?? const {};
    final weatherJson =
        json['weather_planner'] as Map<String, dynamic>? ?? const {};
    return MultiAgentInsightBundle(
      soilAnalyst: SoilAnalystReport.fromJson(soilJson),
      weatherPlanner: WeatherPlannerReport.fromJson(weatherJson),
      topCropName: json['top_crop']?.toString() ?? 'Wheat',
      generatedAt: DateTime.tryParse(json['generated_at']?.toString() ?? '') ??
          DateTime.now(),
      isFromCloudAgent: isFromCloudAgent,
    );
  }
}

/// Pure-Dart precision agronomy engine backing Sprint 8 (Soil Health,
/// Recommendation, Irrigation, Fertilizers) and Sprint 9 (AI Agent Cards).
class AgronomicAdvisoryService {
  const AgronomicAdvisoryService();

  static const CropOptimalConditions defaultConditions = CropOptimalConditions(
    minN: 60.0,
    maxN: 110.0,
    minP: 30.0,
    maxP: 60.0,
    minK: 40.0,
    maxK: 180.0,
    minPh: 6.0,
    maxPh: 7.5,
    minTemp: 18.0,
    maxTemp: 32.0,
    minHumidity: 45.0,
    maxHumidity: 80.0,
    minRainfall: 60.0,
    maxRainfall: 160.0,
  );

  /// Evaluates Moisture, pH, N, P, and K alignment against optimal crop bounds.
  List<SoilNutrientBreakdown> evaluateSoilBreakdown({
    required SoilReading reading,
    CropOptimalConditions? target,
    double targetMoistureMin = 45.0,
    double targetMoistureMax = 75.0,
  }) {
    final opt = target ?? defaultConditions;
    return [
      _buildItem('Soil Moisture', 'मिट्टी की नमी', '%',
          reading.moisture ?? 55.0, targetMoistureMin, targetMoistureMax),
      _buildItem('Soil pH', 'मृदा पीएच', 'pH', reading.ph ?? 6.8, opt.minPh,
          opt.maxPh),
      _buildItem('Nitrogen (N)', 'नाइट्रोजन (N)', 'mg/kg',
          reading.nitrogen ?? 80.0, opt.minN, opt.maxN),
      _buildItem('Phosphorus (P)', 'फास्फोरस (P)', 'mg/kg',
          reading.phosphorus ?? 40.0, opt.minP, opt.maxP),
      _buildItem('Potassium (K)', 'पोटेशियम (K)', 'mg/kg',
          reading.potassium ?? 150.0, opt.minK, opt.maxK),
    ];
  }

  SoilNutrientBreakdown _buildItem(
    String en,
    String hi,
    String unit,
    double value,
    double minOpt,
    double maxOpt,
  ) {
    final status = value < minOpt
        ? NutrientAlignmentStatus.deficit
        : value > maxOpt
            ? NutrientAlignmentStatus.excess
            : NutrientAlignmentStatus.optimal;
    return SoilNutrientBreakdown(
      labelEn: en,
      labelHi: hi,
      unit: unit,
      currentValue: value,
      minOptimal: minOpt,
      maxOptimal: maxOpt,
      status: status,
    );
  }

  /// Calculates irrigation action using live soil moisture and 16-day forecast rainfall.
  IrrigationAdvisory evaluateIrrigation({
    required SoilReading reading,
    required WeatherForecastModel weather,
    CropRecommendationItem? selectedCrop,
    double? customTargetMoisturePct,
  }) {
    final moisture = reading.moisture ?? 55.0;
    final rain = weather.rainfall;
    final cropDefaultTarget =
        (selectedCrop?.optimalConditions.minRainfall ?? 100.0) > 160.0
            ? 68.0
            : 55.0;
    final target = customTargetMoisturePct ?? cropDefaultTarget;
    final deficit = (target - moisture).clamp(0.0, 60.0);

    if (moisture >= 80.0) {
      return IrrigationAdvisory(
        action: IrrigationAction.haltWaterlogged,
        currentMoisturePct: moisture,
        targetMoisturePct: target,
        rainfallForecastMm: rain,
        recommendedDepthMm: 0.0,
        summaryEn:
            'Root-zone waterlogged (${moisture.toStringAsFixed(0)}%). Halt pump and clear field drainage.',
        summaryHi:
            'जड़ क्षेत्र में जलभराव (${moisture.toStringAsFixed(0)}%)। पंप बंद रखें और जल निकासी सुनिश्चित करें।',
      );
    }

    if (moisture < target - 5.0 && rain >= 25.0) {
      return IrrigationAdvisory(
        action: IrrigationAction.deferRainExpected,
        currentMoisturePct: moisture,
        targetMoisturePct: target,
        rainfallForecastMm: rain,
        recommendedDepthMm: 0.0,
        summaryEn:
            'Moisture below target, but ${rain.toStringAsFixed(1)} mm rainfall forecast. Defer irrigation to conserve water.',
        summaryHi:
            'नमी लक्ष्य से कम है, लेकिन ${rain.toStringAsFixed(1)} mm बारिश का अनुमान है। पानी बचाने के लिए सिंचाई टालें।',
      );
    }

    if (moisture < 35.0 || deficit >= 18.0) {
      final depth = double.parse((deficit * 1.4).clamp(15.0, 50.0).toStringAsFixed(1));
      return IrrigationAdvisory(
        action: IrrigationAction.urgentIrrigate,
        currentMoisturePct: moisture,
        targetMoisturePct: target,
        rainfallForecastMm: rain,
        recommendedDepthMm: depth,
        summaryEn:
            'Critical moisture stress (${moisture.toStringAsFixed(0)}%). Irrigate ~$depth mm immediately.',
        summaryHi:
            'गंभीर नमी की कमी (${moisture.toStringAsFixed(0)}%)। तुरंत ~$depth mm सिंचाई करें।',
      );
    }

    if (moisture < target - 4.0) {
      final depth = double.parse((deficit * 1.1).clamp(8.0, 28.0).toStringAsFixed(1));
      return IrrigationAdvisory(
        action: IrrigationAction.scheduleIrrigate,
        currentMoisturePct: moisture,
        targetMoisturePct: target,
        rainfallForecastMm: rain,
        recommendedDepthMm: depth,
        summaryEn:
            'Moderate deficit vs ${target.toStringAsFixed(0)}% target. Schedule ~$depth mm drip cycle.',
        summaryHi:
            'लक्ष्य (${target.toStringAsFixed(0)}%) से थोड़ी कम नमी। ~$depth mm की हल्की सिंचाई तय करें।',
      );
    }

    return IrrigationAdvisory(
      action: IrrigationAction.optimal,
      currentMoisturePct: moisture,
      targetMoisturePct: target,
      rainfallForecastMm: rain,
      recommendedDepthMm: 0.0,
      summaryEn:
          'Moisture is optimal (${moisture.toStringAsFixed(0)}%) for root nutrient uptake.',
      summaryHi:
          'जड़ों के पोषण अवशोषण के लिए मिट्टी की नमी (${moisture.toStringAsFixed(0)}%) बिल्कुल संतुलित है।',
    );
  }

  /// Calculates precise Urea, DAP, MOP & Lime/Gypsum doses per acre and total farm size.
  FertilizerDosagePlan calculateFertilizerPlan({
    required SoilReading reading,
    CropRecommendationItem? selectedCrop,
    double farmAcres = 1.0,
  }) {
    final opt = selectedCrop?.optimalConditions ?? defaultConditions;
    final cropLabel = selectedCrop?.cropName ?? 'Balanced Crop';
    final acres = farmAcres.clamp(0.25, 100.0);

    final n = reading.nitrogen ?? 80.0;
    final p = reading.phosphorus ?? 40.0;
    final k = reading.potassium ?? 150.0;
    final ph = reading.ph ?? 6.8;

    final items = <FertilizerDoseItem>[];

    if (n < opt.minN) {
      final deficit = opt.minN - n;
      // Urea is 46% N; calibrated field rate ~ 0.9 kg Urea per mg/kg deficit + 12 kg base
      final perAcre = _round1((deficit * 0.85 + 12.0).clamp(15.0, 65.0));
      items.add(FertilizerDoseItem(
        nameEn: 'Urea (46% N)',
        nameHi: 'यूरिया (46% नाइट्रोजन)',
        nutrientTarget: 'N Deficit: ${deficit.round()} mg/kg',
        kgPerAcre: perAcre,
        totalKg: _round1(perAcre * acres),
        timingEn: 'Apply 50% basal at sowing and 50% top-dressing after 25 days.',
        timingHi: '50% बुवाई के समय और 50% 25 दिन बाद छिड़काव करें।',
      ));
    }

    if (p < opt.minP) {
      final deficit = opt.minP - p;
      // DAP supplies 46% P2O5
      final perAcre = _round1((deficit * 0.75 + 10.0).clamp(12.0, 50.0));
      items.add(FertilizerDoseItem(
        nameEn: 'DAP (18-46-0)',
        nameHi: 'डी.ए.पी. (DAP खाद)',
        nutrientTarget: 'P Deficit: ${deficit.round()} mg/kg',
        kgPerAcre: perAcre,
        totalKg: _round1(perAcre * acres),
        timingEn: 'Drill into root zone strictly as basal dose during sowing.',
        timingHi: 'बुवाई के समय जड़ों के पास बेसल खुराक के रूप में डालें।',
      ));
    }

    if (k < opt.minK) {
      final deficit = opt.minK - k;
      // MOP supplies 60% K2O
      final perAcre = _round1((deficit * 0.45 + 8.0).clamp(10.0, 45.0));
      items.add(FertilizerDoseItem(
        nameEn: 'MOP (Muriate of Potash)',
        nameHi: 'पोटाश (MOP 60% K)',
        nutrientTarget: 'K Deficit: ${deficit.round()} mg/kg',
        kgPerAcre: perAcre,
        totalKg: _round1(perAcre * acres),
        timingEn: 'Apply evenly at land preparation to boost drought resilience.',
        timingHi: 'खेत की तैयारी के समय समान रूप से मिट्टी में मिलाएं।',
      ));
    }

    if (ph < opt.minPh) {
      final gap = opt.minPh - ph;
      final perAcre = _round1((gap * 140.0).clamp(60.0, 300.0));
      items.add(FertilizerDoseItem(
        nameEn: 'Agricultural Lime (CaCO3)',
        nameHi: 'कृषि चूना (CaCO3)',
        nutrientTarget: 'Acidic pH ${ph.toStringAsFixed(1)} -> ${opt.minPh.toStringAsFixed(1)}',
        kgPerAcre: perAcre,
        totalKg: _round1(perAcre * acres),
        timingEn: 'Broadcast and plough 2 weeks prior to sowing to neutralize acidity.',
        timingHi: 'बुवाई से 2 सप्ताह पहले खेत में मिलाकर अम्लता कम करें।',
      ));
    } else if (ph > opt.maxPh) {
      final gap = ph - opt.maxPh;
      final perAcre = _round1((gap * 120.0).clamp(50.0, 250.0));
      items.add(FertilizerDoseItem(
        nameEn: 'Agricultural Gypsum',
        nameHi: 'जिप्सम (Gypsum)',
        nutrientTarget: 'Alkaline pH ${ph.toStringAsFixed(1)} -> ${opt.maxPh.toStringAsFixed(1)}',
        kgPerAcre: perAcre,
        totalKg: _round1(perAcre * acres),
        timingEn: 'Incorporate with farmyard manure and light irrigation.',
        timingHi: 'गोबर की खाद और हल्की सिंचाई के साथ मिट्टी में मिलाएं।',
      ));
    }

    return FertilizerDosagePlan(
      cropName: cropLabel,
      farmAcres: acres,
      items: items,
      isSoilBalanced: items.isEmpty,
    );
  }

  /// Synthesizes Sprint 9 Soil Analyst & Weather Planner agent outputs.
  MultiAgentInsightBundle buildAgentInsights({
    required SoilReading reading,
    required WeatherForecastModel weather,
    CropRecommendationItem? topCrop,
  }) {
    final score = reading.healthScore;
    final statusEn = score >= 80
        ? 'Healthy Soil Chemistry'
        : score >= 55
            ? 'Moderate Nutrient Imbalance'
            : 'Critical Soil Intervention Needed';
    final statusHi = score >= 80
        ? 'स्वस्थ मृदा रसायन'
        : score >= 55
            ? 'मध्यम पोषक असंतुलन'
            : 'तत्काल मृदा सुधार आवश्यक';

    final findingsEn = <String>[];
    final findingsHi = <String>[];

    final n = reading.nitrogen ?? 80.0;
    final p = reading.phosphorus ?? 40.0;
    final k = reading.potassium ?? 150.0;
    final ph = reading.ph ?? 6.8;

    if (n < 50) {
      findingsEn.add('Nitrogen low (${n.round()} mg/kg): split Urea dose needed.');
      findingsHi.add('नाइट्रोजन कम (${n.round()} mg/kg): यूरिया की खुराक आवश्यक।');
    } else {
      findingsEn.add('Nitrogen adequate (${n.round()} mg/kg) for foliar growth.');
      findingsHi.add('नाइट्रोजन पर्याप्त (${n.round()} mg/kg) है।');
    }

    if (ph < 6.0 || ph > 7.8) {
      findingsEn.add('Sub-optimal pH (${ph.toStringAsFixed(1)}): limits P/K uptake.');
      findingsHi.add('पीएच असंतुलित (${ph.toStringAsFixed(1)}): पोषक तत्व ग्रहण सीमित।');
    } else {
      findingsEn.add('Soil pH ${ph.toStringAsFixed(1)} maximizes P (${p.round()}) & K (${k.round()}) uptake.');
      findingsHi.add('पीएच ${ph.toStringAsFixed(1)} पर फास्फोरस और पोटाश आसानी से मिलते हैं।');
    }

    final irrigation = evaluateIrrigation(
      reading: reading,
      weather: weather,
      selectedCrop: topCrop,
    );

    final String outlookEn;
    final String outlookHi;
    switch (weather.riskLevel) {
      case WeatherRiskLevel.high:
        outlookEn =
            'Elevated fungal blight risk (${weather.humidity.round()}% RH, ${weather.temperature.toStringAsFixed(1)}°C). Avoid overhead watering.';
        outlookHi =
            'उच्च फफूंद जोखिम (${weather.humidity.round()}% नमी, ${weather.temperature.toStringAsFixed(1)}°C)। ऊपर से सिंचाई न करें।';
        break;
      case WeatherRiskLevel.moderate:
        outlookEn =
            '${weather.rainfall.toStringAsFixed(1)} mm 16-day forecast rainfall. Synchronize fertilizer after light showers.';
        outlookHi =
            'आगामी 16 दिनों में ${weather.rainfall.toStringAsFixed(1)} mm बारिश का अनुमान। हल्की बारिश के बाद खाद डालें।';
        break;
      case WeatherRiskLevel.low:
        outlookEn =
            'Favorable weather (${weather.temperature.toStringAsFixed(1)}°C, ${weather.humidity.round()}% RH) for sowing & spraying.';
        outlookHi =
            'बुवाई और छिड़काव के लिए मौसम (${weather.temperature.toStringAsFixed(1)}°C, ${weather.humidity.round()}% नमी) पूरी तरह अनुकूल है।';
        break;
    }

    return MultiAgentInsightBundle(
      soilAnalyst: SoilAnalystReport(
        healthScore: score,
        statusEn: statusEn,
        statusHi: statusHi,
        findingsEn: findingsEn,
        findingsHi: findingsHi,
      ),
      weatherPlanner: WeatherPlannerReport(
        riskLevel: weather.riskLevel,
        outlookEn: outlookEn,
        outlookHi: outlookHi,
        windowAdviceEn: irrigation.summaryEn,
        windowAdviceHi: irrigation.summaryHi,
      ),
      topCropName: topCrop?.cropName ?? 'Wheat',
      generatedAt: DateTime.now(),
    );
  }

  /// Packages live soil telemetry & weather forecast into a normalized
  /// context payload for backend multi-agent AI reasoning (`POST /api/ai/agents`).
  Map<String, dynamic> buildAgentContextPayload({
    required SoilReading reading,
    required WeatherForecastModel weather,
    CropRecommendationItem? topCrop,
    String locale = 'en',
  }) {
    return {
      'locale': locale == 'hi' ? 'hi' : 'en',
      'top_crop': topCrop?.cropName ?? 'Wheat',
      'soil': {
        'N': _round1(reading.nitrogen ?? 80.0),
        'P': _round1(reading.phosphorus ?? 40.0),
        'K': _round1(reading.potassium ?? 150.0),
        'pH': double.parse((reading.ph ?? 6.8).toStringAsFixed(2)),
        'moisture': _round1(reading.moisture ?? 55.0),
        'health_score': reading.healthScore,
      },
      'weather': {
        'temperature': _round1(weather.temperature),
        'humidity': _round1(weather.humidity),
        'rainfall': double.parse(weather.rainfall.toStringAsFixed(2)),
        'risk_level': weather.riskLevel.name,
      },
    };
  }

  static double _round1(double v) => double.parse(v.toStringAsFixed(1));
}
