
# SmartSoil AI — Backend API Integration Guide

## 1. Project Information

- Project: SmartSoil AI
- Project ID: SKIT/AI/2023-2027/12
- API Version: 1.0.0
- Backend Framework: FastAPI
- Database: Firebase Firestore
- Authentication: Firebase Authentication
- Frontend: Flutter
- Development Sprint: Sprint 6

## 2. Start the Backend

Run from the backend directory:

    python -m uvicorn src.api:app --reload

Local base URL:

    http://127.0.0.1:8000

Swagger documentation:

    http://127.0.0.1:8000/docs

OpenAPI specification:

    http://127.0.0.1:8000/openapi.json

## 3. Flutter Connectivity

Select the base URL according to the environment.

| Environment | Base URL |
|---|---|
| Local desktop | http://127.0.0.1:8000 |
| Android emulator | http://10.0.2.2:8000 |
| Physical Android device | http://HOST_LAN_IP:8000 |
| Production | Deployed HTTPS backend URL |

For physical device testing, start the backend using:

    python -m uvicorn src.api:app --host 0.0.0.0 --port 8000

The phone and development computer must be connected
to the same accessible local network.

Development HTTP connections may require Android
network security configuration.

Production deployment must use HTTPS.

## 4. Authentication Workflow

1. Register or sign in using Firebase Authentication.
2. Retrieve the Firebase ID token.
3. Call POST /api/farmer/profile/initialize.
4. Retrieve the authenticated farmer profile.
5. Pair a provisioned device when available.
6. Retrieve dashboard and soil readings.
7. Refresh the Firebase token when required.

Protected endpoints require:

    Authorization: Bearer <FIREBASE_ID_TOKEN>

JSON POST requests require:

    Content-Type: application/json

Never store Firebase Admin service account credentials
inside the Flutter application.

Farmer identity is derived from the verified token
and the corresponding Firestore farmer profile.

The frontend must not supply arbitrary farmer IDs
to retrieve another farmer's data.

## 5. API Endpoint Reference

| Method | Endpoint | Authentication |
|---|---|---|
| GET | /health | No |
| GET | /api/weather/current | No |
| POST | /api/crops/predict | No |
| GET | /api/soil/latest | Yes |
| GET | /api/soil/history | Yes |
| POST | /api/farmer/profile/initialize | Yes |
| GET | /api/farmer/profile | Yes |
| GET | /api/crops/predict/latest | Yes |
| GET | /api/dashboard | Yes |
| POST | /api/devices/pair | Yes |
| GET | /api/devices | Yes |
| GET | /api/devices/{device_id}/ownership | Yes |

All documented successful endpoints return HTTP 200.

Complete request and response examples are available in:

    docs/api_examples.json

These examples contain illustrative data rather than
captured production readings.

## 6. Farmer Profile

The farmer profile contains:

- uid: Firebase user identifier.
- farmer_id: Unique application-level farmer identifier.
- email: User email address, which may be null.

The profile initialization endpoint does not require
a JSON request body.

Repeated initialization returns the existing profile
instead of generating a new farmer identity.

## 7. Soil Monitoring

The latest soil endpoint returns the most recent
reading associated with the authenticated farmer.

The historical endpoint returns:

- total_readings
- readings

Readings are ordered from newest to oldest.

### Soil Reading Fields

| Field | Type | Description |
|---|---|---|
| id | String | Firestore reading identifier |
| farmer_id | String | Farmer identifier |
| device_id | String | Device identifier |
| timestamp | DateTime | ISO 8601 reading timestamp |
| pH | Number | Soil acidity or alkalinity |
| moisture | Number | Soil moisture percentage |
| N | Number | Nitrogen sensor value |
| P | Number | Phosphorus sensor value |
| K | Number | Potassium sensor value |
| temperature | Number | Soil reading temperature in Celsius |

NPK measurement units and sensor calibration must
be confirmed before real-world agricultural use.

### Soil Response Validation Ranges

| Parameter | Minimum | Maximum |
|---|---:|---:|
| pH | 0 | 14 |
| Moisture | 0 | 100 |
| N | 0 | 1000 |
| P | 0 | 1000 |
| K | 0 | 1000 |
| Temperature | -40 | 80 |

These are backend validation ranges, not recommended
agricultural operating ranges.

If no soil readings exist:

- Latest soil endpoint returns HTTP 404.
- Historical endpoint returns an empty readings list.

## 8. Weather Integration

Weather-enabled endpoints accept optional query
parameters:

- latitude: Between -90 and 90.
- longitude: Between -180 and 180.

Default coordinates:

- Latitude: 26.9124
- Longitude: 75.7873
- Location: Jaipur

