"""Summarize the three complete 1080p runs of each locked preset."""
from pathlib import Path
from statistics import mean
import re

previous = float("inf")
passed = True
print("| Preset | Run 1 | Run 2 | Run 3 | Mean FPS | Target |")
print("| --- | ---: | ---: | ---: | ---: | ---: |")
for tier, (name, target) in enumerate(zip(
        ["Low", "Medium", "High / Balanced", "Ultra", "Cinematic"], [110, 90, 70, 40, 20])):
    rates = []
    for run in range(1, 4):
        path = Path(f"/tmp/strata-tier-{tier}-{run}.log")
        log = path.read_text()
        fps = re.findall(r"^WALL FPS ([\d.]+) viewport \(1920, 1080\)", log, re.M)
        if len(fps) != 1 or "FINISH " not in log or re.search("WARNING|ERROR", log):
            raise ValueError(f"Check {path} for an incomplete or failed run")
        rates.append(float(fps[0]))
    average = mean(rates)
    print(f"| {name} | " + " | ".join(f"{r:.2f}" for r in rates) + f" | {average:.2f} | {target} |")
    passed &= average >= target and (tier == 4 or average < previous)
    previous = average
if not passed:
    raise SystemExit("Check preset ordering or performance targets")
