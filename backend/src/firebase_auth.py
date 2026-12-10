from uuid import uuid4
from firebase_admin import auth, firestore
from src.firebase_service import db, get_farmer_soil_readings


def verify_user_token(id_token):
    return auth.verify_id_token(
        id_token,
        check_revoked=True
    )


def register_user(email, password):
    """Create a Firebase account and farmer profile."""

    user = auth.create_user(
        email=email,
        password=password
    )

    farmer_id = f"F_{uuid4().hex}"

    profile = {
        "uid": user.uid,
        "farmer_id": farmer_id,
        "email": email,
        "created_at": firestore.SERVER_TIMESTAMP
    }

    try:
        db.collection("farmers").document(
            user.uid
        ).create(profile)

    except Exception:
        # Roll back account creation if profile creation fails.
        auth.delete_user(user.uid)
        raise

    return user.uid


def get_authenticated_farmer_profile(id_token):
    """Retrieve the authenticated farmer's profile."""

    user = verify_user_token(id_token)

    farmer_doc = (
        db.collection("farmers")
        .document(user["uid"])
        .get()
    )

    if not farmer_doc.exists:
        raise ValueError(
            "No farmer profile found for this user"
        )

    profile = farmer_doc.to_dict() or {}

    farmer_id = profile.get("farmer_id")

    if not farmer_id:
        raise ValueError(
            "Farmer ID is missing from profile"
        )

    return {
        "uid": user["uid"],
        "farmer_id": farmer_id,
        "email": user.get("email"),
    }


def get_authenticated_farmer_readings(id_token):
    """Retrieve readings belonging to the authenticated farmer."""

    profile = get_authenticated_farmer_profile(id_token)

    return get_farmer_soil_readings(
        profile["farmer_id"]
    )
def initialize_farmer_profile(id_token):
    """Create a farmer profile for an authenticated user."""

    user = verify_user_token(id_token)
    uid = user["uid"]

    document = db.collection("farmers").document(uid)

    @firestore.transactional
    def initialize(transaction):
        snapshot = document.get(transaction=transaction)

        if snapshot.exists:
            profile = snapshot.to_dict() or {}

            if not profile.get("farmer_id"):
                raise ValueError("Farmer ID is missing from profile")

            return {
                "uid": uid,
                "farmer_id": profile["farmer_id"],
                "email": user.get("email")
            }

        farmer_id = f"F_{uuid4().hex}"

        transaction.create(document, {
            "uid": uid,
            "farmer_id": farmer_id,
            "email": user.get("email"),
            "created_at": firestore.SERVER_TIMESTAMP
        })

        return {
            "uid": uid,
            "farmer_id": farmer_id,
            "email": user.get("email")
        }

    return initialize(db.transaction())