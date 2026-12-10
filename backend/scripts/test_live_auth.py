"""Live Firebase authentication verification."""

import requests
from getpass import getpass

BASE_URL = "http://127.0.0.1:8000"

AUTH_URL = (
    "https://identitytoolkit.googleapis.com"
    "/v1/accounts:signInWithPassword"
)


def login(api_key, email, password):

    response = requests.post(
        AUTH_URL,
        params={"key": api_key},
        json={
            "email": email,
            "password": password,
            "returnSecureToken": True
        },
        timeout=30
    )

    if response.status_code != 200:
        error = response.json().get("error", {})
        raise RuntimeError(
            error.get("message", "Authentication failed")
        )

    return response.json()["idToken"]


def initialize_profile(token):

    response = requests.post(
        f"{BASE_URL}/api/farmer/profile/initialize",
        headers={
            "Authorization": f"Bearer {token}"
        },
        timeout=30
    )

    response.raise_for_status()

    return response.json()


def verify_farmer(api_key, label, email):

    print(f"\nAuthenticating {label}...")

    password = getpass("Password: ")

    token = login(api_key, email, password)

    print("Firebase authentication: PASSED")

    profile = initialize_profile(token)

    print("Farmer profile initialization: PASSED")
    print("UID:", profile["uid"])
    print("Farmer ID:", profile["farmer_id"])

    return profile


def main():

    api_key = getpass("Firebase Web API key: ")

    farmer_a = verify_farmer(
        api_key,
        "Farmer A",
        "smartsoil.owner@example.com"
    )

    farmer_b = verify_farmer(
        api_key,
        "Farmer B",
        "smartsoil.other@example.com"
    )

    assert farmer_a["uid"] != farmer_b["uid"]
    assert farmer_a["farmer_id"] != farmer_b["farmer_id"]

    print("\nDistinct Firebase UIDs: PASSED")
    print("Distinct farmer IDs: PASSED")

    print("\nAll live authentication checks passed.")


if __name__ == "__main__":
    main()