"""Device provisioning and ownership for SmartSoil AI."""

import hashlib
import re
import secrets

from firebase_admin import firestore
from src.firebase_service import db


def validate_device_id(device_id):
    """Validate the unique device identifier."""

    if not isinstance(device_id, str):
        raise ValueError("Invalid device ID")

    if not re.fullmatch(
        r"[A-Za-z0-9_-]{3,64}",
        device_id
    ):
        raise ValueError("Invalid device ID")

    return device_id


def hash_pairing_code(pairing_code):
    """Hash a high-entropy device pairing code."""

    return hashlib.sha256(
        pairing_code.encode("utf-8")
    ).hexdigest()


def provision_device(device_id):
    """Create an unclaimed device with a secure pairing code."""

    device_id = validate_device_id(device_id)

    pairing_code = secrets.token_urlsafe(24)

    device = {
        "device_id": device_id,
        "owner_uid": None,
        "farmer_id": None,
        "pairing_code_hash": hash_pairing_code(
            pairing_code
        ),
        "status": "unclaimed",
        "created_at": firestore.SERVER_TIMESTAMP,
        "paired_at": None
    }

    document = (
        db.collection("devices")
        .document(device_id)
    )

    # create() prevents overwriting an existing device.
    document.create(device)

    return {
        "device_id": device_id,
        "pairing_code": pairing_code,
        "status": "unclaimed"
    }

def pair_device(device_id, pairing_code, farmer_profile):
    """Atomically associate a device with a farmer."""

    device_id = validate_device_id(device_id)

    if not isinstance(pairing_code, str):
        raise ValueError("Invalid pairing code")

    if not 1 <= len(pairing_code) <= 128:
        raise ValueError("Invalid pairing code")

    uid = farmer_profile.get("uid")
    farmer_id = farmer_profile.get("farmer_id")

    if not uid or not farmer_id:
        raise ValueError("Invalid farmer profile")

    document = (
        db.collection("devices")
        .document(device_id)
    )

    @firestore.transactional
    def pair(transaction):

        snapshot = document.get(
            transaction=transaction
        )

        if not snapshot.exists:
            raise LookupError("Device not found")

        device = snapshot.to_dict() or {}

        if (
            device.get("status") != "unclaimed"
            or device.get("owner_uid") is not None
            or device.get("farmer_id") is not None
        ):
            raise PermissionError(
                "Device is not available for pairing"
            )

        stored_hash = device.get("pairing_code_hash")

        supplied_hash = hash_pairing_code(
            pairing_code
        )

        if not stored_hash or not secrets.compare_digest(
            stored_hash,
            supplied_hash
        ):
            raise PermissionError(
                "Invalid pairing code"
            )

        transaction.update(document, {
            "owner_uid": uid,
            "farmer_id": farmer_id,
            "status": "paired",
            "paired_at": firestore.SERVER_TIMESTAMP,
            "pairing_code_hash": firestore.DELETE_FIELD
        })

        return {
            "device_id": device_id,
            "owner_uid": uid,
            "farmer_id": farmer_id,
            "status": "paired"
        }

    return pair(db.transaction())


def get_farmer_devices(uid):
    """Retrieve devices owned by a farmer."""

    if not isinstance(uid, str) or not uid:
        raise ValueError("Invalid user UID")

    documents = (
        db.collection("devices")
        .where(
            filter=firestore.FieldFilter(
                "owner_uid", "==", uid
            )
        )
        .stream()
    )

    devices = []

    for document in documents:
        device = document.to_dict() or {}

        devices.append({
            "device_id": document.id,
            "owner_uid": device.get("owner_uid"),
            "farmer_id": device.get("farmer_id"),
            "status": device.get("status"),
            "created_at": device.get("created_at"),
            "paired_at": device.get("paired_at")
        })

    return devices


def verify_device_ownership(device_id, uid):
    """Verify that a paired device belongs to a user."""

    device_id = validate_device_id(device_id)

    if not isinstance(uid, str) or not uid:
        return False

    snapshot = (
        db.collection("devices")
        .document(device_id)
        .get()
    )

    if not snapshot.exists:
        return False

    device = snapshot.to_dict() or {}

    return (
        device.get("owner_uid") == uid
        and device.get("status") == "paired"
    )