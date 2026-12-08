"""Apply small, fail-closed playback customizations to upstream checkouts."""
from pathlib import Path
import sys

root = Path(sys.argv[1])
def replace(path, pairs):
    content = path.read_text()
    for old, new, expected in pairs:
        count = content.count(old)
        if count != expected:
            raise SystemExit(f"{path}: upstream changed; expected {expected} match(es) for {old!r}, got {count}")
        content = content.replace(old, new)
    path.write_text(content)

replace(root / "YouSpeed/Tweak.x", [
    ("#define MAX_SPEED 5.0", "#define MAX_SPEED 4.0", 1),
    ("#define itemCount 16", "#define itemCount 14", 1),
    ("3.0, 3.5, 4.0, 4.5, MAX_SPEED", "3.0, 3.5, MAX_SPEED", 2),
])
replace(root / "VolumeBoostYT/Tweak.x", [
    ("if (multiplier > 20.0f)\n    multiplier = 20.0f;", "if (multiplier > 2.0f)\n    multiplier = 2.0f;", 1),
    ("if (newMultiplier > 20.0f)\n        newMultiplier = 20.0f;", "if (newMultiplier > 2.0f)\n        newMultiplier = 2.0f;", 1),
    ("return powf(200.0f, (m - 1.0f) / 19.0f);", "return fminf(m, 2.0f);", 1),
    ("float deltaMultiplier = -translationY / 30.0f;", "float deltaMultiplier = -translationY / 180.0f;", 1),
])
print("Applied playback caps: 4x speed and 200% linear gain; volume resets to 100% on launch.")
