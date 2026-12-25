"""Weather integration service for SmartSoil AI."""

import math
from datetime import date, timedelta

import requests


URL = "https://api.open-meteo.com/v1/forecast"
FORECAST_DAYS = 16


def validate_number(value, name, minimum=None, maximum=None):
    """Validate numerical weather values."""

    if isinstance(value, bool) or not isinstance(value, (int, float)):
        raise ValueError(f"Invalid or missing weather value: {name}")

    value = float(value)

    if not math.isfinite(value):
        raise ValueError(f"{name} must be finite.")

    if minimum is not None and value < minimum:
        raise ValueError(f"{name} is below its accepted range.")

    if maximum is not None and value > maximum:
        raise ValueError(f"{name} is above its accepted range.")

    return value


def get_weather(
    latitude=26.9124,
    longitude=75.7873,
    *,
    allow_partial=False,
):
    """Fetch weather, optionally retaining valid prediction inputs."""

    params = {
        "latitude": latitude,
        "longitude": longitude,
        "daily": "temperature_2m_mean,precipitation_sum",
        "current": "relative_humidity_2m",
        "forecast_days": FORECAST_DAYS,
        "timezone": "Asia/Kolkata",
    }

    response = requests.get(
        URL,
        params=params,
        timeout=15,
    )

    response.raise_for_status()
    data = response.json()

    # Validate the weather features required for crop prediction.
    try:
        daily = data["daily"]
        current = data["current"]

        dates = daily["time"]
        temperatures = daily["temperature_2m_mean"]

        if not isinstance(dates, list) or not dates:
            raise ValueError("Missing forecast dates.")

        if not isinstance(temperatures, list) or not temperatures:
            raise ValueError("Missing temperature forecast.")

        first_date = date.fromisoformat(dates[0])

        temperature = validate_number(
            temperatures[0],
            "temperature",
        )

        humidity = validate_number(
            current["relative_humidity_2m"],
            "humidity",
            minimum=0,
            maximum=100,
        )

    except (KeyError, TypeError, IndexError, OverflowError) as exc:
        raise ValueError(
            "Invalid prediction weather inputs."
        ) from exc

    prediction_weather = {
        "temperature": temperature,
        "humidity": humidity,
    }

    # Validate the additional information required for weather display.
    try:
        rainfall_values = daily["precipitation_sum"]

        for name, values in (
            ("forecast dates", dates),
            ("temperature forecast", temperatures),
            ("rainfall forecast", rainfall_values),
        ):
            if not isinstance(values, list):
                raise ValueError(f"Invalid {name}.")

            if len(values) != FORECAST_DAYS:
                raise ValueError(f"Incomplete {name}.")

        forecast_dates = [
            date.fromisoformat(value)
            for value in dates
        ]

        for index, forecast_date in enumerate(forecast_dates):
            expected_date = first_date + timedelta(days=index)

            if forecast_date != expected_date:
                raise ValueError("Forecast dates are not consecutive.")

        validated_rainfall = [
            validate_number(
                value,
                "precipitation",
                minimum=0,
            )
            for value in rainfall_values
        ]

        rainfall = validate_number(
            math.fsum(validated_rainfall),
            "total rainfall",
            minimum=0,
        )

        return {
            **prediction_weather,
            "rainfall": round(rainfall, 2),
            "rainfall_period": f"{FORECAST_DAYS}-day forecast (mm)",
            "time": first_date.isoformat(),
        }

    except (
        KeyError,
        TypeError,
        ValueError,
        IndexError,
        OverflowError,
    ) as exc:

        if allow_partial:
            return prediction_weather

        raise ValueError(
            "Invalid or incomplete weather forecast."
        ) from exc


if __name__ == "__main__":
    print(get_weather())