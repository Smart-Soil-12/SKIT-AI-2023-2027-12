"""Validate documented API examples against backend contracts."""

import json
from pathlib import Path

import pytest

from src.api import app
from src.api import (
    CropPredictionRequest,
    DevicePairingRequest
)

from src.response_models import (
    SoilReadingResponse,
    SoilHistoryResponse,
    WeatherResponse,
    CropPredictionResponse,
    FarmerProfileResponse,
    DashboardResponse,
    DevicePairingResponse,
    DeviceListResponse,
    DeviceOwnershipResponse
)


EXAMPLES_PATH = (
    Path(__file__).resolve().parents[1]
    / "docs"
    / "api_examples.json"
)

with EXAMPLES_PATH.open(encoding="utf-8") as file:
    DATA = json.load(file)


ENDPOINTS = {
    (item["method"], item["path"]): item
    for item in DATA["endpoints"]
}


RESPONSE_MODELS = {
    ("GET", "/api/weather/current"):
        WeatherResponse,

    ("POST", "/api/crops/predict"):
        CropPredictionResponse,

    ("GET", "/api/soil/latest"):
        SoilReadingResponse,

    ("GET", "/api/soil/history"):
        SoilHistoryResponse,

    ("POST", "/api/farmer/profile/initialize"):
        FarmerProfileResponse,

    ("GET", "/api/farmer/profile"):
        FarmerProfileResponse,

    ("GET", "/api/crops/predict/latest"):
        CropPredictionResponse,

    ("GET", "/api/dashboard"):
        DashboardResponse,

    ("POST", "/api/devices/pair"):
        DevicePairingResponse,

    ("GET", "/api/devices"):
        DeviceListResponse,

    ("GET", "/api/devices/{device_id}/ownership"):
        DeviceOwnershipResponse
}


def test_endpoint_count():

    assert len(DATA["endpoints"]) == 12
    assert len(ENDPOINTS) == 12


def test_error_example_count():

    assert len(DATA["error_responses"]) == 14


def test_documented_routes_match_api():

    actual_routes = {
        (method, route.path)
        for route in app.routes
        if getattr(route, "include_in_schema", False)
        for method in route.methods
    }

    assert set(ENDPOINTS) == actual_routes


def test_health_response():

    response = ENDPOINTS[
        ("GET", "/health")
    ]["response"]

    assert response == {
        "status": "ok",
        "service": "SmartSoil AI API"
    }


@pytest.mark.parametrize(
    "endpoint,model",
    list(RESPONSE_MODELS.items())
)
def test_response_model_compatibility(endpoint, model):

    response = ENDPOINTS[endpoint]["response"]

    validated = model.model_validate(response)

    assert validated.model_dump(
        mode="json"
    ) == response


def test_crop_prediction_request():

    payload = ENDPOINTS[
        ("POST", "/api/crops/predict")
    ]["request"]

    CropPredictionRequest.model_validate(payload)


def test_device_pairing_request():

    payload = ENDPOINTS[
        ("POST", "/api/devices/pair")
    ]["request"]

    DevicePairingRequest.model_validate(payload)


def test_empty_soil_history():

    response = ENDPOINTS[
        ("GET", "/api/soil/history")
    ]["empty_response"]

    validated = SoilHistoryResponse.model_validate(
        response
    )

    assert validated.total_readings == 0
    assert validated.readings == []


def test_partial_dashboard():

    response = ENDPOINTS[
        ("GET", "/api/dashboard")
    ]["partial_response"]

    validated = DashboardResponse.model_validate(
        response
    )

    assert validated.soil is None
    assert validated.weather is None
    assert validated.crops is None


def test_empty_device_list():

    response = ENDPOINTS[
        ("GET", "/api/devices")
    ]["empty_response"]

    validated = DeviceListResponse.model_validate(
        response
    )

    assert validated.total_devices == 0
    assert validated.devices == []


def test_non_owner_response():

    response = ENDPOINTS[
        ("GET", "/api/devices/{device_id}/ownership")
    ]["non_owner_response"]

    validated = DeviceOwnershipResponse.model_validate(
        response
    )

    assert validated.is_owner is False


def test_error_response_structure():

    for example in DATA["error_responses"]:

        assert example["status_code"] in {
            401, 403, 404, 422, 502, 503
        }

        assert "detail" in example["response"]

        assert isinstance(
            example["response"]["detail"],
            (str, list)
        )


def test_authentication_requirements():

    public_endpoints = {
        ("GET", "/health"),
        ("GET", "/api/weather/current"),
        ("POST", "/api/crops/predict")
    }

    for endpoint, example in ENDPOINTS.items():

        expected = endpoint not in public_endpoints

        assert (
            example["authentication_required"]
            == expected
        )
        