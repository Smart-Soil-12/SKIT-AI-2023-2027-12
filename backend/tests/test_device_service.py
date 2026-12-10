import pytest
from unittest.mock import patch, MagicMock
from firebase_admin import firestore

from src.device_service import (
    validate_device_id,
    hash_pairing_code,
    provision_device,
    pair_device,
    get_farmer_devices,
    verify_device_ownership
)


FARMER = {
    "uid": "USER_001",
    "farmer_id": "F001"
}

DEVICE_ID = "ESP32_TEST_001"
PAIRING_CODE = "test-secure-pairing-code"


def test_valid_device_id():
    assert validate_device_id(DEVICE_ID) == DEVICE_ID


@pytest.mark.parametrize("device_id", [
    "",
    "a",
    "ESP32/001",
    "ESP32 001",
    None
])
def test_invalid_device_id(device_id):
    with pytest.raises(ValueError):
        validate_device_id(device_id)


def test_pairing_code_hash():
    result = hash_pairing_code(PAIRING_CODE)

    assert len(result) == 64
    assert result != PAIRING_CODE
    assert result == hash_pairing_code(PAIRING_CODE)


def test_different_pairing_codes():
    assert hash_pairing_code("code1") != hash_pairing_code("code2")


@patch("src.device_service.db")
def test_provision_device(mock_db):
    document = mock_db.collection.return_value.document.return_value

    result = provision_device(DEVICE_ID)

    assert result["device_id"] == DEVICE_ID
    assert result["status"] == "unclaimed"

    saved = document.create.call_args.args[0]

    assert saved["owner_uid"] is None
    assert saved["farmer_id"] is None
    assert saved["pairing_code_hash"] == hash_pairing_code(
        result["pairing_code"]
    )
    assert "pairing_code" not in saved


@patch("src.device_service.db")
def test_duplicate_device(mock_db):
    from google.api_core.exceptions import AlreadyExists

    document = mock_db.collection.return_value.document.return_value
    document.create.side_effect = AlreadyExists("Device already exists")

    with pytest.raises(AlreadyExists):
        provision_device(DEVICE_ID)


def prepare_device(mock_db, exists=True, status="unclaimed"):
    document = mock_db.collection.return_value.document.return_value

    snapshot = MagicMock()
    snapshot.exists = exists

    snapshot.to_dict.return_value = {
        "device_id": DEVICE_ID,
        "status": status,
        "owner_uid": None if status == "unclaimed" else "OTHER_USER",
        "farmer_id": None if status == "unclaimed" else "F002",
        "pairing_code_hash": hash_pairing_code(PAIRING_CODE)
    }

    document.get.return_value = snapshot

    return document


@patch("src.device_service.firestore.transactional", lambda fn: fn)
@patch("src.device_service.db")
def test_successful_pairing(mock_db):
    document = prepare_device(mock_db)

    result = pair_device(
        DEVICE_ID,
        PAIRING_CODE,
        FARMER
    )

    assert result["owner_uid"] == "USER_001"
    assert result["farmer_id"] == "F001"
    assert result["status"] == "paired"

    transaction = mock_db.transaction.return_value

    transaction.update.assert_called_once()

    args = transaction.update.call_args.args

    assert args[0] == document
    assert args[1]["owner_uid"] == "USER_001"
    assert args[1]["farmer_id"] == "F001"
    assert args[1]["status"] == "paired"
    assert args[1]["pairing_code_hash"] is firestore.DELETE_FIELD


@patch("src.device_service.firestore.transactional", lambda fn: fn)
@patch("src.device_service.db")
def test_wrong_pairing_code(mock_db):
    prepare_device(mock_db)

    with pytest.raises(PermissionError):
        pair_device(DEVICE_ID, "wrong-code", FARMER)

    mock_db.transaction.return_value.update.assert_not_called()


@patch("src.device_service.firestore.transactional", lambda fn: fn)
@patch("src.device_service.db")
def test_already_paired_device(mock_db):
    prepare_device(mock_db, status="paired")

    with pytest.raises(PermissionError):
        pair_device(DEVICE_ID, PAIRING_CODE, FARMER)

    mock_db.transaction.return_value.update.assert_not_called()


@patch("src.device_service.firestore.transactional", lambda fn: fn)
@patch("src.device_service.db")
def test_nonexistent_device(mock_db):
    prepare_device(mock_db, exists=False)

    with pytest.raises(LookupError):
        pair_device(DEVICE_ID, PAIRING_CODE, FARMER)

    mock_db.transaction.return_value.update.assert_not_called()


def test_invalid_farmer_profile():
    with pytest.raises(ValueError):
        pair_device(DEVICE_ID, PAIRING_CODE, {})


@patch("src.device_service.db")
def test_get_farmer_devices(mock_db):
    document = MagicMock()
    document.id = DEVICE_ID

    document.to_dict.return_value = {
        "owner_uid": "USER_001",
        "farmer_id": "F001",
        "status": "paired",
        "pairing_code_hash": "private-hash"
    }

    collection = mock_db.collection.return_value
    query = collection.where.return_value
    query.stream.return_value = [document]

    result = get_farmer_devices("USER_001")

    assert len(result) == 1
    assert result[0]["device_id"] == DEVICE_ID
    assert result[0]["owner_uid"] == "USER_001"
    assert "pairing_code_hash" not in result[0]

    field_filter = collection.where.call_args.kwargs["filter"]

    assert field_filter.field_path == "owner_uid"
    assert field_filter.value == "USER_001"


@patch("src.device_service.db")
def test_empty_device_list(mock_db):
    mock_db.collection.return_value.where.return_value.stream.return_value = []

    assert get_farmer_devices("USER_001") == []


@patch("src.device_service.db")
def test_correct_device_owner(mock_db):
    document = prepare_device(mock_db, status="paired")

    document.get.return_value.to_dict.return_value["owner_uid"] = "USER_001"

    assert verify_device_ownership(DEVICE_ID, "USER_001") is True


@patch("src.device_service.db")
def test_wrong_device_owner(mock_db):
    prepare_device(mock_db, status="paired")

    assert verify_device_ownership(DEVICE_ID, "USER_001") is False


@patch("src.device_service.db")
def test_unclaimed_device_ownership(mock_db):
    prepare_device(mock_db)

    assert verify_device_ownership(DEVICE_ID, "USER_001") is False


@patch("src.device_service.db")
def test_missing_device_ownership(mock_db):
    prepare_device(mock_db, exists=False)

    assert verify_device_ownership(DEVICE_ID, "USER_001") is False