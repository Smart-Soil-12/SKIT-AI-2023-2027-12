from unittest.mock import patch

from fastapi.testclient import TestClient
from firebase_admin import auth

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


def test_profile_without_token():
    response = client.get("/api/farmer/profile")

    assert response.status_code == 401


def test_initialize_without_token():
    response = client.post(
        "/api/farmer/profile/initialize"
    )

    assert response.status_code == 401


@patch("src.api.get_authenticated_farmer_profile")
def test_get_farmer_profile(mock_profile):

    mock_profile.return_value = SAMPLE_PROFILE

    response = client.get(
        "/api/farmer/profile",
        headers=HEADERS
    )

    assert response.status_code == 200
    assert response.json() == SAMPLE_PROFILE

    mock_profile.assert_called_once_with("test_token")


@patch("src.api.initialize_farmer_profile")
def test_initialize_farmer_profile(mock_initialize):

    mock_initialize.return_value = SAMPLE_PROFILE

    response = client.post(
        "/api/farmer/profile/initialize",
        headers=HEADERS
    )

    assert response.status_code == 200
    assert response.json() == SAMPLE_PROFILE

    mock_initialize.assert_called_once_with("test_token")


@patch("src.api.get_authenticated_farmer_profile")
def test_profile_invalid_token(mock_profile):

    mock_profile.side_effect = auth.InvalidIdTokenError(
        "Invalid token"
    )

    response = client.get(
        "/api/farmer/profile",
        headers=HEADERS
    )

    assert response.status_code == 401


@patch("src.api.initialize_farmer_profile")
def test_initialize_invalid_token(mock_initialize):

    mock_initialize.side_effect = auth.InvalidIdTokenError(
        "Invalid token"
    )

    response = client.post(
        "/api/farmer/profile/initialize",
        headers=HEADERS
    )

    assert response.status_code == 401


@patch("src.api.get_authenticated_farmer_profile")
def test_missing_farmer_profile(mock_profile):

    mock_profile.side_effect = ValueError(
        "No farmer profile found"
    )

    response = client.get(
        "/api/farmer/profile",
        headers=HEADERS
    )

    assert response.status_code == 403


@patch("src.api.initialize_farmer_profile")
def test_invalid_existing_profile(mock_initialize):

    mock_initialize.side_effect = ValueError(
        "Farmer ID is missing from profile"
    )

    response = client.post(
        "/api/farmer/profile/initialize",
        headers=HEADERS
    )

    assert response.status_code == 403