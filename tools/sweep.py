"""Inspect the High race sweep with local FFmpeg and NumPy.

Audit the entire frame, including the HUD, for brightness. Rank scene tiles
by fine contrast, then show the strongest tile in each frame at 300%.
The ranking selects areas to inspect. It cannot certify absence of aliasing.
"""
import argparse
from pathlib import Path
import subprocess

import numpy as np

if __package__:
    from .captures import check_png
else:
    from captures import check_png

ROOT = Path("/tmp")
WIDTH, HEIGHT = 120, 72


def inspect_frame(rgb, name):
    luminance = rgb.astype(np.float32) @ np.array([.22, .71, .07], np.float32)
    difference = sum(abs(2 * luminance - np.roll(luminance, 1, axis)
                         - np.roll(luminance, -1, axis)) for axis in (0, 1))
    difference[[0, -1], :] = difference[:, [0, -1]] = 0
    score = difference.reshape(15, HEIGHT, 16, WIDTH).mean((1, 3))
    # Exclude fixed HUD regions from the ranking.
    score[:2, :] = 0
    score[:5, [0, 1, 2, 13, 14, 15]] = 0
    score[11:, [0, 1, 2, 11, 12, 13, 14, 15]] = 0
    score[12:, :] = 0
    if name == "b7-00000":
        score[:7, 5:11] = 0
    row, column = np.unravel_index(score.argmax(), score.shape)
    left, top = column * WIDTH, row * HEIGHT
    # A few near-white text pixels are normal. Check for broad clipping and
    # empty views independently, using the brightest and darkest whole tiles.
    tiles = luminance.reshape(15, HEIGHT, 16, WIDTH)
    white = (tiles >= 250).mean((1, 3)).max()
    black = (tiles < 10).mean()
    print(name, "mean", round(float(luminance.mean()), 1),
          "white pixels", int((luminance >= 250).sum()),
          "peak detail", round(float(score.max()), 1), left, top,
          "max white tile %", round(float(white * 100), 2),
          "black %", round(float(black * 100), 2))
    patch = rgb[top:top + HEIGHT, left:left + WIDTH]
    return patch.repeat(3, 0).repeat(3, 1)


def review(zoom_dir=None, courier_log=None):
    positions = {}
    couriers = []
    if courier_log:
        for line in courier_log.read_text().splitlines():
            if line.startswith("Courier "):
                metre, x, y = map(int, line.split()[1:])
                positions[metre] = x, y
    if zoom_dir:
        zoom_dir.mkdir(parents=True, exist_ok=True)
    frames = [ROOT / f"b7-{metre:05}.png" for metre in range(0, 13001, 250)]
    for path in frames:
        check_png(path)
    patches = []
    command = ["ffmpeg", "-loglevel", "error",
               "-f", "image2pipe", "-c:v", "png", "-i", "pipe:0",
               "-pix_fmt", "rgb24", "-f", "rawvideo", "pipe:1"]
    # Decode only the requested paths, in route order. Avoid globbing old runs.
    for idx, path in enumerate(frames):
        data = subprocess.run(command, input=path.read_bytes(), stdout=subprocess.PIPE,
                              check=True).stdout
        rgb = np.frombuffer(data, np.uint8).reshape(1080, 1920, 3)
        patches.append(inspect_frame(rgb, path.stem))
        if courier_log:
            x, y = positions[idx * 250]
            if not (80 <= x <= 1840 and 44 <= y <= 1036):
                raise ValueError(f"Check courier projection at {idx * 250} m")
            couriers.append(rgb[y-44:y+44, x-80:x+80].copy())
        if zoom_dir:
            subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-i", str(path),
                            "-vf", "scale=iw*3:ih*3:flags=neighbor", "-frames:v", "1",
                            "-compression_level", "2", str(zoom_dir / path.name)], check=True)
        if len(patches) == 16 or idx == len(frames) - 1:
            while len(patches) % 4:
                patches.append(np.zeros_like(patches[0]))
            out = np.vstack([np.hstack(patches[i:i + 4]) for i in range(0, len(patches), 4)])
            size = f"{out.shape[1]}x{out.shape[0]}"
            subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-f", "rawvideo",
                            "-pix_fmt", "rgb24", "-s", size, "-i", "-",
                            str(ROOT / f"review7-{idx // 16}.png")],
                           input=out.tobytes(), check=True)
            patches.clear()
    if couriers:
        # Inspect actual visibility against signs, windows and the HUD.
        while len(couriers) % 6:
            couriers.append(np.zeros_like(couriers[0]))
        out = np.vstack([np.hstack(couriers[i:i+6]) for i in range(0, len(couriers), 6)])
        subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-f", "rawvideo",
                        "-pix_fmt", "rgb24", "-s", f"{out.shape[1]}x{out.shape[0]}", "-i", "-",
                        str(ROOT / "couriers9.png")], input=out.tobytes(), check=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--zoom-dir", type=Path, help="Also write full 5760×3240 review copies")
    parser.add_argument("--courier-log", type=Path, help="Sweep log for the parcel drone contact sheet")
    args = parser.parse_args()
    review(args.zoom_dir, args.courier_log)
