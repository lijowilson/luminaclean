# Match calibration fixtures

Eight synthetic images from the LuminaClean face and desk test packs, resized
to 512 pixels on the longest side and encoded as JPEG. The filename prefix
before `__` labels the expected group. The mug exact copy is byte identical to
the encoded base image. All fixtures are considered within the same time window.

Run on macOS from a writable directory:

```sh
xcrun swift /path/to/scripts/calibrate-matching.swift /path/to/scripts/calibration-fixtures > cutoff-results.csv
```

The script also writes `vision-distances.csv`. The benchmark uses macOS Vision
and approximates the app's PhotoKit input. It measures candidate grouping and
does not exercise Apple Intelligence or iPhone PhotoKit. This small fixture set
provides a baseline and is insufficient to justify production cutoff changes.
