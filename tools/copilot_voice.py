"""Convert ElevenLabs (or --local fallback) copilot lines into 32 kHz WAVs in tools/audio_assets/."""
import argparse
from pathlib import Path
import subprocess
import tempfile
import wave
import numpy as np

RATE = 32000
OUT_DIR = Path(__file__).resolve().parent / "audio_assets"
PHRASES = {
    "vo_online": "Systems online. Copilot active.",
    "vo_turn_left": "Sharp left ahead.",
    "vo_turn_right": "Sharp right ahead.",
    "vo_boost_pad": "Boost pad ahead.",
    "vo_boost_ready": "Turbo recharged.",
    "vo_wall_engage": "Electroadhesion engaged. Vertical wall active.",
    "vo_wall_release": "Electroadhesion disengaged. Returning to level track.",
    "vo_jump": "Tower gap ahead. Magnetic launch armed.",
    "vo_hull_warn": "Warning. Hull integrity critical.",
    "vo_final_km": "Final kilometre.",
}


def decode_to_mono32k(src: Path) -> np.ndarray:
    with tempfile.NamedTemporaryFile(suffix=".wav") as tmp:
        subprocess.run(
            ["afconvert", "-f", "WAVE", "-d", f"LEI16@{RATE}", "-c", "1", str(src), tmp.name],
            check=True,
        )
        with wave.open(tmp.name, "rb") as w:
            pcm = np.frombuffer(w.readframes(w.getnframes()), dtype="<i2").astype(np.float32) / 32768.0
    return pcm


def trim_silence(x: np.ndarray, thresh: float = 0.008) -> np.ndarray:
    idx = np.flatnonzero(np.abs(x) > thresh)
    if len(idx) == 0:
        return x
    lo = max(0, int(idx[0]) - int(0.015 * RATE))
    hi = min(len(x), int(idx[-1]) + int(0.045 * RATE))
    return x[lo:hi]


def sci_fi_polish(speech: np.ndarray) -> np.ndarray:
    speech = trim_silence(speech)
    # Subtle cockpit AI shimmer (preserves full intelligibility of ElevenLabs Ava voice)
    d1 = round(0.0052 * RATE)
    d2 = round(0.0150 * RATE)
    out = np.zeros(len(speech) + d2 + round(0.04 * RATE), dtype=np.float32)
    out[:len(speech)] += speech
    out[d1:d1 + len(speech)] += 0.11 * speech
    out[d2:d2 + len(speech)] += 0.06 * speech

    # 40 ms translucent sci-fi intercom dual-tone chime prefix
    chime_n = round(0.044 * RATE)
    tc = np.arange(chime_n, dtype=np.float32) / RATE
    half = chime_n // 2
    freq = np.where(np.arange(chime_n) < half, 1220.0, 1820.0)
    phase = np.cumsum(2.0 * np.pi * freq / RATE)
    env = np.minimum(1.0, tc / 0.004) * np.exp(-tc * 45.0)
    chime = (0.09 * np.sin(phase) * env).astype(np.float32)

    gap = round(0.012 * RATE)
    combined = np.concatenate([chime, np.zeros(gap, dtype=np.float32), out])
    peak = float(np.max(np.abs(combined)))
    if peak > 1e-5:
        target = 10.0 ** (-1.5 / 20.0)
        combined = np.tanh(combined * (target / peak) * 1.05) * (target / np.tanh(1.05))
    return combined


def write_wav(dst: Path, samples: np.ndarray) -> None:
    pcm = np.clip(np.round(samples * 32767.0), -32768, 32767).astype("<i2")
    with wave.open(str(dst), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(pcm.tobytes())


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--from-dir", type=Path, default=Path("/tmp/vo_raw"))
    parser.add_argument("--local", action="store_true", help="Fallback to macOS say if offline")
    args = parser.parse_args()
    OUT_DIR.mkdir(parents=True, exist_ok=True)

    for key, text in PHRASES.items():
        if args.local:
            with tempfile.NamedTemporaryFile(suffix=".aiff") as aiff:
                subprocess.run(["say", "-v", "Samantha", "-r", "198", "-o", aiff.name, text], check=True)
                raw = decode_to_mono32k(Path(aiff.name))
        else:
            candidates = sorted(args.from_dir.glob(f"{key}.*"))
            if not candidates:
                raise FileNotFoundError(f"Missing downloaded ElevenLabs clip for {key} in {args.from_dir}")
            raw = decode_to_mono32k(candidates[0])
        polished = sci_fi_polish(raw)
        dst = OUT_DIR / f"{key}.wav"
        write_wav(dst, polished)
        print(f"Wrote {dst.name} ({len(polished) / RATE:.2f}s)")


if __name__ == "__main__":
    main()
