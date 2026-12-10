"""Live soil retrieval, crop and dashboard integration tests."""

from getpass import getpass
from uuid import uuid4

import requests

from scripts.test_live_auth import login, initialize_profile

from src.firebase_service import db, save_soil_reading
from src.ml.predict_crop import FEATURE_RANGES


BASE_URL = "http://127.0.0.1:8000"

READING_A1 = {
    "N": 75,
    "P": 42,
    "K": 65,
    "pH": 6.7,
    "moisture": 52,
    "temperature": 29
}

READING_A2 = {
    "N": 90,
    "P": 45,
    "K": 43,
    "pH": 6.5,
    "moisture": 55,
    "temperature": 30
}

READING_B1 = {
    "N": 40,
    "P": 60,
    "K": 80,
    "pH": 7.2,
    "moisture": 35,
    "temperature": 27
}


def check(condition, message):

    if not condition:
        raise AssertionError(message)

    print(f"{message}: PASSED")


def request(method, endpoint, token=None,
            payload=None, params=None):

    headers = {}

    if token:
        headers["Authorization"] = f"Bearer {token}"

    return requests.request(
        method,
        f"{BASE_URL}{endpoint}",
        headers=headers,
        json=payload,
        params=params,
        timeout=60
    )


def get_response(endpoint, token=None, params=None):

    response = request(
        "GET",
        endpoint,
        token=token,
        params=params
    )

    if response.status_code != 200:
        raise RuntimeError(
            f"{endpoint}: HTTP {response.status_code}"
        )

    return response.json()


def validate_crops(data):

    recommendations = data["recommendations"]

    check(
        len(recommendations) == 3,
        "Three crop recommendations returned"
    )

    check(
        all(
            isinstance(item["crop"], str)
            and item["crop"]
            for item in recommendations
        ),
        "Valid crop names"
    )

    scores = [
        item["confidence"]
        for item in recommendations
    ]

    check(
        all(0 <= score <= 100 for score in scores),
        "Valid confidence percentages"
    )

    check(
        scores == sorted(scores, reverse=True),
        "Recommendations ranked by confidence"
    )


