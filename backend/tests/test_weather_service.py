"""Unit tests for Open-Meteo weather integration."""

from datetime import date, timedelta
from unittest.mock import Mock, patch

import pytest
from requests import RequestException

from src.weather_service import get_weather, URL


def sample_weather():
    start_date = date(2026, 12, 25)

    return {
        "daily": {
            "time": [
                (start_date + timedelta(days=i)).isoformat()
                for i in range(16)
            ],
            "temperature_2m_mean": [25.0] * 16,
            "precipitation_sum": [1.5] * 16,
        },
        "current": {
            "relative_humidity_2m": 60.0,
        },
    }


def mock_response(data):
    response = Mock()
    response.json.return_value = data
    return response


def test_valid_weather_response():
    with patch(
        "src.weather_service.requests.get",
        return_value=mock_response(sample_weather()),
    ):
        result = get_weather()

    assert result == {
        "temperature": 25.0,
        "humidity": 60.0,
        "rainfall": 24.0,
        "rainfall_period": "16-day forecast (mm)",
        "time": "2026-12-25",
    }


def test_zero_rainfall_is_valid():
    data = sample_weather()
    data["daily"]["precipitation_sum"] = [0.0] * 16

    with patch(
        "src.weather_service.requests.get",
        return_value=mock_response(data),
    ):
        result = get_weather()

    assert result["rainfall"] == 0.0


def test_custom_coordinates():
    with patch(
        "src.weather_service.requests.get",
        return_value=mock_response(sample_weather()),
    ) as mock_get:

        get_weather(28.6139, 77.2090)

    assert mock_get.call_args.args[0] == URL

    params = mock_get.call_args.kwargs["params"]

    assert params["latitude"] == 28.6139
    assert params["longitude"] == 77.2090
    assert params["forecast_days"] == 16
    assert mock_get.call_args.kwargs["timeout"] == 15


@pytest.mark.parametrize(
    "invalid_value",
    [None, -1, float("inf"), float("nan"), "rain", True],
)
def test_invalid_rainfall_rejected(invalid_value):
    data = sample_weather()
    data["daily"]["precipitation_sum"][0] = invalid_value

    with patch(
        "src.weather_service.requests.get",
        return_value=mock_response(data),
    ):
        with pytest.raises(ValueError):
            get_weather()


@pytest.mark.parametrize(
    "invalid_value",
    [None, -1, 101, float("inf"), float("nan"), "humid", True],
)
def test_invalid_humidity_rejected(invalid_value):
    data = sample_weather()
    data["current"]["relative_humidity_2m"] = invalid_value

    with patch(
        "src.weather_service.requests.get",
        return_value=mock_response(data),
    ):
        with pytest.raises(ValueError):
            get_weather()


@pytest.mark.parametrize(
    "invalid_value",
    [None, float("inf"), float("nan"), "hot", True],
)
def test_invalid_temperature_rejected(invalid_value):
    data = sample_weather()
    data["daily"]["temperature_2m_mean"][0] = invalid_value

    with patch(
        "src.weather_service.requests.get",
        return_value=mock_response(data),
    ):
        with pytest.raises(ValueError):
            get_weather()


@pytest.mark.parametrize(
    "field",
    ["time", "temperature_2m_mean", "precipitation_sum"],
)
def test_incomplete_forecast_rejected(field):
    data = sample_weather()
    data["daily"][field].pop()

    with patch(
        "src.weather_service.requests.get",
        return_value=mock_response(data),
    ):
        with pytest.raises(ValueError):
            get_weather()


def test_missing_weather_field():
    data = sample_weather()
    del data["current"]

    with patch(
        "src.weather_service.requests.get",
        return_value=mock_response(data),
    ):
        with pytest.raises(ValueError):
            get_weather()


def test_invalid_forecast_date():
    data = sample_weather()
    data["daily"]["time"][0] = "invalid-date"

    with patch(
        "src.weather_service.requests.get",
        return_value=mock_response(data),
    ):
        with pytest.raises(ValueError):
            get_weather()


def test_nonconsecutive_forecast_dates():
    data = sample_weather()
    data["daily"]["time"][1] = data["daily"]["time"][0]

    with patch(
        "src.weather_service.requests.get",
        return_value=mock_response(data),
    ):
        with pytest.raises(ValueError):
            get_weather()


def test_weather_network_failure():
    with patch(
        "src.weather_service.requests.get",
        side_effect=RequestException("Network unavailable"),
    ):
        with pytest.raises(RequestException):
            get_weather()


def test_weather_http_failure():
    response = mock_response(sample_weather())
    response.raise_for_status.side_effect = RequestException(
        "HTTP request failed"
    )

    with patch(
        "src.weather_service.requests.get",
        return_value=response,
    ):
        with pytest.raises(RequestException):
            get_weather()
            