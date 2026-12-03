"""Download the pinned public benchmark inputs and verify their checksums."""
import hashlib
import json
from pathlib import Path
import sys
from urllib.request import Request, urlopen

manifest = Path(__file__).with_name("calibration-public-fixtures.json")
destination = Path(sys.argv[1])
destination.mkdir(parents=True, exist_ok=True)

for fixture in json.loads(manifest.read_text()):
    request = Request(
        fixture["url"],
        headers={"User-Agent": "LuminaClean calibration (https://github.com/lijowilson/luminaclean)"},
    )
    with urlopen(request, timeout=30) as response:
        data = response.read(40_000_001)
    if len(data) > 40_000_000 or hashlib.sha256(data).hexdigest() != fixture["sha256"]:
        raise RuntimeError(f"Unexpected content for {fixture['name']}")
    (destination / fixture["name"]).write_bytes(data)
