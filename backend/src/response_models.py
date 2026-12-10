"""Standardized API response models for SmartSoil AI."""

from datetime import datetime, date

from pydantic import BaseModel, Field, ConfigDict


# Soil reading response
class SoilReadingResponse(BaseModel):

    model_config = ConfigDict(allow_inf_nan=False)

    id: str
    farmer_id: str
    device_id: str
    timestamp: datetime

    pH: float = Field(ge=0, le=14)
    moisture: float = Field(ge=0, le=100)

    N: float = Field(ge=0, le=1000)
    P: float = Field(ge=0, le=1000)
    K: float = Field(ge=0, le=1000)

    temperature: float = Field(ge=-40, le=80)


# Historical soil readings response
class SoilHistoryResponse(BaseModel):

    total_readings: int = Field(ge=0)
    readings: list[SoilReadingResponse]


# Weather response
class WeatherResponse(BaseModel):

    model_config = ConfigDict(allow_inf_nan=False)

    temperature: float
    humidity: float = Field(ge=0, le=100)
    rainfall: float = Field(ge=0)
    rainfall_period: str
    time: date


# Individual crop recommendation
class CropPrediction(BaseModel):

    crop: str
    confidence: float = Field(ge=0, le=100)


# Crop recommendation response
class CropPredictionResponse(BaseModel):

    recommendations: list[CropPrediction] = Field(
        min_length=1,
        max_length=3
    )


# Farmer profile response
class FarmerProfileResponse(BaseModel):

    uid: str
    farmer_id: str
    email: str | None = None


# Dashboard response
class DashboardResponse(BaseModel):

    farmer: FarmerProfileResponse
    soil: SoilReadingResponse | None = None
    weather: WeatherResponse | None = None
    crops: CropPredictionResponse | None = None


# API error response
class ErrorResponse(BaseModel):

    detail: str

class DevicePairingResponse(BaseModel):
    device_id: str
    owner_uid: str
    farmer_id: str
    status: str


class DeviceResponse(BaseModel):
    device_id: str
    owner_uid: str
    farmer_id: str
    status: str
    created_at: datetime | None = None
    paired_at: datetime | None = None


class DeviceListResponse(BaseModel):
    total_devices: int = Field(ge=0)
    devices: list[DeviceResponse]


class DeviceOwnershipResponse(BaseModel):
    device_id: str
    is_owner: bool