from unittest.mock import patch

from fastapi.testclient import TestClient
from firebase_admin import auth
from requests import RequestException

from src.api import app

client = TestClient(app)

ENDPOINT = "/api/crops/predict/latest"

HEADERS = {
    "Authorization": "Bearer test_token"
}

SAMPLE_SOIL = {
    "id": "reading_001",
    "farmer_id": "F001",
    "device_id": "ESP32_001",
    "timestamp": "2026-12-10T06:00:00Z",
    "N": 78,
    "P": 45,
    "K": 68,
    "pH": 6.8,
    "moisture": 55,
    "temperature": 30
}

SAMPLE_WEATHER = {
    "temperature": 25.0,
    "humidity": 60.0,
    "rainfall": 12.5,
    "rainfall_period": "16-day forecast (mm)",
    "time": "2026-12-10"
}

SAMPLE_RECOMMENDATIONS = [
    {"crop": "coffee", "confidence": 60.0},
    {"crop": "rice", "confidence": 25.0},
    {"crop": "jute", "confidence": 15.0}
]


def test_latest_crop_without_token():
    response = client.get(ENDPOINT)

    assert response.status_code == 401


def test_latest_crop_invalid_token():
    with patch(
        "src.api.get_authenticated_farmer_readings",
        side_effect=auth.InvalidIdTokenError(
            "Invalid token"
        )
    ):
        response = client.get(
            ENDPOINT,
            headers=HEADERS
        )

    assert response.status_code == 401


def test_latest_crop_invalid_farmer():
    with patch(
        "src.api.get_authenticated_farmer_readings",
        side_effect=ValueError("Invalid farmer")
    ):
        response = client.get(
            ENDPOINT,
            headers=HEADERS
        )

    assert response.status_code == 403


def test_latest_crop_no_soil_readings():
    with patch(
        "src.api.get_authenticated_farmer_readings",
        return_value=[]
    ):
        response = client.get(
            ENDPOINT,
            headers=HEADERS
        )

    assert response.status_code == 404


def test_latest_crop_success():
    with patch(
        "src.api.get_authenticated_farmer_readings",
        return_value=[SAMPLE_SOIL]
    ) as mock_readings, patch(
        "src.api.get_weather",
        return_value=SAMPLE_WEATHER
    ), patch(
        "src.api.predict_crop",
        return_value=SAMPLE_RECOMMENDATIONS
    ) as mock_predict:

        response = client.get(
            ENDPOINT,
            headers=HEADERS
        )

    assert response.status_code == 200

    assert response.json() == {
        "recommendations": SAMPLE_RECOMMENDATIONS
    }

    mock_readings.assert_called_once_with(
        "test_token"
    )

    mock_predict.assert_called_once_with({
        "N": 78,
        "P": 45,
        "K": 68,
        "temperature": 25.0,
        "humidity": 60.0,
        "ph": 6.8
    })


def test_latest_crop_weather_failure():
    with patch(
        "src.api.get_authenticated_farmer_readings",
        return_value=[SAMPLE_SOIL]
    ), patch(
        "src.api.get_weather",
        side_effect=RequestException(
            "Weather unavailable"
        )
    ):
        response = client.get(
            ENDPOINT,
            headers=HEADERS
        )

    assert response.status_code == 502


def test_latest_crop_invalid_weather():
    with patch(
        "src.api.get_authenticated_farmer_readings",
        return_value=[SAMPLE_SOIL]
    ), patch(
        "src.api.get_weather",
        return_value={"temperature": 25}
    ):
        response = client.get(
            ENDPOINT,
            headers=HEADERS
        )

    assert response.status_code == 502


def test_latest_crop_model_unavailable():
    with patch(
        "src.api.get_authenticated_farmer_readings",
        return_value=[SAMPLE_SOIL]
    ), patch(
        "src.api.get_weather",
        return_value=SAMPLE_WEATHER
    ), patch(
        "src.api.predict_crop",
        side_effect=FileNotFoundError(
            "Model unavailable"
        )
    ):
        response = client.get(
            ENDPOINT,
            headers=HEADERS
        )

    assert response.status_code == 503


def test_latest_crop_invalid_input():
    with patch(
        "src.api.get_authenticated_farmer_readings",
        return_value=[SAMPLE_SOIL]
    ), patch(
        "src.api.get_weather",
        return_value=SAMPLE_WEATHER
    ), patch(
        "src.api.predict_crop",
        side_effect=ValueError("Invalid features")
    ):
        response = client.get(
            ENDPOINT,
            headers=HEADERS
        )

    assert response.status_code == 422


def test_latest_crop_invalid_coordinates():
    with patch(
        "src.api.get_authenticated_farmer_readings",
        return_value=[SAMPLE_SOIL]
    ):
        response = client.get(
            ENDPOINT,
            headers=HEADERS,
            params={"latitude": 100}
        )

    assert response.status_code == 422