Weather response fields:

- temperature: Today's mean air temperature in Celsius.
- humidity: Current relative air humidity percentage.
- rainfall: Cumulative 16-day forecast precipitation in mm.
- rainfall_period: Forecast period description.
- time: Weather date in YYYY-MM-DD format.

Rainfall is displayed separately and is not used
as an input to the current crop recommendation model.

### Weather Data Validation

The weather service validates the following:

- Finite temperature and humidity measurements.
- Relative humidity between 0 and 100 percent.
- Non-negative and finite precipitation values.
- Availability of all 16 forecast days.
- Consecutive forecast dates.
- Complete forecast data before reporting cumulative rainfall.

Missing precipitation values are not replaced with zero.

If the forecast is incomplete or invalid, the weather display
endpoint returns HTTP 502 rather than misleading weather data.

Weather information is retrieved when requested and is not
persisted in Firebase.

## 9. Crop Recommendation

The current model accepts six input features.

| Feature | Minimum | Maximum |
|---|---:|---:|
| N | 0 | 140 |
| P | 5 | 145 |
| K | 5 | 205 |
| temperature | 8.825675 | 43.675493 |
| humidity | 14.258040 | 99.981876 |
| ph | 3.504752 | 9.935091 |

The manual prediction endpoint accepts all six
features in the JSON request body.

The latest soil prediction endpoint obtains:

- N, P, K and pH from the latest farmer soil reading.
- Temperature and humidity from the weather service.

Important:

The soil response uses pH.
The crop prediction request uses ph.

The current implementation returns three ranked
crop recommendations with confidence percentages.

Confidence represents the model's predicted class
probability, not a guarantee of crop suitability.

The model achieved 96.82% held-out test accuracy
during Sprint 5 evaluation.

This accuracy does not establish field performance.

Inputs outside the model's supported ranges are
rejected instead of forcing predictions.

### Independence from Rainfall

Crop prediction requires temperature and humidity from the
weather service, but does not require rainfall.

If valid temperature and humidity are available, crop prediction
can proceed even when the rainfall forecast is missing,
incomplete or invalid.

Missing or invalid temperature and humidity prevent prediction.

The existing six-feature crop recommendation model remains
unchanged. No artificial weather values are substituted.

Valid soil inputs and supported model feature ranges are still
required for successful crop prediction.

## 10. Dashboard Integration

The dashboard endpoint combines:

- farmer
- soil
- weather
- crops

The farmer object is required.

The soil, weather and crops objects may be null.

Flutter must handle unavailable data without crashing.

Recommended dashboard states:

- Loading
- Complete data available
- No soil readings available
- Weather unavailable
- Crop recommendations unavailable
- Authentication expired
- Network failure

### Partial Dashboard Availability

Dashboard components must be handled independently.

| Condition | Soil | Weather | Crops |
|---|---|---|---|
| Complete valid data | Available | Available | Available |
| Invalid rainfall forecast | Available | Null | Available |
| Weather service unavailable | Available | Null | Null |
| No soil readings | Null | Available | Null |
| Crop model unavailable | Available | Available | Null |

These examples assume that other required inputs are valid.

The dashboard makes a single weather service request.

Flutter must continue displaying valid soil readings and crop
recommendations even when the weather object is null.

Unavailable values must not be replaced with simulated readings
that are presented as live measurements.

## 11. Device Pairing

Devices are provisioned using an administrator-side
Python script.

The farmer submits:

    {
        "device_id": "ESP32_SAMPLE_001",
        "pairing_code": "<DEVICE_PAIRING_CODE>"
    }

Endpoint:

    POST /api/devices/pair

The backend:

1. Verifies the Firebase ID token.
2. Retrieves the authenticated farmer profile.
3. Validates the device identifier.
4. Verifies the pairing code.
5. Assigns the device to the authenticated farmer.
6. Removes the stored pairing code hash.

Device assignment uses a Firestore transaction.

The pairing code cannot be reused after successful
pairing.

The device listing endpoint returns only devices
owned by the authenticated farmer.

The ownership endpoint returns:

    {
        "device_id": "ESP32_SAMPLE_001",
        "is_owner": true
    }

Device ownership does not yet provide authenticated
hardware-to-backend sensor ingestion.

## 12. Error Handling

| HTTP Status | Meaning |
|---|---|
| 200 | Successful request |
| 401 | Missing, invalid or expired authentication |
| 403 | Invalid farmer profile or failed device pairing |
| 404 | No soil readings available |
| 422 | Invalid request or prediction inputs |
| 502 | Weather service unavailable or invalid response |
| 503 | Crop prediction model unavailable |

