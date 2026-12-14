"""Collect unmodified 1080p game captures after the two runs described in HANDOFF.md."""
from hashlib import sha256
from pathlib import Path
import re
from shutil import copyfile
from struct import unpack

# Frame 78 catches the countdown at --fixed-fps 30.
# The rest use distance triggers so they survive changes in render speed.
shots = {
    "medusae": 1390, "echo": 3240, "freight-tubes": 4840,
    "carrier": 6380, "folding-bridge": 9950, "fountains": 11625,
    "lanterns": 330, "tram-hall": 2555, "evaporators": 5765,
    "aqueduct": 6910, "solar": 8610, "harbour": 10960,
    "intercept": 505, "strata-fleet": 2050, "storm": 3970,
    "freight": 6070, "aviary": 7240, "arena": 8860,
    "aurora": 10185, "express": 11230, "fireworks": 12910,
    "rivals": 246, "undercity": 530, "tunnel": 1070, "whale": 1640,
    "atrium": 2220, "kinetic": 2780, "mirror": 3120, "guardian": 3550,
    "weather": 4270, "maglev": 4630, "aeroport": 5040, "amber-tunnel": 5410,
    "rotors": 6150, "farms": 6570, "vertiport": 7300, "wall-entry": 7690,
    "wall": 7910, "skybridge": 8580, "skyline": 8960, "glass": 9180,
    "orbital": 9690, "launch": 9650, "habitat": 10240, "upper-tunnel": 10630,
    "approach": 11070, "jump": 11205, "apex": 11270, "landing": 11310,
    "elevator": 11860, "climbers": 11980, "drones": 12460, "finish": 12890,
}


root = Path(__file__).resolve().parents[1]
folder = root / "captures"


def check_png(path, since=0):
    if path.stat().st_mtime < since:
        raise ValueError(f"Frame predates this capture run: {path}")
    with path.open("rb") as image:
        signature, width, height = unpack(">8s8xII", image.read(24))
    if signature != b"\x89PNG\r\n\x1a\n" or (width, height) != (1920, 1080):
        raise ValueError(f"Expected a 1920 x 1080 PNG at {path}")


def check_gallery(since=0):
    screens = {"aa-before", "aa-after", "aa-settings", "grid", "cockpit", "title",
               "settings", "mobile", "touch", "paddles", "tilt", "layout", "photo",
               "driving", "garage", "pause", "results", "replay"}
    screens.update("preset-" + key for key in "low medium high ultra cinematic".split())
    screens.update("detail-" + key for key in "beacon drone cars craft furniture people rear ribbons trees wing".split())
    files = set(folder.glob("*.png")) | {folder / f"{name}.png" for name in screens.union(shots)}
    seen = {}
    for path in sorted(files):
        check_png(path, 0 if path.stem in {"aa-before", "facade-before", "sky-before"} else since)
        digest = sha256(path.read_bytes()).digest()
        if digest in seen:
            raise ValueError(f"Duplicate frame: {path} and {seen[digest]}")
        seen[digest] = path
    for doc in ("HANDOFF.md", "README.md"):
        for ref in re.findall(r"\]\(([^)]+\.png)\)", (root / doc).read_text()):
            if not (root / ref).is_file():
                raise ValueError(f"Missing {doc} image: {ref}")
    print(f"Verified {len(files)} unique 1080p frames and documentation links")


def collect(since=0):
    sources = {key: Path(f"/tmp/strata-s{metres}.png") for key, metres in shots.items()}
    sources["aa-after"] = Path("/tmp/strata182.png")
    sources["grid"] = Path("/tmp/strata78.png")
    sources["cockpit"] = Path("/tmp/strata-cabin.png")
    # Check every source before replacing any of the previous gallery.
    for path in sources.values():
        check_png(path, since)
    for name, source in sources.items():
        copyfile(source, folder / f"{name}.png")
    print(f"Collected {len(sources)} original frames in {folder}")


if __name__ == "__main__":
    import argparse
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="Audit the finished gallery")
    parser.add_argument("--since", type=int, default=0, help="Reject stale frames before this Unix time")
    args = parser.parse_args()
    if args.check:
        check_gallery(args.since)
    else:
        collect(args.since)
