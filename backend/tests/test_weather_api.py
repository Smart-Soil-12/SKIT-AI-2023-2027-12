from unittest.mock import patch
from fastapi.testclient import TestClient
from requests import RequestException
from src.api import app

client = TestClient(app)

SAMPLE_WEATHER = {
    "temperature": 25.0,
    "humidity": 60.0,
    "rainfall": 12.5,
    "rainfall_period": "16-day forecast (mm)",
    "time": "2026-12-10"
}


def test_weather_success():
    with patch(
        "src.api.get_weather",
        return_value=SAMPLE_WEATHER
    ):
        response = client.get("/api/weather/current")

    assert response.status_code == 200
    assert response.json() == SAMPLE_WEATHER


def test_weather_custom_coordinates():
    with patch(
        "src.api.get_weather",
        return_value=SAMPLE_WEATHER
    ) as mock_weather:
        response = client.get(
            "/api/weather/current",
            params={
                "latitude": 28.6139,
                "longitude": 77.2090
            }
        )

    assert response.status_code == 200
    mock_weather.assert_called_once_with(
        28.6139, 77.2090
    )


def test_invalid_latitude():
    response = client.get(
        "/api/weather/current?latitude=100"
    )

    assert response.status_code == 422


def test_invalid_longitude():
    response = client.get(
        "/api/weather/current?longitude=200"
    )

    assert response.status_code == 422


def test_weather_service_failure():
    with patch(
        "src.api.get_weather",
        side_effect=RequestException("API unavailable")
    ):
        response = client.get("/api/weather/current")

    assert response.status_code == 502
    assert response.json()["detail"] == (
        "Weather service unavailable."
    )


def test_incomplete_weather_response():
    with patch(
        "src.api.get_weather",
        return_value={"temperature": 25.0}
    ):
        response = client.get("/api/weather/current")

    assert response.status_code == 502


def test_invalid_weather_humidity():
    invalid_weather = {
        **SAMPLE_WEATHER,
        "humidity": 150
    }

    with patch(
        "src.api.get_weather",
        return_value=invalid_weather
    ):
        response = client.get("/api/weather/current")

    assert response.status_code == 502


def test_negative_rainfall():
    invalid_weather = {
        **SAMPLE_WEATHER,
        "rainfall": -10
    }

    with patch(
        "src.api.get_weather",
        return_value=invalid_weather
    ):
        response = client.get("/api/weather/current")

    assert response.status_code == 502