The detail field may contain either a string
or an array of validation error objects.

Flutter must support both formats.

For HTTP 401, refresh the authentication token
or request the user to sign in again.

For HTTP 404, display an appropriate empty state.

For HTTP 502 or 503, display service unavailability
and allow a later retry.

## 13. Security Requirements

- Use Firebase ID tokens for protected API requests.
- Never expose Firebase Admin credentials.
- Never expose device pairing codes in application logs.
- Do not accept frontend-supplied farmer identities.
- Use authenticated backend endpoints for Firestore data.
- Use HTTPS in production.
- Keep private configuration files outside GitHub.

Direct Firestore client access is currently denied
by the configured Firestore security rules.

Firebase Admin SDK operations are governed by IAM
permissions and bypass client security rules.

## 14. Testing and Verification

Verification date: 10 December 2026.

Automated regression tests:

- Sprint 6 regression baseline: 151 passed.
- Current Sprint 7 regression result: 195 passed.
- 0 failed.
- 1 non-blocking dependency deprecation warning.

API contract tests:

- 23 passed.
- 12 documented endpoints.
- 14 documented error examples.

Live integration verification:

- Firebase authentication.
- Farmer profile initialization and retrieval.
- Device provisioning and pairing.
- Device ownership isolation.
- Soil reading storage and retrieval.
- Cross-account soil data isolation.
- Historical reading ordering.
- Manual crop prediction.
- Live weather retrieval.
- Latest soil crop prediction.
- Farmer dashboard retrieval.
- Unauthorized access rejection.
- Temporary soil reading cleanup.

All three temporary soil readings created during
the live soil integration test were removed.
### Sprint 7 Backend Regression Verification

Verification date: 25 December 2026.

- Previous regression baseline: 151 passing tests.
- New weather service tests: 29.
- New weather and prediction integration tests: 15.
- Total automated tests: 195 passed.
- Failed tests: 0.
- Existing deprecation warnings: 1.

Live integration verification completed successfully for:

- Firebase authentication.
- Farmer profile retrieval.
- Latest and historical soil readings.
- Cross-account soil data isolation.
- Open-Meteo weather retrieval.
- Crop prediction.
- Dashboard integration.
- Authentication enforcement.
- Temporary test data cleanup.

Flutter runtime integration remains pending.

## 15. Known Limitations

- Physical ESP32 sensor ingestion is not yet verified.
- Device-specific ingestion authentication is pending.
- Concurrent device pairing has not been live tested.
- Flutter live integration is in progress during Sprint 7.
- Full end-to-end Flutter runtime testing is pending.
- Soil history does not currently support pagination.
- Production deployment is pending.
- API rate limiting is not implemented.
- Sensor calibration and NPK units require verification.
- Crop recommendations require agricultural validation.
- Seasonal weather forecasting is not implemented.

### Flutter Source Review

Review date: 25 December 2026.

The reviewed Flutter source contains API client methods for
the 12 Sprint 6 backend endpoints.

The following integration issues were identified:

- Live network communication is disabled by default.
- The authentication service uses mock users and tokens.
- Genuine Firebase ID tokens must be passed to protected APIs.
- Farmer and device identifiers are hardcoded in several screens.
- Simulated soil readings may be returned when API requests fail.
- Default wind speed and apparent temperature values are not
  supplied by the current backend weather endpoint.
- The Flutter web HTTP transport currently returns null.

Required Flutter integration changes:

1. Enable live networking for integration builds.
2. Configure the backend base URL for the testing environment.
3. Implement genuine Firebase authentication.
4. Retrieve and use the authenticated farmer profile.
5. Retrieve paired devices using authenticated endpoints.
6. Distinguish simulated, unavailable, cached and live data.
7. Handle independently nullable dashboard response objects.
8. Display only verified weather measurements as live data.

The backend must retain authentication enforcement and
farmer-specific data isolation throughout integration.

## 16. Supporting Files

- docs/api_examples.json
- docs/DATA_FLOW.md
- docs/CROP_DATASET_REVIEW.md
- src/api.py
- src/response_models.py
- src/firebase_auth.py
- src/firebase_service.py
- src/device_service.py
- src/weather_service.py
- src/ml/predict_crop.py
- tests/test_api_examples.py
- scripts/test_live_auth.py
- scripts/test_live_device.py
- scripts/test_live_soil.py
- tests/test_weather_service.py
- tests/test_weather_prediction_independence.py

## 17. Conclusion

The backend provides standardized API interfaces
for authenticated soil monitoring, farmer profiles,
device ownership, weather information, crop
recommendations and dashboard retrieval.

The documented interfaces are ready for development
and integration with the Flutter application.
