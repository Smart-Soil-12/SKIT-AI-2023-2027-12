"""Administrator-only device provisioning script."""

import argparse

from google.api_core.exceptions import AlreadyExists
from src.device_service import provision_device


def main():

    parser = argparse.ArgumentParser(
        description="Provision a SmartSoil AI device."
    )

    parser.add_argument(
        "device_id",
        help="Unique device identifier"
    )

    args = parser.parse_args()

    try:
        device = provision_device(args.device_id)

        print("\nDevice provisioned successfully.")
        print("-" * 45)
        print("Device ID:", device["device_id"])
        print("Pairing code:", device["pairing_code"])
        print("Status:", device["status"])
        print("-" * 45)
        print("Store the pairing code securely.")
        print("It cannot be retrieved later.")

    except AlreadyExists:
        print("Error: Device already exists.")
        return 1

    except ValueError as exc:
        print("Error:", exc)
        return 1

    return 0


if __name__ == "__main__":
    raise SystemExit(main())