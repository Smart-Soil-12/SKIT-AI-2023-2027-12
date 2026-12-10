"""Live device pairing and ownership integration tests."""

from datetime import datetime, timezone
from getpass import getpass
from uuid import uuid4

import requests

from scripts.test_live_auth import (
    login,
    initialize_profile
)

from src.device_service import provision_device
from src.firebase_service import db


BASE_URL = "http://127.0.0.1:8000"


def request(method, endpoint, token, payload=None):

    return requests.request(
        method,
        f"{BASE_URL}{endpoint}",
        headers={
            "Authorization": f"Bearer {token}"
        },
        json=payload,
        timeout=30
    )


def check(condition, message):

    if not condition:
        raise AssertionError(message)

    print(f"{message}: PASSED")


def main():

    api_key = getpass("Firebase Web API key: ")

    print("\nAuthenticating Farmer A...")

    token_a = login(
        api_key,
        "smartsoil.owner@example.com",
        getpass("Farmer A password: ")
    )

    profile_a = initialize_profile(token_a)

    print("Farmer A authentication: PASSED")

    print("\nAuthenticating Farmer B...")

    token_b = login(
        api_key,
        "smartsoil.other@example.com",
        getpass("Farmer B password: ")
    )

    profile_b = initialize_profile(token_b)

    print("Farmer B authentication: PASSED")

    check(
        profile_a["uid"] != profile_b["uid"],
        "Distinct farmer accounts"
    )

    check(
        profile_a["farmer_id"] != profile_b["farmer_id"],
        "Distinct farmer IDs"
    )

    timestamp = datetime.now(timezone.utc).strftime(
        "%Y%m%d_%H%M%S"
    )

    device_id = (
        f"ESP32_TEST_{timestamp}_{uuid4().hex[:8]}"
    )

    print("\nProvisioning fresh test device...")

    device = provision_device(device_id)

    pairing_code = device["pairing_code"]

    print("Device ID:", device_id)
    print("Device provisioning: PASSED")

    document = (
        db.collection("devices")
        .document(device_id)
    )

    # Test 1: Incorrect pairing code

    response = request(
        "POST",
        "/api/devices/pair",
        token_a,
        {
            "device_id": device_id,
            "pairing_code": "incorrect-code"
        }
    )

    check(
        response.status_code == 403,
        "Incorrect pairing code rejected"
    )

    # Test 2: Correct pairing code

    response = request(
        "POST",
        "/api/devices/pair",
        token_a,
        {
            "device_id": device_id,
            "pairing_code": pairing_code
        }
    )

    check(
        response.status_code == 200,
        "Successful device pairing"
    )

    paired = response.json()

    check(
        paired["owner_uid"] == profile_a["uid"],
        "Correct owner UID assigned"
    )

    check(
        paired["farmer_id"] == profile_a["farmer_id"],
        "Correct farmer ID assigned"
    )

    # Test 3: Verify Firestore document

    stored = document.get().to_dict()

    check(
        stored["status"] == "paired",
        "Firestore device status updated"
    )

    check(
        stored["owner_uid"] == profile_a["uid"],
        "Firestore owner UID verified"
    )

    check(
        stored["farmer_id"] == profile_a["farmer_id"],
        "Firestore farmer ID verified"
    )

    check(
        "pairing_code_hash" not in stored,
        "Pairing code hash removed"
    )

    check(
        stored["paired_at"] is not None,
        "Pairing timestamp recorded"
    )

    # Test 4: Farmer A device retrieval

    response = request(
        "GET",
        "/api/devices",
        token_a
    )

    check(
        response.status_code == 200,
        "Farmer A device retrieval"
    )

    devices_a = response.json()["devices"]

    check(
        any(
            item["device_id"] == device_id
            for item in devices_a
        ),
        "Device visible to Farmer A"
    )

    # Test 5: Farmer A ownership

    response = request(
        "GET",
        f"/api/devices/{device_id}/ownership",
        token_a
    )

    check(
        response.status_code == 200
        and response.json()["is_owner"] is True,
        "Farmer A ownership verified"
    )

    # Test 6: Farmer B device retrieval

    response = request(
        "GET",
        "/api/devices",
        token_b
    )

    check(
        response.status_code == 200,
        "Farmer B device retrieval"
    )

    devices_b = response.json()["devices"]

    check(
        not any(
            item["device_id"] == device_id
            for item in devices_b
        ),
        "Device hidden from Farmer B"
    )

    # Test 7: Farmer B ownership

    response = request(
        "GET",
        f"/api/devices/{device_id}/ownership",
        token_b
    )

    check(
        response.status_code == 200
        and response.json()["is_owner"] is False,
        "Farmer B ownership rejected"
    )

    # Test 8: Farmer B attempts to claim device

    response = request(
        "POST",
        "/api/devices/pair",
        token_b,
        {
            "device_id": device_id,
            "pairing_code": pairing_code
        }
    )

    check(
        response.status_code == 403,
        "Unauthorized device claim rejected"
    )

    # Test 9: Farmer A attempts duplicate pairing

    response = request(
        "POST",
        "/api/devices/pair",
        token_a,
        {
            "device_id": device_id,
            "pairing_code": pairing_code
        }
    )

    check(
        response.status_code == 403,
        "Duplicate pairing rejected"
    )

    # Test 10: Verify ownership remains unchanged

    stored = document.get().to_dict()

    check(
        stored["owner_uid"] == profile_a["uid"]
        and stored["farmer_id"] == profile_a["farmer_id"],
        "Original ownership preserved"
    )

    print("\nAll live device integration checks passed.")
    print("Test device retained for inspection.")
    print("Device ID:", device_id)


if __name__ == "__main__":
    main()