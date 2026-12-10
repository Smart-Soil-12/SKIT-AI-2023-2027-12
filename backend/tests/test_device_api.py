import pytest
from unittest.mock import patch
from fastapi.testclient import TestClient
from firebase_admin import auth

from src.api import app

client = TestClient(app)

HEADERS = {"Authorization": "Bearer test-token"}

PROFILE = {
    "uid": "USER_001",
    "farmer_id": "F001",
    "email": "farmer@example.com"
}

DEVICE_ID = "ESP32_TEST_001"

PAIRING_PAYLOAD = {
    "device_id": DEVICE_ID,
    "pairing_code": "test-pairing-code"
}

PAIRED_DEVICE = {
    "device_id": DEVICE_ID,
    "owner_uid": "USER_001",
    "farmer_id": "F001",
    "status": "paired"
}


@pytest.fixture
def authenticated_farmer():
    with patch(
        "src.api.get_authenticated_farmer_profile",
        return_value=PROFILE
    ) as mock_profile:
        yield mock_profile


def test_device_list_without_token():
    response = client.get("/api/devices")
    assert response.status_code == 401


def test_device_pairing_without_token():
    response = client.post(
        "/api/devices/pair",
        json=PAIRING_PAYLOAD
    )
    assert response.status_code == 401


def test_device_ownership_without_token():
    response = client.get(
        f"/api/devices/{DEVICE_ID}/ownership"
    )
    assert response.status_code == 401


@patch("src.api.get_authenticated_farmer_profile")
def test_invalid_authentication_token(mock_profile):
    mock_profile.side_effect = auth.InvalidIdTokenError(
        "Invalid token"
    )
    response = client.get(
        "/api/devices",
        headers=HEADERS
    )
    assert response.status_code == 401


@patch("src.api.get_authenticated_farmer_profile")
def test_invalid_farmer_profile(mock_profile):
    mock_profile.side_effect = ValueError(
        "Invalid farmer profile"
    )
    response = client.get(
        "/api/devices",
        headers=HEADERS
    )
    assert response.status_code == 403


@patch("src.api.pair_device")
def test_successful_device_pairing(
    mock_pair, authenticated_farmer
):
    mock_pair.return_value = PAIRED_DEVICE

    response = client.post(
        "/api/devices/pair",
        json=PAIRING_PAYLOAD,
        headers=HEADERS
    )

    assert response.status_code == 200
    assert response.json() == PAIRED_DEVICE

    authenticated_farmer.assert_called_once_with(
        "test-token"
    )

    mock_pair.assert_called_once_with(
        DEVICE_ID,
        "test-pairing-code",
        PROFILE
    )


@patch("src.api.pair_device")
def test_wrong_pairing_code(
    mock_pair, authenticated_farmer
):
    mock_pair.side_effect = PermissionError(
        "Invalid pairing code"
    )

    response = client.post(
        "/api/devices/pair",
        json=PAIRING_PAYLOAD,
        headers=HEADERS
    )

    assert response.status_code == 403
    assert response.json()["detail"] == "Device pairing failed."


@patch("src.api.pair_device")
def test_already_paired_device(
    mock_pair, authenticated_farmer
):
    mock_pair.side_effect = PermissionError(
        "Device is already paired"
    )

    response = client.post(
        "/api/devices/pair",
        json=PAIRING_PAYLOAD,
        headers=HEADERS
    )

    assert response.status_code == 403


@patch("src.api.pair_device")
def test_nonexistent_device(
    mock_pair, authenticated_farmer
):
    mock_pair.side_effect = LookupError(
        "Device not found"
    )

    response = client.post(
        "/api/devices/pair",
        json=PAIRING_PAYLOAD,
        headers=HEADERS
    )

    assert response.status_code == 403
    assert response.json()["detail"] == "Device pairing failed."


@patch("src.api.pair_device")
def test_invalid_device_id(
    mock_pair, authenticated_farmer
):
    response = client.post(
        "/api/devices/pair",
        json={
            "device_id": "INVALID/DEVICE",
            "pairing_code": "test-code"
        },
        headers=HEADERS
    )

    assert response.status_code == 422
    mock_pair.assert_not_called()


@patch("src.api.pair_device")
def test_missing_pairing_code(
    mock_pair, authenticated_farmer
):
    response = client.post(
        "/api/devices/pair",
        json={"device_id": DEVICE_ID},
        headers=HEADERS
    )

    assert response.status_code == 422
    mock_pair.assert_not_called()


@patch("src.api.pair_device")
def test_empty_pairing_code(
    mock_pair, authenticated_farmer
):
    response = client.post(
        "/api/devices/pair",
        json={
            "device_id": DEVICE_ID,
            "pairing_code": ""
        },
        headers=HEADERS
    )

    assert response.status_code == 422
    mock_pair.assert_not_called()


@patch("src.api.pair_device")
def test_reject_forged_farmer_identity(
    mock_pair, authenticated_farmer
):
    response = client.post(
        "/api/devices/pair",
        json={
            **PAIRING_PAYLOAD,
            "farmer_id": "F002",
            "owner_uid": "OTHER_USER"
        },
        headers=HEADERS
    )

    assert response.status_code == 422
    mock_pair.assert_not_called()


@patch("src.api.get_farmer_devices")
def test_get_farmer_devices(
    mock_devices, authenticated_farmer
):
    mock_devices.return_value = [
        {
            **PAIRED_DEVICE,
            "created_at": None,
            "paired_at": None,
            "pairing_code_hash": "private-hash"
        }
    ]

    response = client.get(
        "/api/devices",
        headers=HEADERS
    )

    assert response.status_code == 200

    data = response.json()

    assert data["total_devices"] == 1
    assert data["devices"][0]["device_id"] == DEVICE_ID
    assert "pairing_code_hash" not in data["devices"][0]

    mock_devices.assert_called_once_with("USER_001")


@patch("src.api.get_farmer_devices")
def test_empty_device_list(
    mock_devices, authenticated_farmer
):
    mock_devices.return_value = []

    response = client.get(
        "/api/devices",
        headers=HEADERS
    )

    assert response.status_code == 200
    assert response.json() == {
        "total_devices": 0,
        "devices": []
    }


@patch("src.api.verify_device_ownership")
def test_valid_device_ownership(
    mock_ownership, authenticated_farmer
):
    mock_ownership.return_value = True

    response = client.get(
        f"/api/devices/{DEVICE_ID}/ownership",
        headers=HEADERS
    )

    assert response.status_code == 200
    assert response.json() == {
        "device_id": DEVICE_ID,
        "is_owner": True
    }

    mock_ownership.assert_called_once_with(
        DEVICE_ID,
        "USER_001"
    )


@patch("src.api.verify_device_ownership")
def test_other_farmer_device_ownership(
    mock_ownership, authenticated_farmer
):
    mock_ownership.return_value = False

    response = client.get(
        f"/api/devices/{DEVICE_ID}/ownership",
        headers=HEADERS
    )

    assert response.status_code == 200
    assert response.json()["is_owner"] is False


@patch("src.api.verify_device_ownership")
def test_invalid_ownership_device_id(
    mock_ownership, authenticated_farmer
):
    mock_ownership.side_effect = ValueError(
        "Invalid device ID"
    )

    response = client.get(
        "/api/devices/ab/ownership",
        headers=HEADERS
    )

    assert response.status_code == 422
    