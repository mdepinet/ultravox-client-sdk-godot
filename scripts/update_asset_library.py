"""Submits an edit to the Ultravox SDK's Godot Asset Library listing for a new release.

Only the version and download commit change; the listing's other details stay as they are. The
edit then waits for the Asset Library's moderators to accept it.

Environment: ASSET_LIBRARY_USERNAME, ASSET_LIBRARY_PASSWORD.
Usage: python3 scripts/update_asset_library.py ASSET_ID VERSION COMMIT
"""

import json
import os
import sys
import urllib.error
import urllib.request

_API_URL = "https://godotengine.org/asset-library/api"


def main() -> None:
    asset_id, version, commit = sys.argv[1:4]
    token = _post("/login", {
        "username": os.environ["ASSET_LIBRARY_USERNAME"],
        "password": os.environ["ASSET_LIBRARY_PASSWORD"],
    })["token"]
    try:
        edit = _post(f"/asset/{asset_id}", {"token": token, "version_string": version, "download_commit": commit})
    finally:
        _post("/logout", {"token": token})
    print(f"Submitted edit {edit['id']}: https://godotengine.org/asset-library/asset/edit/{edit['id']}")


def _post(path: str, body: dict) -> dict:
    request = urllib.request.Request(
        _API_URL + path,
        data=json.dumps(body).encode(),
        method="POST",
        headers={"Content-Type": "application/json", "Accept": "application/json"},
    )
    try:
        with urllib.request.urlopen(request, timeout=30) as response:
            return json.load(response)
    except urllib.error.HTTPError as e:
        sys.exit(f"POST {path} failed ({e.code}): {e.read().decode(errors='replace')}")


if __name__ == "__main__":
    main()
