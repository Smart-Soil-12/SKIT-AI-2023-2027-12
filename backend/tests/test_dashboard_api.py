from datetime import datetime, timezone
from unittest.mock import patch

from fastapi.testclient import TestClient
from firebase_admin import auth
from requests.exceptions import RequestException

from src.api import app


client = TestClient(app)

HEADERS = {
    "Authorization": "Bearer test_token"
}

SAMPLE_PROFILE = {
    "uid": "TEST_USER_001",
    "farmer_id": "F001",
    "email": "farmer@example.com"
}

SAMPLE_SOIL = {
    "id": "reading_001",
    "farmer_id": "F001",
    "device_id": "ESP32_001",
    "timestamp": datetime.now(timezone.utc),
    "pH": 6.8,
    "moisture": 55,
    "N": 78,
    "P": 45,
    "K": 68,
    "temperature": 30
}

SAMPLE_WEATHER = {
    "temperature": 25,
    "humidity": 48,
    "rainfall": 0,
    "rainfall_period": "16-day forecast (mm)",
    "time": "2026-12-10"
}

SAMPLE_CROPS = [
    {"crop": "rice", "confidence": 85},
    {"crop": "maize", "confidence": 10},
    {"crop": "cotton", "confidence": 5}
]


def test_dashboard_without_token():
    response = client.get("/api/dashboard")

    assert response.status_code == 401


@patch("src.api.get_authenticated_farmer_profile")
def test_dashboard_invalid_token(mock_profile):

    mock_profile.side_effect = auth.InvalidIdTokenError(
        "Invalid token"
    )

    response = client.get(
        "/api/dashboard",
        headers=HEADERS
    )

    assert response.status_code == 401


@patch("src.api.get_authenticated_farmer_profile")
def test_dashboard_invalid_profile(mock_profile):

    mock_profile.side_effect = ValueError(
        "Invalid farmer profile"
    )

    response = client.get(
        "/api/dashboard",
        headers=HEADERS
    )

    assert response.status_code == 403


@patch("src.api.predict_crop")
@patch("src.api.get_weather")
@patch("src.api.get_farmer_soil_readings")
@patch("src.api.get_authenticated_farmer_profile")
def test_complete_dashboard(
    mock_profile,
    mock_soil,
    mock_weather,
    mock_crop
):
    mock_profile.return_value = SAMPLE_PROFILE
    mock_soil.return_value = [SAMPLE_SOIL]
    mock_weather.return_value = SAMPLE_WEATHER
    mock_crop.return_value = SAMPLE_CROPS

    response = client.get(
        "/api/dashboard",
        headers=HEADERS
    )

    assert response.status_code == 200

    data = response.json()

    assert data["farmer"] == SAMPLE_PROFILE
    assert data["soil"]["pH"] == 6.8
    assert data["weather"]["humidity"] == 48
    assert len(data["crops"]["recommendations"]) == 3

    mock_soil.assert_called_once_with("F001")

    mock_crop.assert_called_once_with({
        "N": 78,
        "P": 45,
        "K": 68,
        "temperature": 25,
        "humidity": 48,
        "ph": 6.8
    })


@patch("src.api.predict_crop")
@patch("src.api.get_weather")
@patch("src.api.get_farmer_soil_readings")
@patch("src.api.get_authenticated_farmer_profile")
def test_dashboard_without_soil(
    mock_profile,
    mock_soil,
    mock_weather,
    mock_crop
):
    mock_profile.return_value = SAMPLE_PROFILE
    mock_soil.return_value = []
    mock_weather.return_value = SAMPLE_WEATHER

    response = client.get(
        "/api/dashboard",
        headers=HEADERS
    )

    assert response.status_code == 200

    data = response.json()

    assert data["soil"] is None
    assert data["weather"] is not None
    assert data["crops"] is None

    mock_crop.assert_not_called()


@patch("src.api.predict_crop")
@patch("src.api.get_weather")
@patch("src.api.get_farmer_soil_readings")
@patch("src.api.get_authenticated_farmer_profile")
def test_dashboard_weather_failure(
    mock_profile,
    mock_soil,
    mock_weather,
    mock_crop
):
    mock_profile.return_value = SAMPLE_PROFILE
    mock_soil.return_value = [SAMPLE_SOIL]

    mock_weather.side_effect = RequestException(
        "Weather service unavailable"
    )

    response = client.get(
        "/api/dashboard",
        headers=HEADERS
    )

    assert response.status_code == 200

    data = response.json()

    assert data["soil"] is not None
    assert data["weather"] is None
    assert data["crops"] is None

    mock_crop.assert_not_called()


@patch("src.api.predict_crop")
@patch("src.api.get_weather")
@patch("src.api.get_farmer_soil_readings")
@patch("src.api.get_authenticated_farmer_profile")
def test_dashboard_crop_failure(
    mock_profile,
    mock_soil,
    mock_weather,
    mock_crop
):
    mock_profile.return_value = SAMPLE_PROFILE
    mock_soil.return_value = [SAMPLE_SOIL]
    mock_weather.return_value = SAMPLE_WEATHER

    mock_crop.side_effect = FileNotFoundError(
        "Model unavailable"
    )

    response = client.get(
        "/api/dashboard",
        headers=HEADERS
    )

    assert response.status_code == 200

    data = response.json()

    assert data["soil"] is not None
    assert data["weather"] is not None
    assert data["crops"] is None


def test_dashboard_invalid_coordinates():

    response = client.get(
        "/api/dashboard?latitude=100",
        headers=HEADERS
    )

    assert response.status_code == 422