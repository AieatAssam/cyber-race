"""Collect unmodified 720p game captures after the two runs described in HANDOFF.md."""
from pathlib import Path
from shutil import copyfile
from struct import unpack

# Frame 295 catches the countdown on the 120 Hz reference display.
# The rest use distance triggers so they survive changes in render speed.
shots = {
    "intercept": 505, "strata-fleet": 2050, "storm": 3970,
    "freight": 6070, "aviary": 7240, "arena": 8860,
    "aurora": 10185, "express": 11230, "fireworks": 12910,
    "rivals": 246, "undercity": 530, "tunnel": 1070, "whale": 1640,
    "atrium": 2220, "kinetic": 2780, "mirror": 3120, "guardian": 3550,
    "weather": 4270, "maglev": 4630, "aeroport": 5040, "amber-tunnel": 5410,
    "rotors": 6150, "farms": 6570, "vertiport": 7300, "wall-entry": 7690,
    "wall": 7910, "skybridge": 8580, "skyline": 8860, "glass": 9180,
    "orbital": 9690, "launch": 9650, "habitat": 10185, "upper-tunnel": 10630,
    "approach": 11070, "jump": 11230, "apex": 11270, "landing": 11310,
    "elevator": 11860, "climbers": 11980, "drones": 12460, "finish": 12890,
}


def collect():
    folder = Path(__file__).resolve().parents[1] / "captures"
    sources = {key: Path(f"/tmp/strata-s{metres}.png") for key, metres in shots.items()}
    sources["grid"] = Path("/tmp/strata295.png")
    sources["cockpit"] = Path("/tmp/strata-cabin.png")
    # Check every source before replacing any of the previous gallery.
    for path in sources.values():
        with path.open("rb") as image:
            signature, width, height = unpack(">8s8xII", image.read(24))
        if signature != b"\x89PNG\r\n\x1a\n" or (width, height) != (1280, 720):
            raise ValueError(f"Expected a 1280 x 720 PNG at {path}")
    for name, source in sources.items():
        copyfile(source, folder / f"{name}.png")
    print(f"Collected {len(sources)} original frames in {folder}")


if __name__ == "__main__":
    collect()
