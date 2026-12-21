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

# THE PRESERVE: --stage=preserve --capture --shots=DIR saves DIR/s<metres>.png.
preserve_shots = {
    "canopy-walk": 500, "old-growth": 1500, "wetlands": 3400, "rewild": 5000,
    "eco-bridge": 7240, "canyon": 7800, "seed-vault": 9550, "headwall": 11150,
    "leap": 11260, "glacier": 12700,
    "launch": 4200, "orbital-ring": 8600, "elevator": 11900,
    "forest-arcology": 800, "spaceport": 3800, "liftoff": 4600,
    "rim-processors": 8400, "weather-mast": 9200, "ground-station": 12850,
    "deer-herd": 4690, "falls-drop": 7690, "headwall-climb": 10440,
}

# MOON: --stage=moon --capture --shots=DIR saves DIR/s<metres>.png.
moon_shots = {
    "colony-gate": 355, "colony": 450, "forcefield": 2005, "mare": 2560, "plunge": 3400,
    "rille-hops": 2210, "crater-climb": 3870,
    "dunes": 5300, "mass-driver": 7100, "crossing": 7400, "farm-gate": 8435, "farm": 8700, "leap": 11500,
}

# OCEAN: --stage=ocean --capture --shots=DIR saves DIR/s<metres>.png.
ocean_shots = {
    "storm-wall": 1500, "curtain-plunge": 3560, "kelp": 5100, "reef": 5600,
    "drowned-city": 7500, "trench": 8800, "ascent-burst": 10500, "floating-city": 11000,
    "surface-from-below": 3690, "caustics-car": 3700, "headlights": 6100,
    "wall-gap": 2040, "corkscrew": 4580, "launch-climb": 9930,
}

# HEKLA: --stage=hekla --capture --shots=DIR saves DIR/s<metres>.png.
hekla_shots = {
    "aurora-tundra": 800, "collider-gate": 1040, "crevasse-drop": 2500, "crevasse": 2750, "glacier-hall": 3480,
    "intake": 4700, "lock": 5100,
    "ice-membrane": 5180, "breakthrough": 5215, "foundry": 7600, "viaduct-hop": 6400, "crucibles": 7100,
    "magma-tube": 8700, "launch-rail": 9950, "vent-climb": 10300, "eruption-leap": 10800, "caldera-rim": 12000,
}

orbit_shots = {
    "launch-site": 300, "docking": 1460, "accelerator": 2220, "release": 3560,
    "clouds": 2700, "horizon": 3930,
    "earthrise": 4300, "relay": 4440, "sputnik": 4950, "booster": 5650,
    "sail": 6880, "night": 10410,
    "hubble": 7370, "station": 8900, "aurora": 11350, "terminal": 12840,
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
               "driving", "garage", "pause", "results", "replay",
               "start-grid", "garage-flight", "touch-race", "flux-lotus", "flux-magma"}
    screens.update("preset-" + key for key in "low medium high ultra cinematic".split())
    screens.update("detail-" + key for key in "beacon drone cars craft furniture people rear ribbons trees wing".split())
    screens.update("preserve-" + key for key in preserve_shots)
    screens.update("moon-" + key for key in moon_shots)
    screens.update("ocean-" + key for key in ocean_shots)
    screens.update("orbit-" + key for key in orbit_shots)
    screens.update("hekla-" + key for key in hekla_shots)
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


def collect_preserve(shots_dir, since=0):
    sources = {f"preserve-{key}": Path(shots_dir) / f"s{metres}.png" for key, metres in preserve_shots.items()}
    for path in sources.values():
        check_png(path, since)
    for name, source in sources.items():
        copyfile(source, folder / f"{name}.png")
    print(f"Collected {len(sources)} preserve frames in {folder}")


def collect_ocean(shots_dir, since=0):
    sources = {f"ocean-{key}": Path(shots_dir) / f"s{metres}.png" for key, metres in ocean_shots.items()}
    for name, source in sources.items():
        check_png(source, since)
        copyfile(source, folder / f"{name}.png")
    print(f"Collected {len(sources)} ocean frames in {folder}")


def collect_hekla(shots_dir, since=0):
    sources = {f"hekla-{key}": Path(shots_dir) / f"s{metres}.png" for key, metres in hekla_shots.items()}
    for name, source in sources.items():
        check_png(source, since)
        copyfile(source, folder / f"{name}.png")
    print(f"Collected {len(sources)} hekla frames in {folder}")


def collect_moon(shots_dir, since=0):
    sources = {f"moon-{key}": Path(shots_dir) / f"s{metres}.png" for key, metres in moon_shots.items()}
    for path in sources.values():
        check_png(path, since)
    for name, source in sources.items():
        copyfile(source, folder / f"{name}.png")
    print(f"Collected {len(sources)} moon frames in {folder}")


if __name__ == "__main__":
    import argparse
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="Audit the finished gallery")
    parser.add_argument("--since", type=int, default=0, help="Reject stale frames before this Unix time")
    parser.add_argument("--preserve", metavar="DIR", help="Collect preserve frames from a --shots directory")
    parser.add_argument("--ocean", metavar="DIR", help="Collect ocean frames from a --shots directory")
    parser.add_argument("--hekla", metavar="DIR", help="Collect hekla frames from a --shots directory")
    parser.add_argument("--moon", metavar="DIR", help="Collect moon frames from a --shots directory")
    parser.add_argument("--orbit", metavar="DIR", help="Collect orbital frames from a --shots directory")
    args = parser.parse_args()
    if args.orbit:
        for name, metres in orbit_shots.items():
            source = Path(args.orbit) / f"s{metres}.png"
            check_png(source, args.since)
            copyfile(source, folder / f"orbit-{name}.png")
    elif args.ocean:
        collect_ocean(args.ocean, args.since)
    elif args.hekla:
        collect_hekla(args.hekla, args.since)
    elif args.moon:
        collect_moon(args.moon, args.since)
    elif args.preserve:
        collect_preserve(args.preserve, args.since)
    elif args.check:
        check_gallery(args.since)
    else:
        collect(args.since)
