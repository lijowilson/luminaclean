"""Download and verify all public benchmark inputs in the pinned manifest."""
from concurrent.futures import ThreadPoolExecutor
import hashlib
import json
from pathlib import Path
import sys
import time
from urllib.error import URLError
from urllib.request import Request, urlopen

manifest = Path(__file__).with_name("calibration-public-fixtures.json")
destination = Path(sys.argv[1])
destination.mkdir(parents=True, exist_ok=True)


def fetch(fixture):
    request = Request(
        fixture["url"],
        headers={"User-Agent": "LuminaClean calibration (https://github.com/lijowilson/luminaclean)"},
    )
    for attempt in range(3):
        try:
            with urlopen(request, timeout=30) as response:
                data = response.read(40_000_001)
            break
        except (URLError, TimeoutError):
            if attempt == 2:
                raise
            time.sleep(2 ** attempt)

    if len(data) > 40_000_000 or hashlib.sha256(data).hexdigest() != fixture["sha256"]:
        raise RuntimeError(f"Unexpected content for {fixture['name']}")
    (destination / fixture["name"]).write_bytes(data)


with ThreadPoolExecutor(max_workers=6) as pool:
    list(pool.map(fetch, json.loads(manifest.read_text())))
