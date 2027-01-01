# @date 2027-01-01
# @file download_benchmark.py
# @brief Downloads the benchmark videos listed in resources/benchmark/manifest.json.
# @project Ascension
# @author Gianni TUERO <gianni.tuero@epitech.eu>
# @copyright (c) 2027 Ascension
# @status done
"""Fetch the videos of the benchmark (Wikimedia Commons, free licences); the photos are versioned.

Every file is checked against its SHA-1 and files already present are kept.
``routes/<name>.json`` (versioned) get the photo ``photos/<name>.jpg`` copied next to them.
"""

import hashlib
import json
import shutil
import time
import urllib.error
import urllib.request
from pathlib import Path

ROOT = Path(__file__).parents[1] / "resources" / "benchmark"


def fetch(url: str) -> bytes:
    request = urllib.request.Request(url, headers={"User-Agent": "benchmark-dataset-fetch/1.0"})
    for attempt in range(1, 6):
        try:
            with urllib.request.urlopen(request) as response:
                return response.read()
        except urllib.error.HTTPError as error:
            if error.code != 429 or attempt == 5:
                raise
            time.sleep(int(error.headers.get("Retry-After") or 60 * attempt))  # Commons rate limit
    raise AssertionError("unreachable")


def main() -> None:
    for entry in json.loads((ROOT / "manifest.json").read_text()):
        path = ROOT / entry["file"]
        if path.exists():
            continue
        print(f"Downloading {entry['file']}...")
        data = fetch(entry["url"])
        if hashlib.sha1(data).hexdigest() != entry["sha1"]:
            raise SystemExit(f"{entry['file']}: checksum mismatch, the upstream file changed")
        path.parent.mkdir(parents=True, exist_ok=True)
        part = path.with_name("part-" + path.name)
        part.write_bytes(data)
        part.rename(path)
        time.sleep(10)
    for route in (ROOT / "routes").glob("*.json"):
        photo = next((ROOT / "photos").glob(f"{route.stem}.*"))
        shutil.copyfile(photo, route.with_suffix(photo.suffix))


if __name__ == "__main__":
    main()