def main():

    created_readings = []

    api_key = getpass("Firebase Web API key: ")

    token_a = login(
        api_key,
        "smartsoil.owner@example.com",
        getpass("Farmer A password: ")
    )

    token_b = login(
        api_key,
        "smartsoil.other@example.com",
        getpass("Farmer B password: ")
    )

    profile_a = initialize_profile(token_a)
    profile_b = initialize_profile(token_b)

    farmer_a = profile_a["farmer_id"]
    farmer_b = profile_b["farmer_id"]

    check(
        farmer_a != farmer_b,
        "Distinct farmer identities"
    )

    suffix = uuid4().hex[:12]

    device_a = f"ESP32_TEST_A_{suffix}"
    device_b = f"ESP32_TEST_B_{suffix}"

    coordinates = {
        "latitude": 26.9124,
        "longitude": 75.7873
    }

    try:

        print("\n--- Farmer profile retrieval ---")

        actual_a = get_response(
            "/api/farmer/profile",
            token_a
        )

        actual_b = get_response(
            "/api/farmer/profile",
            token_b
        )

        check(
            actual_a == profile_a,
            "Farmer A profile retrieval"
        )

        check(
            actual_b == profile_b,
            "Farmer B profile retrieval"
        )

        print("\n--- Creating temporary soil readings ---")

        id_a1 = save_soil_reading(
            farmer_a,
            device_a,
            READING_A1
        )

        created_readings.append(id_a1)

        id_a2 = save_soil_reading(
            farmer_a,
            device_a,
            READING_A2
        )

        created_readings.append(id_a2)

        id_b1 = save_soil_reading(
            farmer_b,
            device_b,
            READING_B1
        )

        created_readings.append(id_b1)

        check(
            len(set(created_readings)) == 3,
            "Three unique soil readings stored"
        )

        print("\n--- Latest soil readings ---")

        latest_a = get_response(
            "/api/soil/latest",
            token_a
        )

        latest_b = get_response(
            "/api/soil/latest",
            token_b
        )

        check(
            latest_a["id"] == id_a2,
            "Farmer A latest reading"
        )

        check(
            latest_b["id"] == id_b1,
            "Farmer B latest reading"
        )

        check(
            latest_a["farmer_id"] == farmer_a,
            "Farmer A reading ownership"
        )

        check(
            latest_b["farmer_id"] == farmer_b,
            "Farmer B reading ownership"
        )

        check(
            all(
                latest_a[key] == value
                for key, value in READING_A2.items()
            ),
            "Farmer A sensor values preserved"
        )

        check(
            all(
                latest_b[key] == value
                for key, value in READING_B1.items()
            ),
            "Farmer B sensor values preserved"
        )

        print("\n--- Historical soil readings ---")

        history_a = get_response(
            "/api/soil/history",
            token_a
        )

        history_b = get_response(
            "/api/soil/history",
            token_b
        )

        readings_a = history_a["readings"]
        readings_b = history_b["readings"]

        ids_a = {
            item["id"] for item in readings_a
        }

        ids_b = {
            item["id"] for item in readings_b
        }

        check(
            {id_a1, id_a2}.issubset(ids_a),
            "Farmer A historical readings"
        )

        check(
            id_b1 in ids_b,
            "Farmer B historical readings"
        )

        check(
            history_a["total_readings"]
            == len(readings_a),
            "Farmer A history count"
        )

        check(
            history_b["total_readings"]
            == len(readings_b),
            "Farmer B history count"
        )

        check(
            all(
                item["farmer_id"] == farmer_a
                for item in readings_a
            ),
            "Farmer A history isolation"
        )

        check(
            all(
                item["farmer_id"] == farmer_b
                for item in readings_b
            ),
            "Farmer B history isolation"
        )

        check(
            ids_a.isdisjoint(ids_b),
            "Cross-account soil data isolation"
        )

        check(
            readings_a[0]["id"] == id_a2,
            "Latest-first historical ordering"
        )

        print("\n--- Manual crop prediction ---")

        response = request(
            "POST",
            "/api/crops/predict",
            payload={
                "N": 90,
                "P": 42,
                "K": 43,
                "temperature": 20.9,
                "humidity": 82.0,
                "ph": 6.5
            }
        )

        check(
            response.status_code == 200,
            "Manual crop prediction endpoint"
        )

        validate_crops(response.json())

        print("\n--- Live weather retrieval ---")

        weather = get_response(
            "/api/weather/current",
            params=coordinates
        )

        check(
            0 <= weather["humidity"] <= 100,
            "Weather humidity validation"
        )

        check(
            weather["rainfall"] >= 0,
            "Weather rainfall validation"
        )

        check(
            weather["rainfall_period"]
            == "16-day forecast (mm)",
            "Weather forecast period"
        )

        print("\n--- Latest soil crop prediction ---")

        weather_in_range = all(
            FEATURE_RANGES[field][0]
            <= weather[field]
            <= FEATURE_RANGES[field][1]
            for field in ("temperature", "humidity")
        )

        crop_response = request(
            "GET",
            "/api/crops/predict/latest",
            token_a,
            params=coordinates
        )

        if weather_in_range:

            check(
                crop_response.status_code == 200,
                "Latest soil crop prediction"
            )

            validate_crops(crop_response.json())

        else:

            check(
                crop_response.status_code == 422,
                "Out-of-range weather rejected"
            )

            print(
                "Live successful crop prediction deferred: "
                "weather outside model training ranges."
            )

        print("\n--- Farmer dashboards ---")

        dashboard_a = get_response(
            "/api/dashboard",
            token_a,
            params=coordinates
        )

        dashboard_b = get_response(
            "/api/dashboard",
            token_b,
            params=coordinates
        )

        check(
            dashboard_a["farmer"] == profile_a,
            "Farmer A dashboard identity"
        )

        check(
            dashboard_b["farmer"] == profile_b,
            "Farmer B dashboard identity"
        )

        check(
            dashboard_a["soil"]["id"] == id_a2,
            "Farmer A dashboard soil data"
        )

        check(
            dashboard_b["soil"]["id"] == id_b1,
            "Farmer B dashboard soil data"
        )

        check(
            dashboard_a["weather"] is not None,
            "Farmer A dashboard weather"
        )

        check(
            dashboard_b["weather"] is not None,
            "Farmer B dashboard weather"
        )

        if weather_in_range:

            check(
                dashboard_a["crops"] is not None,
                "Farmer A dashboard recommendations"
            )

            validate_crops(dashboard_a["crops"])

            check(
                dashboard_b["crops"] is not None,
                "Farmer B dashboard recommendations"
            )

            validate_crops(dashboard_b["crops"])

        else:

            check(
                dashboard_a["crops"] is None,
                "Farmer A unavailable crops handled"
            )

            check(
                dashboard_b["crops"] is None,
                "Farmer B unavailable crops handled"
            )

        print("\n--- Authentication enforcement ---")

        for endpoint in [
            "/api/farmer/profile",
            "/api/soil/latest",
            "/api/soil/history",
            "/api/crops/predict/latest",
            "/api/dashboard"
        ]:

            response = request("GET", endpoint)

            check(
                response.status_code == 401,
                f"Unauthorized access blocked: {endpoint}"
            )

        print("\nAll executed live soil checks passed.")

    finally:

        print("\n--- Temporary data cleanup ---")

        cleanup_failed = []

        for reading_id in created_readings:

            try:

                document = (
                    db.collection("soil_readings")
                    .document(reading_id)
                )

                document.delete()

                check(
                    not document.get().exists,
                    f"Temporary reading removed: {reading_id}"
                )

            except Exception:

                cleanup_failed.append(reading_id)

        if cleanup_failed:

            print("Manual cleanup required:")

            for reading_id in cleanup_failed:
                print(reading_id)

            raise RuntimeError(
                "Temporary data cleanup incomplete."
            )

        print("Temporary soil data cleanup completed.")


if __name__ == "__main__":
    main()
