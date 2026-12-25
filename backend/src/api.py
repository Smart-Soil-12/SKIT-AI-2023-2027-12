"""FastAPI endpoints for SmartSoil AI."""

from fastapi import FastAPI, HTTPException, Query
from pydantic import BaseModel, ConfigDict, Field
from requests import RequestException

from src.weather_service import get_weather
from src.ml.predict_crop import FEATURE_RANGES, predict_crop

from src.response_models import (
    CropPredictionResponse,
    WeatherResponse,
)
from fastapi import Depends
from fastapi.security import HTTPBearer, HTTPAuthorizationCredentials
from firebase_admin import auth

from src.firebase_auth import get_authenticated_farmer_readings
from src.response_models import SoilReadingResponse, SoilHistoryResponse

from src.firebase_auth import (
    initialize_farmer_profile,
    get_authenticated_farmer_profile
)

from src.response_models import FarmerProfileResponse
from src.firebase_service import get_farmer_soil_readings
from src.response_models import DashboardResponse
from src.device_service import (
    pair_device,
    get_farmer_devices,
    verify_device_ownership
)

from src.response_models import (
    DevicePairingResponse,
    DeviceListResponse,
    DeviceOwnershipResponse
)

app = FastAPI(
    title="SmartSoil AI API",
    version="1.0.0",
    description="Soil data, weather, and crop recommendations.",
)


class CropPredictionRequest(BaseModel):
    """Six features required by the crop prediction model."""

    model_config = ConfigDict(extra="forbid", allow_inf_nan=False)

    N: float = Field(ge=FEATURE_RANGES["N"][0], le=FEATURE_RANGES["N"][1])
    P: float = Field(ge=FEATURE_RANGES["P"][0], le=FEATURE_RANGES["P"][1])
    K: float = Field(ge=FEATURE_RANGES["K"][0], le=FEATURE_RANGES["K"][1])

    temperature: float = Field(
        ge=FEATURE_RANGES["temperature"][0],
        le=FEATURE_RANGES["temperature"][1],
    )

    humidity: float = Field(
        ge=FEATURE_RANGES["humidity"][0],
        le=FEATURE_RANGES["humidity"][1],
    )

    ph: float = Field(
        ge=FEATURE_RANGES["ph"][0],
        le=FEATURE_RANGES["ph"][1],
    )

class PredictionWeather(BaseModel):
    """Weather features required by the crop prediction model."""

    model_config = ConfigDict(
        allow_inf_nan=False,
        strict=True,
    )

    temperature: float
    humidity: float = Field(ge=0, le=100)


@app.get("/health")
def health():
    return {"status": "ok", "service": "SmartSoil AI API"}


@app.get(
    "/api/weather/current",
    response_model=WeatherResponse
)
def current_weather(
    latitude: float = Query(26.9124, ge=-90, le=90),
    longitude: float = Query(75.7873, ge=-180, le=180),
):
    """Return validated weather and forecast data."""

    try:
        return WeatherResponse.model_validate(
            get_weather(latitude, longitude)
        )

    except RequestException as exc:
        raise HTTPException(
            status_code=502,
            detail="Weather service unavailable."
        ) from exc

    except (KeyError, ValueError, TypeError) as exc:
        raise HTTPException(
            status_code=502,
            detail="Invalid response from weather service."
        ) from exc


@app.post("/api/crops/predict", response_model=CropPredictionResponse)
def crop_prediction(payload: CropPredictionRequest):
    """Return the model's three highest-ranked crops."""
    try:
        recommendations = predict_crop(payload.model_dump())

    except FileNotFoundError as exc:
        raise HTTPException(
            status_code=503,
            detail="Crop prediction model is unavailable.",
        ) from exc

    except ValueError as exc:
        raise HTTPException(
            status_code=422,
            detail="Crop prediction inputs are invalid.",
        ) from exc

    return {"recommendations": recommendations}

security = HTTPBearer(auto_error=False)


