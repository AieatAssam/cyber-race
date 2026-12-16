"""Cut ElevenLabs stage renders into the four music roles audio.gd expects.

Usage: python3 tools/stage_music.py <stage> <main.mp3> <dawn.mp3> [bars=16] [min_start_s=0]
  preserve: bars 16; moon: bars 8, min_start 12 (the render builds at 12 s)
Needs numpy and ffmpeg. The render is one full mix, so the roles are made by
splitting it with circular FFT filters (the loop stays seamless):
  pad   = mix below 300 Hz (bass and pads, plays before the start)
  pulse = mix minus pad, so pad + pulse is the exact mix while racing
  lead  = mix above 2.5 kHz at half gain, a brightness lift under throttle
  dawn  = the separate calm render, looped
Levels: pad + pulse matches the city pad + pulse loudness; every stem peaks <= -1 dBFS.
"""
import json, re, subprocess, sys, wave
import numpy as np

SR, N, FADE = 32000, 768000, 8000  # 24 s = 16 bars at 160 BPM, 250 ms wrap fade
ASSETS = "tools/audio_assets"


def decode(path):
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", path, "-f", "f32le", "-ac", "2", "-ar", str(SR), "-"],
                         capture_output=True, check=True).stdout
    return np.frombuffer(raw, np.float32).reshape(-1, 2).astype(np.float64)


def read_wav(path):
    with wave.open(path) as w:
        x = np.frombuffer(w.readframes(w.getnframes()), np.int16).astype(np.float64) / 32768
        return x.reshape(-1, w.getnchannels())


def write_wav(path, x):
    with wave.open(path, "wb") as w:
        w.setnchannels(2); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes((np.clip(x, -1, 1) * 32767).astype("<i2").tobytes())


def lufs(x):
    # ffmpeg's EBU R128 meter on the in-memory buffer.
    out = subprocess.run(["ffmpeg", "-nostats", "-f", "f32le", "-ac", "2", "-ar", str(SR), "-i", "-", "-af", "ebur128", "-f", "null", "-"],
                         input=x.astype(np.float32).tobytes(), capture_output=True).stderr.decode()
    return float(re.findall(r"I:\s+(-?[\d.]+) LUFS", out)[-1])


def onset_env(x, hop=320):
    m = x.mean(1)
    frames = m[: len(m) // hop * hop].reshape(-1, hop)
    e = np.sqrt((frames ** 2).mean(1))
    return np.maximum(np.diff(e, prepend=e[0]), 0), SR / hop


def bpm(x):
    o, fps = onset_env(x)
    o = o - o.mean()
    ac = np.correlate(o, o, "full")[len(o) - 1:]
    lags = np.arange(int(fps * 60 / 200), int(fps * 60 / 100))
    return 60 * fps / lags[np.argmax(ac[lags])]


def loop_cut(x, beat_locked, n=N, min_start=0):
    """Pick the start that makes the 24 s wrap least audible, then crossfade the wrap."""
    span = len(x) - n - FADE
    if beat_locked:
        o, fps = onset_env(x)
        beat = 0.375 * fps
        # Phase of the beat grid that collects the most onset energy.
        phase = max(range(int(beat)), key=lambda p: o[np.round(np.arange(p, len(o), beat)).astype(int).clip(0, len(o) - 1)].sum())
        starts = [int(round((phase + k * beat) / fps * SR)) for k in range(64)]
    else:
        starts = list(range(SR // 2, span, SR // 10))
    starts = [s for s in starts if max(SR // 4, min_start) <= s <= span]
    seg = 4096

    def cost(s):  # spectral distance between the loop head and what would follow the tail
        a = np.abs(np.fft.rfft(x[s:s + seg].mean(1))); b = np.abs(np.fft.rfft(x[s + n:s + n + seg].mean(1)))
        return np.sum((a - b) ** 2) / (np.sum(a ** 2) + 1e-9)
    s = min(starts, key=cost)
    y = x[s:s + n].copy()
    r = np.sin(np.linspace(0, np.pi / 2, FADE))[:, None] ** 2
    y[:FADE] = y[:FADE] * r + x[s + n:s + n + FADE] * (1 - r)
    return np.tile(y, (N // n, 1)), s / SR, cost(s)


def band(x, lo, hi):
    f = np.fft.rfftfreq(len(x), 1 / SR)
    X = np.fft.rfft(x, axis=0)
    g = ((f >= lo) & (f < hi)).astype(float)
    return np.fft.irfft(X * g[:, None], n=len(x), axis=0)


def seam(x):
    jump = np.abs(x[0] - x[-1]).max()
    return {"jump_vs_p99": round(float(jump / np.percentile(np.abs(np.diff(x, axis=0)), 99)), 3),
            "rms_ratio": round(float(np.sqrt((x[:SR // 4] ** 2).mean() / ((x[-SR // 4:] ** 2).mean() + 1e-12))), 3)}


def main(stage, main_mp3, dawn_mp3, bars="16", min_start="0"):
    mix_src, dawn_src = decode(main_mp3), decode(dawn_mp3)
    tempo = bpm(mix_src)
    # A render whose arrangement builds mid-way loops only its steady section (8 bars tiled).
    mix, t0, c = loop_cut(mix_src, True, N * int(bars) // 16, int(float(min_start) * SR))
    pad = band(mix, 0, 300)
    stems = {"pad": pad, "pulse": mix - pad, "lead": .5 * band(mix, 2500, SR)}
    dawn, d0, dc = loop_cut(dawn_src, False)
    city = read_wav(f"{ASSETS}/pad.wav") + read_wav(f"{ASSETS}/pulse.wav")
    gain = 10 ** ((lufs(city) - lufs(mix)) / 20)
    peak = max(np.abs(v).max() for v in stems.values()) * gain
    gain *= min(1., 10 ** (-1 / 20) / peak)
    # Finish theme sits at the city dawn level; moon_dawn doubles as the near-silent vacuum layer.
    dgain = 10 ** (((-27.6 if stage == "moon" else lufs(read_wav(f"{ASSETS}/dawn.wav"))) - lufs(dawn)) / 20)
    dgain *= min(1., 10 ** (-1 / 20) / (np.abs(dawn).max() * dgain))
    stems["dawn"] = dawn * dgain / gain
    manifest = json.load(open(f"{ASSETS}/manifest.json"))
    for role, v in stems.items():
        v = v * gain
        write_wav(f"{ASSETS}/{stage}_{role}.wav", v)
        e = manifest.setdefault(f"{stage}_{role}", {})
        e.update({"channels": 2, "kind": "music", "loop": True, "seconds": 24.0, "stage": stage, "source": "elevenlabs",
                  "lufs": round(lufs(v), 1), "true_peak_db": round(float(20 * np.log10(np.abs(v).max())), 1), "seam": seam(v),
                  "model": "eleven_music_v2_5"})
    json.dump(manifest, open(f"{ASSETS}/manifest.json", "w"), indent=1, sort_keys=True)
    print(f"{stage}: detected {tempo:.1f} BPM, loop at {t0:.3f} s (cost {c:.3f}); dawn at {d0:.2f} s (cost {dc:.3f})")
    print(f"  pad+pulse {lufs((stems['pad'] + stems['pulse']) * gain):.1f} LUFS vs city {lufs(city):.1f}")


if __name__ == "__main__":
    main(*sys.argv[1:6])
