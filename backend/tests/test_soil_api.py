"""Tests for SmartSoil AI soil monitoring endpoints."""

from datetime import datetime, timezone
from unittest.mock import patch

from fastapi.testclient import TestClient
from src.api import app

client = TestClient(app)

HEADERS = {
    "Authorization": "Bearer test_token"
}

SAMPLE_READING = {
    "id": "reading_001",
    "farmer_id": "F001",
    "device_id": "ESP32_001",
    "timestamp": datetime.now(timezone.utc),
    "pH": 6.8,
    "moisture": 55,
    "N": 78,
    "P": 45,
    "K": 68,
    "temperature": 30,
}


def test_latest_without_token():
    response = client.get("/api/soil/latest")

    assert response.status_code == 401


def test_history_without_token():
    response = client.get("/api/soil/history")

    assert response.status_code == 401


@patch("src.api.get_authenticated_farmer_readings")
def test_latest_soil_reading(mock_readings):
    mock_readings.return_value = [SAMPLE_READING]

    response = client.get(
        "/api/soil/latest",
        headers=HEADERS
    )

    assert response.status_code == 200

    data = response.json()

    assert data["farmer_id"] == "F001"
    assert data["pH"] == 6.8
    assert data["moisture"] == 55

    mock_readings.assert_called_once_with("test_token")


@patch("src.api.get_authenticated_farmer_readings")
def test_soil_history(mock_readings):
    mock_readings.return_value = [SAMPLE_READING]

    response = client.get(
        "/api/soil/history",
        headers=HEADERS
    )

    assert response.status_code == 200

    data = response.json()

    assert data["total_readings"] == 1
    assert len(data["readings"]) == 1
    assert data["readings"][0]["farmer_id"] == "F001"


@patch("src.api.get_authenticated_farmer_readings")
def test_latest_no_readings(mock_readings):
    mock_readings.return_value = []

    response = client.get(
        "/api/soil/latest",
        headers=HEADERS
    )

    assert response.status_code == 404


@patch("src.api.get_authenticated_farmer_readings")
def test_empty_history(mock_readings):
    mock_readings.return_value = []

    response = client.get(
        "/api/soil/history",
        headers=HEADERS
    )

    assert response.status_code == 200

    assert response.json() == {
        "total_readings": 0,
        "readings": []
    }


@patch("src.api.get_authenticated_farmer_readings")
def test_invalid_farmer_profile(mock_readings):
    mock_readings.side_effect = ValueError(
        "No farmer profile found"
    )

    response = client.get(
        "/api/soil/latest",
        headers=HEADERS
    )

    assert response.status_code == 403