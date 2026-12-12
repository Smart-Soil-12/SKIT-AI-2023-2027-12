import 'cloud_soil_record_model.dart';
import 'crop_recommendation_model.dart';
import 'weather_forecast_model.dart';

/// Farmer profile returned by `GET /api/farmer/profile` and
/// `POST /api/farmer/profile/initialize` (`FarmerProfileResponse`).
class FarmerProfileModel {
  final String uid;
  final String farmerId;
  final String? email;

  const FarmerProfileModel({
    required this.uid,
    required this.farmerId,
    this.email,
  });

  factory FarmerProfileModel.fromJson(Map<String, dynamic> json) {
    return FarmerProfileModel(
      uid: json['uid']?.toString() ?? '',
      farmerId: json['farmer_id']?.toString() ?? '',
      email: json['email']?.toString(),
    );
  }

  Map<String, dynamic> toJson() => {
        'uid': uid,
        'farmer_id': farmerId,
        'email': email,
      };
}

/// Hardware node metadata returned by `/api/devices` and `/api/devices/pair`.
class PairedDeviceModel {
  final String deviceId;
  final String ownerUid;
  final String farmerId;
  final String status;
  final DateTime? createdAt;
  final DateTime? pairedAt;

  const PairedDeviceModel({
    required this.deviceId,
    required this.ownerUid,
    required this.farmerId,
    required this.status,
    this.createdAt,
    this.pairedAt,
  });

  bool get isPaired => status.toLowerCase() == 'paired';

  factory PairedDeviceModel.fromJson(Map<String, dynamic> json) {
    return PairedDeviceModel(
      deviceId: json['device_id']?.toString() ?? '',
      ownerUid: json['owner_uid']?.toString() ?? '',
      farmerId: json['farmer_id']?.toString() ?? '',
      status: json['status']?.toString() ?? 'unknown',
      createdAt: _parseOptionalDate(json['created_at']),
      pairedAt: _parseOptionalDate(json['paired_at']),
    );
  }

  Map<String, dynamic> toJson() => {
        'device_id': deviceId,
        'owner_uid': ownerUid,
        'farmer_id': farmerId,
        'status': status,
        if (createdAt != null) 'created_at': createdAt!.toIso8601String(),
        if (pairedAt != null) 'paired_at': pairedAt!.toIso8601String(),
      };

  static DateTime? _parseOptionalDate(dynamic value) {
    if (value == null) return null;
    return DateTime.tryParse(value.toString());
  }
}

/// Ownership verification payload from `GET /api/devices/{device_id}/ownership`.
class DeviceOwnershipStatus {
  final String deviceId;
  final bool isOwner;

  const DeviceOwnershipStatus({
    required this.deviceId,
    required this.isOwner,
  });

  factory DeviceOwnershipStatus.fromJson(Map<String, dynamic> json) {
    return DeviceOwnershipStatus(
      deviceId: json['device_id']?.toString() ?? '',
      isOwner: json['is_owner'] == true,
    );
  }
}

/// Unified payload from `GET /api/dashboard` (`DashboardResponse`).
/// Handles nullable `soil`, `weather`, and `crops` gracefully when partial data exists.
class DashboardPayloadModel {
  final FarmerProfileModel farmer;
  final CloudSoilRecordModel? soil;
  final WeatherForecastModel? weather;
  final CropRecommendationResult? crops;

  const DashboardPayloadModel({
    required this.farmer,
    this.soil,
    this.weather,
    this.crops,
  });

  bool get hasCompleteTelemetry =>
      soil != null && weather != null && crops != null;

  factory DashboardPayloadModel.fromJson(Map<String, dynamic> json) {
    final farmerJson = json['farmer'] as Map<String, dynamic>? ?? const {};
    final farmer = FarmerProfileModel.fromJson(farmerJson);

    final soilJson = json['soil'] as Map<String, dynamic>?;
    final soil = soilJson != null
        ? CloudSoilRecordModel.fromFirestore(
            soilJson,
            soilJson['id']?.toString() ?? 'latest',
          )
        : null;

    final weatherJson = json['weather'] as Map<String, dynamic>?;
    final weather = weatherJson != null
        ? WeatherForecastModel.fromJson(weatherJson, isFromLiveApi: true)
        : null;

    final cropsJson = json['crops'] as Map<String, dynamic>?;
    CropRecommendationResult? crops;
    if (cropsJson != null) {
      crops = CropRecommendationResult.fromJson({
        'farmer_id': farmer.farmerId,
        'generated_at': DateTime.now().toUtc().toIso8601String(),
        'recommendations': cropsJson['recommendations'] ?? const [],
      });
    }

    return DashboardPayloadModel(
      farmer: farmer,
      soil: soil,
      weather: weather,
      crops: crops,
    );
  }
}

/// Structured HTTP error parsed from FastAPI `ErrorResponse` (`detail` string or validation list).
class BackendApiException implements Exception {
  final int statusCode;
  final String message;

  const BackendApiException({
    required this.statusCode,
    required this.message,
  });

  bool get isAuthExpired => statusCode == 401;
  bool get isForbidden => statusCode == 403;
  bool get isNotFound => statusCode == 404;
  bool get isValidationError => statusCode == 422;
  bool get isServiceUnavailable => statusCode == 502 || statusCode == 503;

  /// Parses FastAPI `detail` whether it is a plain string or Pydantic error array.
  static String extractDetail(dynamic rawDetail, int statusCode) {
    if (rawDetail is String && rawDetail.trim().isNotEmpty) {
      return rawDetail.trim();
    }
    if (rawDetail is List && rawDetail.isNotEmpty) {
      final first = rawDetail.first;
      if (first is Map && first['msg'] != null) {
        final loc = (first['loc'] as List?)?.join('.') ?? 'field';
        return '$loc: ${first['msg']}';
      }
      return rawDetail.map((e) => e.toString()).join('; ');
    }
    return 'Backend request failed (HTTP $statusCode).';
  }

  @override
  String toString() => 'BackendApiException($statusCode): $message';
}