def authenticated_soil_readings(
    credentials: HTTPAuthorizationCredentials | None = Depends(security),
):
    """Retrieve soil readings belonging to the authenticated farmer."""

    if credentials is None:
        raise HTTPException(
            status_code=401,
            detail="Authentication token required.",
            headers={"WWW-Authenticate": "Bearer"},
        )

    try:
        return get_authenticated_farmer_readings(
            credentials.credentials
        )

    except (
        auth.InvalidIdTokenError,
        auth.ExpiredIdTokenError,
        auth.RevokedIdTokenError,
        auth.UserDisabledError,
    ) as exc:
        raise HTTPException(
            status_code=401,
            detail="Invalid or expired authentication token.",
            headers={"WWW-Authenticate": "Bearer"},
        ) from exc

    except ValueError as exc:
        raise HTTPException(
            status_code=403,
            detail="Invalid farmer profile.",
        ) from exc


@app.get(
    "/api/soil/latest",
    response_model=SoilReadingResponse,
)
def latest_soil_reading(
    readings: list = Depends(authenticated_soil_readings),
):
    """Return the latest reading for the authenticated farmer."""

    if not readings:
        raise HTTPException(
            status_code=404,
            detail="No soil readings found.",
        )

    return readings[0]


@app.get(
    "/api/soil/history",
    response_model=SoilHistoryResponse,
)
def soil_history(
    readings: list = Depends(authenticated_soil_readings),
):
    """Return historical readings for the authenticated farmer."""

    return {
        "total_readings": len(readings),
        "readings": readings,
    }

def authenticated_token(
    credentials: HTTPAuthorizationCredentials | None = Depends(security)
):
    if credentials is None:
        raise HTTPException(
            status_code=401,
            detail="Authentication token required.",
            headers={"WWW-Authenticate": "Bearer"}
        )

    return credentials.credentials


@app.post(
    "/api/farmer/profile/initialize",
    response_model=FarmerProfileResponse
)
def initialize_profile(
    token: str = Depends(authenticated_token)
):
    try:
        return initialize_farmer_profile(token)

    except (
        auth.InvalidIdTokenError,
        auth.ExpiredIdTokenError,
        auth.RevokedIdTokenError,
        auth.UserDisabledError
    ) as exc:
        raise HTTPException(
            status_code=401,
            detail="Invalid or expired authentication token.",
            headers={"WWW-Authenticate": "Bearer"}
        ) from exc

    except ValueError as exc:
        raise HTTPException(
            status_code=403,
            detail="Invalid farmer profile."
        ) from exc


@app.get(
    "/api/farmer/profile",
    response_model=FarmerProfileResponse
)
def farmer_profile(
    token: str = Depends(authenticated_token)
):
    try:
        return get_authenticated_farmer_profile(token)

    except (
        auth.InvalidIdTokenError,
        auth.ExpiredIdTokenError,
        auth.RevokedIdTokenError,
        auth.UserDisabledError
    ) as exc:
        raise HTTPException(
            status_code=401,
            detail="Invalid or expired authentication token.",
            headers={"WWW-Authenticate": "Bearer"}
        ) from exc

    except ValueError as exc:
        raise HTTPException(
            status_code=403,
            detail="Invalid farmer profile."
        ) from exc

@app.get(
    "/api/crops/predict/latest",
    response_model=CropPredictionResponse
)
def predict_latest_crops(
    latitude: float = Query(26.9124, ge=-90, le=90),
    longitude: float = Query(75.7873, ge=-180, le=180),
    readings: list = Depends(authenticated_soil_readings)
):
    """Predict crops using authenticated farmer soil data."""

    if not readings:
        raise HTTPException(
            status_code=404,
            detail="No soil readings found."
        )

    soil = readings[0]

    try:
        weather = PredictionWeather.model_validate(
            get_weather(
                latitude,
                longitude,
                allow_partial=True,
            )
        )

    except (
        RequestException,
        KeyError,
        ValueError,
        TypeError
    ) as exc:
        raise HTTPException(
            status_code=502,
            detail="Weather service unavailable."
        ) from exc

    try:
        features = {
            "N": soil["N"],
            "P": soil["P"],
            "K": soil["K"],
            "temperature": weather.temperature,
            "humidity": weather.humidity,
            "ph": soil["pH"]
        }

        return CropPredictionResponse(
            recommendations=predict_crop(features)
        )

    except FileNotFoundError as exc:
        raise HTTPException(
            status_code=503,
            detail="Crop prediction model unavailable."
        ) from exc

    except (KeyError, TypeError, ValueError) as exc:
        raise HTTPException(
            status_code=422,
            detail="Invalid crop prediction input."
        ) from exc

