from unittest.mock import patch
from types import SimpleNamespace

import pytest

from src.firebase_auth import register_user


@patch("src.firebase_auth.db")
@patch("src.firebase_auth.auth")
def test_automatic_farmer_profile(mock_auth, mock_db):

    mock_auth.create_user.return_value = SimpleNamespace(
        uid="TEST_USER_001"
    )

    uid = register_user(
        "test@example.com",
        "TestPassword123"
    )

    assert uid == "TEST_USER_001"

    mock_auth.create_user.assert_called_once_with(
        email="test@example.com",
        password="TestPassword123"
    )

    mock_db.collection.assert_called_once_with("farmers")

    collection = mock_db.collection.return_value

    collection.document.assert_called_once_with(
        "TEST_USER_001"
    )

    document = collection.document.return_value

    document.create.assert_called_once()

    profile = document.create.call_args.args[0]

    assert profile["uid"] == "TEST_USER_001"
    assert profile["email"] == "test@example.com"
    assert profile["farmer_id"].startswith("F_")
    assert "created_at" in profile


@patch("src.firebase_auth.db")
@patch("src.firebase_auth.auth")
def test_unique_farmer_ids(mock_auth, mock_db):

    mock_auth.create_user.side_effect = [
        SimpleNamespace(uid="USER_001"),
        SimpleNamespace(uid="USER_002")
    ]

    register_user("user1@example.com", "Password123")
    register_user("user2@example.com", "Password123")

    document = (
        mock_db.collection.return_value
        .document.return_value
    )

    calls = document.create.call_args_list

    assert len(calls) == 2

    first_profile = calls[0].args[0]
    second_profile = calls[1].args[0]

    assert (
        first_profile["farmer_id"]
        != second_profile["farmer_id"]
    )


@patch("src.firebase_auth.db")
@patch("src.firebase_auth.auth")
def test_registration_rollback(mock_auth, mock_db):

    mock_auth.create_user.return_value = SimpleNamespace(
        uid="FAILED_USER"
    )

    document = (
        mock_db.collection.return_value
        .document.return_value
    )

    document.create.side_effect = RuntimeError(
        "Firestore write failed"
    )

    with pytest.raises(RuntimeError):
        register_user(
            "failed@example.com",
            "Password123"
        )

    mock_auth.delete_user.assert_called_once_with(
        "FAILED_USER"
    )


@patch("src.firebase_auth.db")
@patch("src.firebase_auth.auth")
def test_failed_account_creation(mock_auth, mock_db):

    mock_auth.create_user.side_effect = RuntimeError(
        "Account creation failed"
    )

    with pytest.raises(RuntimeError):
        register_user(
            "failed@example.com",
            "Password123"
        )

    mock_db.collection.assert_not_called()