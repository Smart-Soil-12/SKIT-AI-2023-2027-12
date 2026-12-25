"""Verify that rainfall is not required for crop prediction."""

from datetime import date, timedelta
from unittest.mock import Mock, patch

import pytest
from fastapi.testclient import TestClient

from src.api import app


client = TestClient(app)

HEADERS = {
    "Authorization": "Bearer test_token",
}

PROFILE = {
    "uid": "TEST_USER",
    "farmer_id": "F001",
    "email": "farmer@example.com",
}

SOIL = {
    "id": "reading_001",
    "farmer_id": "F001",
    "device_id": "ESP32_001",
    "timestamp": "2026-12-25T06:00:00Z",
    "N": 78,
    "P": 45,
    "K": 68,
    "pH": 6.8,
    "moisture": 55,
    "temperature": 30,
}

CROPS = [
    {"crop": "rice", "confidence": 85},
    {"crop": "maize", "confidence": 10},
    {"crop": "cotton", "confidence": 5},
]

EXPECTED_FEATURES = {
    "N": 78,
    "P": 45,
    "K": 68,
    "temperature": 25.0,
    "humidity": 60.0,
    "ph": 6.8,
}

ENDPOINTS = [
    "/api/crops/predict/latest",
    "/api/dashboard",
]

RAINFALL_FAILURES = [
    "missing",
    "null",
    "incomplete",
    "negative",
]


def weather_response(failure=None):
    start = date(2026, 12, 25)

    data = {
        "daily": {
            "time": [
                (start + timedelta(days=i)).isoformat()
                for i in range(16)
            ],
            "temperature_2m_mean": [25.0] * 16,
            "precipitation_sum": [1.5] * 16,
        },
        "current": {
            "relative_humidity_2m": 60.0,
        },
    }

    if failure == "missing":
        del data["daily"]["precipitation_sum"]

    elif failure == "null":
        data["daily"]["precipitation_sum"][0] = None

    elif failure == "incomplete":
        data["daily"]["precipitation_sum"].pop()

    elif failure == "negative":
        data["daily"]["precipitation_sum"][0] = -1

    elif failure == "humidity":
        data["current"]["relative_humidity_2m"] = None

    response = Mock()
    response.json.return_value = data

    return response


@pytest.mark.parametrize("endpoint", ENDPOINTS)
@pytest.mark.parametrize("failure", RAINFALL_FAILURES)
def test_prediction_without_valid_rainfall(endpoint, failure):

    with patch(
        "src.api.get_authenticated_farmer_readings",
        return_value=[SOIL],
    ), patch(
        "src.api.get_authenticated_farmer_profile",
        return_value=PROFILE,
    ), patch(
        "src.api.get_farmer_soil_readings",
        return_value=[SOIL],
    ), patch(
        "src.weather_service.requests.get",
        return_value=weather_response(failure),
    ) as mock_weather, patch(
        "src.api.predict_crop",
        return_value=CROPS,
    ) as mock_predict:

        response = client.get(
            endpoint,
            headers=HEADERS,
        )

    assert response.status_code == 200
    data = response.json()

    if endpoint == "/api/dashboard":
        assert data["weather"] is None
        assert data["crops"]["recommendations"] == CROPS
    else:
        assert data["recommendations"] == CROPS

    mock_predict.assert_called_once_with(EXPECTED_FEATURES)
    mock_weather.assert_called_once()


@pytest.mark.parametrize("failure", RAINFALL_FAILURES)
def test_weather_display_requires_valid_rainfall(failure):

    with patch(
        "src.weather_service.requests.get",
        return_value=weather_response(failure),
    ):
        response = client.get("/api/weather/current")

    assert response.status_code == 502


@pytest.mark.parametrize("endpoint", ENDPOINTS)
def test_prediction_requires_valid_humidity(endpoint):

    with patch(
        "src.api.get_authenticated_farmer_readings",
        return_value=[SOIL],
    ), patch(
        "src.api.get_authenticated_farmer_profile",
        return_value=PROFILE,
    ), patch(
        "src.api.get_farmer_soil_readings",
        return_value=[SOIL],
    ), patch(
        "src.weather_service.requests.get",
        return_value=weather_response("humidity"),
    ), patch(
        "src.api.predict_crop",
    ) as mock_predict:

        response = client.get(
            endpoint,
            headers=HEADERS,
        )

    if endpoint == "/api/dashboard":
        assert response.status_code == 200
        assert response.json()["weather"] is None
        assert response.json()["crops"] is None

    else:
        assert response.status_code == 502

    mock_predict.assert_not_called()


def test_dashboard_complete_weather_uses_one_request():

    with patch(
        "src.api.get_authenticated_farmer_profile",
        return_value=PROFILE,
    ), patch(
        "src.api.get_farmer_soil_readings",
        return_value=[SOIL],
    ), patch(
        "src.weather_service.requests.get",
        return_value=weather_response(),
    ) as mock_weather, patch(
        "src.api.predict_crop",
        return_value=CROPS,
    ):
        response = client.get(
            "/api/dashboard",
            headers=HEADERS,
        )

    assert response.status_code == 200
    assert response.json()["weather"]["rainfall"] == 24.0
    assert response.json()["crops"]["recommendations"] == CROPS

    mock_weather.assert_called_once()