@app.get(
    "/api/dashboard",
    response_model=DashboardResponse
)
def get_dashboard(
    latitude: float = Query(26.9124, ge=-90, le=90),
    longitude: float = Query(75.7873, ge=-180, le=180),
    token: str = Depends(authenticated_token)
):
    try:
        profile = get_authenticated_farmer_profile(token)

    except (
        auth.InvalidIdTokenError,
        auth.ExpiredIdTokenError,
        auth.RevokedIdTokenError,
        auth.UserDisabledError
    ) as exc:
        raise HTTPException(
            status_code=401,
            detail="Invalid or expired authentication token.",
            headers={"WWW-Authenticate": "Bearer"}
        ) from exc

    except ValueError as exc:
        raise HTTPException(
            status_code=403,
            detail="Invalid farmer profile."
        ) from exc

    readings = get_farmer_soil_readings(
        profile["farmer_id"]
    )

    soil = readings[0] if readings else None

    weather = None
    prediction_weather = None

    try:
        raw_weather = get_weather(
            latitude,
            longitude,
            allow_partial=True,
        )

        prediction_weather = PredictionWeather.model_validate(
            raw_weather
        )

        weather = WeatherResponse.model_validate(
            raw_weather
        ).model_dump()

    except (
        RequestException,
        KeyError,
        ValueError,
        TypeError,
    ):
        weather = None

    crops = None

    if soil is not None and prediction_weather is not None:
        try:
            features = {
                "N": soil["N"],
                "P": soil["P"],
                "K": soil["K"],
                "temperature": prediction_weather.temperature,
                "humidity": prediction_weather.humidity,
                "ph": soil["pH"],
            }

            crops = CropPredictionResponse(
                recommendations=predict_crop(features)
            )

        except (
            FileNotFoundError,
            ValueError,
            KeyError,
            TypeError,
        ):
            crops = None

    return {
        "farmer": profile,
        "soil": soil,
        "weather": weather,
        "crops": crops
    }

class DevicePairingRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")

    device_id: str = Field(
        min_length=3,
        max_length=64,
        pattern=r"^[A-Za-z0-9_-]+$"
    )

    pairing_code: str = Field(
        min_length=1,
        max_length=128
    )


def authenticated_device_farmer(
    token: str = Depends(authenticated_token)
):
    """Authenticate the farmer for device operations."""
    try:
        return get_authenticated_farmer_profile(token)
    except (
        auth.InvalidIdTokenError,
        auth.ExpiredIdTokenError,
        auth.RevokedIdTokenError,
        auth.UserDisabledError
    ) as exc:
        raise HTTPException(
            status_code=401,
            detail="Invalid or expired authentication token.",
            headers={"WWW-Authenticate": "Bearer"}
        ) from exc
    except ValueError as exc:
        raise HTTPException(
            status_code=403,
            detail="Invalid farmer profile."
        ) from exc


@app.post("/api/devices/pair", response_model=DevicePairingResponse)
def pair_farmer_device(
    payload: DevicePairingRequest,
    profile: dict = Depends(authenticated_device_farmer)
):
    """Pair a device with the authenticated farmer."""
    try:
        return pair_device(payload.device_id, payload.pairing_code, profile)
    except (LookupError, PermissionError) as exc:
        raise HTTPException(status_code=403, detail="Device pairing failed.") from exc
    except ValueError as exc:
        raise HTTPException(status_code=422, detail="Invalid device pairing request.") from exc


@app.get("/api/devices", response_model=DeviceListResponse)
def farmer_devices(profile: dict = Depends(authenticated_device_farmer)):
    """Retrieve devices belonging to the authenticated farmer."""
    devices = get_farmer_devices(profile["uid"])
    return {"total_devices": len(devices), "devices": devices}


@app.get("/api/devices/{device_id}/ownership", response_model=DeviceOwnershipResponse)
def device_ownership(
    device_id: str,
    profile: dict = Depends(authenticated_device_farmer)
):
    """Check whether the authenticated farmer owns a device."""
    try:
        is_owner = verify_device_ownership(device_id, profile["uid"])
    except ValueError as exc:
        raise HTTPException(status_code=422, detail="Invalid device ID.") from exc
    return {"device_id": device_id, "is_owner": is_owner}
