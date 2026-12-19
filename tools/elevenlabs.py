"""STRATA 2062 audio pipeline: ElevenLabs (TTS, sound effects, music + stem separation) or --local fallbacks.

  python3 tools/elevenlabs.py --plan            # list catalogue + cost estimate, no network
  python3 tools/elevenlabs.py                   # generate missing assets with ElevenLabs
  python3 tools/elevenlabs.py --local           # placeholders: macOS say / NumPy (never overwrites ElevenLabs output)
  python3 tools/elevenlabs.py --only vo_mn_airlock --force

Key: $ELEVENLABS_API_KEY or ~/.config/elevenlabs/api_key (never printed or stored).
Raw responses cached in tools/audio_raw/<sha256>.<ext> (gitignored), so reruns cost nothing.
Results: tools/audio_assets/<id>.wav (32 kHz s16) + manifest.json (source, duration, LUFS, peak, seam).
Catalogue: tools/audio_catalogue.json. Entries with "keep": true are the existing Ava lines; never regenerated.
"""
import argparse, hashlib, io, json, os, re, subprocess, sys, tempfile, uuid, wave, zipfile
import urllib.error, urllib.parse, urllib.request
from pathlib import Path
import numpy as np
from copilot_voice import sci_fi_polish, write_wav as write_mono

R = 32000
TOOLS = Path(__file__).resolve().parent
OUT = TOOLS / "audio_assets"
RAW = TOOLS / "audio_raw"
CAT = TOOLS / "audio_catalogue.json"
MANIFEST = OUT / "manifest.json"
API = "https://api.elevenlabs.io"
usage = {"tts_chars": 0, "sfx_seconds": 0.0, "music_seconds": 0.0, "stem_jobs": 0, "requests": 0, "cache_hits": 0, "headers": []}


# ---------- HTTP ----------
def api_key():
    k = os.environ.get("ELEVENLABS_API_KEY", "").strip()
    f = Path.home() / ".config/elevenlabs/api_key"
    if not k and f.exists():
        k = f.read_text().strip()
    return k or None


def request(method, path, query=None, body=None, files=None, ext="mp3", cache=True):
    """Returns raw bytes. Cached by sha256(method, path, query, body, file hashes)."""
    key_src = json.dumps([method, path, sorted((query or {}).items()), body,
                          {k: hashlib.sha256(v).hexdigest() for k, v in (files or {}).items()}], sort_keys=True)
    h = hashlib.sha256(key_src.encode()).hexdigest()[:24]
    hit = RAW / f"{h}.{ext}"
    if cache and hit.exists():
        usage["cache_hits"] += 1
        return hit.read_bytes()
    key = api_key()
    if not key:
        sys.exit("No ElevenLabs key ($ELEVENLABS_API_KEY or ~/.config/elevenlabs/api_key). Use --local for placeholders.")
    url = API + path + ("?" + urllib.parse.urlencode(query) if query else "")
    headers = {"xi-api-key": key}
    if files is not None:
        b = uuid.uuid4().hex
        parts = []
        for k, v in (body or {}).items():
            parts.append(f'--{b}\r\nContent-Disposition: form-data; name="{k}"\r\n\r\n{v}\r\n'.encode())
        for k, v in files.items():
            parts.append(f'--{b}\r\nContent-Disposition: form-data; name="{k}"; filename="{k}.mp3"\r\nContent-Type: audio/mpeg\r\n\r\n'.encode() + v + b"\r\n")
        data = b"".join(parts) + f"--{b}--\r\n".encode()
        headers["Content-Type"] = f"multipart/form-data; boundary={b}"
    else:
        data = json.dumps(body).encode() if body is not None else None
        if data:
            headers["Content-Type"] = "application/json"
    req = urllib.request.Request(url, data=data, headers=headers, method=method)
    try:
        with urllib.request.urlopen(req, timeout=600) as r:
            out = r.read()
            cost = {k: v for k, v in r.headers.items() if "cost" in k.lower() or "character" in k.lower()}
            if cost:
                usage["headers"].append({path: cost})
    except urllib.error.HTTPError as e:
        sys.exit(f"ElevenLabs {method} {path} -> HTTP {e.code}: {e.read()[:400].decode(errors='replace')}")
    usage["requests"] += 1
    if cache:
        RAW.mkdir(exist_ok=True)
        hit.write_bytes(out)
    return out


def ava_voice_id(cat):
    v = cat["voice"]
    if v.get("voice_id"):
        return v["voice_id"]
    res = json.loads(request("GET", "/v2/voices", {"search": v["name"], "page_size": 100}, cache=False))
    ids = [x["voice_id"] for x in res.get("voices", []) if x.get("name", "").split(" ")[0].lower() == v["name"].lower()]
    if not ids:
        sys.exit(f"Voice {v['name']!r} not found; set voice.voice_id in the catalogue.")
    v["voice_id"] = ids[0]  # pinned: written back to the catalogue
    CAT.write_text(json.dumps(cat, indent=2) + "\n")
    return ids[0]


# ---------- audio utils ----------
def decode(raw: bytes, ch: int) -> np.ndarray:
    p = subprocess.run(["ffmpeg", "-v", "error", "-i", "pipe:0", "-ac", str(ch), "-ar", str(R), "-f", "s16le", "pipe:1"],
                       input=raw, capture_output=True, check=True)
    x = np.frombuffer(p.stdout, "<i2").astype(np.float32) / 32768
    return x.reshape(-1, ch) if ch == 2 else x


def write(name, x):
    x = np.asarray(x, np.float32)
    pcm = np.clip(np.round(x * 32767), -32768, 32767).astype("<i2")
    with wave.open(str(OUT / f"{name}.wav"), "wb") as w:
        w.setnchannels(1 if pcm.ndim == 1 else 2); w.setsampwidth(2); w.setframerate(R); w.writeframes(pcm.tobytes())


def measure(x):
    """(integrated LUFS, true peak dBTP) via ffmpeg ebur128; LUFS None for <0.5 s."""
    with tempfile.NamedTemporaryFile(suffix=".wav") as t:
        pcm = np.clip(np.round(np.asarray(x) * 32767), -32768, 32767).astype("<i2")
        with wave.open(t.name, "wb") as w:
            w.setnchannels(1 if pcm.ndim == 1 else 2); w.setsampwidth(2); w.setframerate(R); w.writeframes(pcm.tobytes())
        e = subprocess.run(["ffmpeg", "-nostats", "-i", t.name, "-af", "ebur128=peak=true", "-f", "null", "-"],
                           capture_output=True, text=True).stderr
    summ = e[e.rfind("Summary:"):]
    i = re.search(r"I:\s+(-?[\d.]+|-inf) LUFS", summ)
    p = re.search(r"Peak:\s+(-?[\d.]+|-inf) dBFS", summ)
    lufs = float(i.group(1)) if i and i.group(1) != "-inf" and len(x) > R // 2 else None
    return lufs, float(p.group(1)) if p and p.group(1) != "-inf" else -120.0


def loudness(x, lufs=None, peak_db=-1.0):
    """Gain to target LUFS (if given), then soft-limit so sample peak <= peak_db."""
    if lufs is not None:
        cur, _ = measure(x)
        if cur is not None:
            x = x * 10 ** ((lufs - cur) / 20)
    lim = 10 ** (peak_db / 20)
    pk = float(np.max(np.abs(x))) or 1
    if lufs is None:
        x = x * (lim / pk)
    elif pk > lim * 0.7:  # soft knee above 70% of the ceiling
        knee = lim * 0.7
        a = np.abs(x)
        over = a > knee
        x = np.where(over, np.sign(x) * (knee + (lim - knee) * np.tanh((a - knee) / (lim - knee))), x)
    return x.astype(np.float32)


def trim(x, thresh=0.004):
    m = np.abs(x).max(axis=1) if x.ndim == 2 else np.abs(x)
    idx = np.flatnonzero(m > thresh)
    if not len(idx):
        return x
    return x[max(0, idx[0] - int(.005 * R)): min(len(x), idx[-1] + int(.05 * R))]


def loop_xfade(x, n_out=None, xf=None):
    """Wrap crossfade: output length n_out (default len-xf); tail beyond n_out fades into the head (equal power)."""
    n_out = n_out or len(x) - (xf or min(int(.12 * R), len(x) // 10))
    xf = min(xf or int(.12 * R), len(x) - n_out)
    out = x[:n_out].copy()
    r = np.linspace(0, 1, xf)
    fi, fo = np.sqrt(r), np.sqrt(1 - r)
    if x.ndim == 2:
        fi, fo = fi[:, None], fo[:, None]
    out[:xf] = x[:xf] * fi + x[n_out:n_out + xf] * fo
    return out


def seam(x):
    """Wrap jump / p99 in-file step (<~2 seamless) and RMS ratio 10 ms either side of the wrap."""
    m = x.mean(axis=1) if x.ndim == 2 else x
    d = np.abs(np.diff(m))
    p99 = float(np.percentile(d, 99)) or 1e-9
    w = int(.01 * R)
    rms = lambda v: float(np.sqrt(np.mean(v ** 2)) + 1e-9)
    return {"jump_vs_p99": round(abs(float(m[0] - m[-1])) / p99, 3), "rms_ratio": round(rms(m[:w]) / rms(m[-w:]), 3)}


def fade_ends(x, a=.004, r=.03):
    n = len(x); e = np.ones(n, np.float32)
    na, nr = min(int(a * R), n // 4), min(int(r * R), n // 4)
    e[:na] = np.linspace(0, 1, na); e[n - nr:] = np.linspace(1, 0, nr)
    return x * (e[:, None] if x.ndim == 2 else e)


# ---------- local procedural fallbacks (circular, so loops are seamless by construction) ----------
rng = np.random.default_rng(2062)
tau = 2 * np.pi


def band(n, lo, hi):
    w = np.fft.rfft(rng.normal(size=n)); f = np.fft.rfftfreq(n, 1 / R)
    v = np.fft.irfft(w / np.sqrt((1 + (lo / (f + .01)) ** 6) * (1 + (f / hi) ** 6)), n=n)
    return v / (v.std() + 1e-9)


def circ_add(buf, i, s):
    buf[(i + np.arange(len(s))) % len(buf)] += s


def synth_layer(L, n, loop):
    t = np.arange(n) / R
    T = n / R
    g = L.get("g", 1.0)
    if "n" in L:
        v = band(n, *L["n"])
    elif "t" in L:
        f0 = L["t"]; f1 = L.get("sw", f0)
        if loop:  # integral cycles keep the loop seamless
            f0 = f1 = round(f0 * T) / T
        ph = f0 * t + (f1 - f0) * t * t / (2 * T)
        v = sum(np.sin(tau * k * ph) / k for k in range(1, L.get("h", 1) + 1))
    elif "birds" in L:
        v = np.zeros(n)
        for _ in range(L["birds"]):
            d = rng.uniform(.06, .25); tt = np.arange(int(d * R)) / R
            f = rng.uniform(2200, 5200); sw = rng.uniform(-1, 1) * 1800
            c = np.sin(tau * (f * tt + sw * tt * tt / (2 * d) + 40 * np.sin(tau * rng.uniform(15, 40) * tt)))
            c *= np.sin(np.pi * tt / d) ** 2
            reps = rng.integers(1, 4)
            start = rng.integers(n)
            for k in range(reps):
                circ_add(v, start + int(k * (d + .05) * R), c * rng.uniform(.4, 1))
    elif "pat" in L:
        rate, lo, hi = L["pat"]
        v = np.zeros(n); click = band(int(.012 * R), lo, hi) * np.exp(-np.arange(int(.012 * R)) / (.002 * R))
        for i in rng.integers(0, n, int(rate * T)):
            circ_add(v, i, click * rng.uniform(.2, 1))
    elif "thud" in L:
        v = np.zeros(n); s = int(L["thud"] * R); tt = t[: n - s]
        v[s:] = np.sin(tau * (48 * tt - 4 * np.exp(-tt * 30))) * np.exp(-tt * 5) + .4 * band(len(tt), 60, 900) * np.exp(-tt * 14)
    elif "klax" in L:
        a, b, period = L["klax"]
        f = np.where((t % period) < period / 2, a, b)
        v = np.sign(np.sin(tau * np.cumsum(f) / R)) * .5 + np.sin(tau * np.cumsum(f) / R) * .5
        v *= np.minimum(1, (t % (period / 2)) / .01)
    if "am" in L:
        rate, depth = L["am"]; rate = max(1, round(rate * T)) / T
        v = v * (1 - depth / 2 + depth / 2 * np.sin(tau * rate * t + rng.uniform(0, tau)))
    if "fade" in L:
        a, b = L["fade"]; v = v * np.clip((b * R - np.arange(n)) / ((b - a) * R), 0, 1)
    if "rise" in L:
        a, b = L["rise"]; v = v * np.clip((np.arange(n) - a * R) / ((b - a) * R), 0, 1) * (t < b + .1)
    return g * v


def local_sfx(a):
    n = int(a["duration"] * R); loop = a.get("loop", False); rec = a["local"]
    chans = []
    for _ in range(2 if a.get("stereo") else 1):
        v = sum(synth_layer(L, n, loop) for L in rec["layers"])
        if "env" in rec:  # attack time, decay seconds (one-shots)
            at, dec = rec["env"]; t = np.arange(n) / R
            v = v * np.minimum(1, t / max(at, 1e-3)) * np.exp(-np.maximum(0, t - at) * 3 / dec)
        chans.append(v)
    x = np.stack(chans, 1) if len(chans) == 2 else chans[0]
    if rec.get("pan") and x.ndim == 2:
        p = np.linspace(-1, 1, n)
        x = np.stack([x[:, 0] * np.sqrt((1 - p) / 2), x[:, 1] * np.sqrt((1 + p) / 2)], 1)
    return x if loop else fade_ends(x)


def hz(m): return 440 * 2 ** ((m - 69) / 12)


def local_music(a, cat):
    """Four 24 s stems on the city grid (160 BPM, 16 bars). Same structure as tools/audio.py, new voicings."""
    rec = a["local"]; beat = 60 / cat["music"]["bpm"]; step = beat / 4; size = int(round(cat["music"]["seconds"] * R))
    T = lambda d: np.arange(int(round(d * R))) / R
    def put(tr, i, s, pan=0.):
        circ_add(tr[:, 0], int(round(step * i * R)), s * np.sqrt(1 - pan)); circ_add(tr[:, 1], int(round(step * i * R)), s * np.sqrt(1 + pan))
    def voice(m, d, att, dec, brite):
        t = T(d); f = hz(m)
        y = sum(np.sin(tau * f * t * j) * brite ** (j - 1) / j for j in range(1, 7))
        return y * np.exp(-dec * t) * np.minimum(1, t / att) * np.minimum(1, (d - t) / .05)
    def pluck(m, d):  # Karplus-Strong: acoustic guitar/marimba-ish
        p = max(2, int(R / hz(m))); n = int(d * R); buf = rng.uniform(-1, 1, p); out = np.empty(n)
        for i in range(0, n, p):
            k = min(p, n - i); out[i:i + k] = buf[:k]; buf = .497 * (buf + np.roll(buf, -1))
        return out * np.minimum(1, (d - T(d)) / .05)
    def delay(tr):
        for d, g in [(3, .3), (6, .15)]:
            tr += g * np.roll(tr[:, ::-1], int(round(step * d * R)), axis=0)
    pad, pulse, lead, dawn = [np.zeros((size, 2)) for _ in range(4)]
    for bar in range(cat["music"]["bars"]):
        root, *ch = rec["chords"][(bar // 2) % 4]; s0 = bar * 16
        if bar % 2 == 0:
            for j, m in enumerate(ch):
                put(pad, s0, voice(m, 3.6, .6, .12, .5 if rec["pluck"] else .3), j * .4 - .6)
        put(pad, s0, voice(root, 1.4, .02, .8, .7) * .8)
        for j in range(8):
            m = ch[[0, 2, 1, 3, 2, 1, 3, 0][j]] + 12
            put(lead, s0 + 2 * j, (pluck(m, .5) if rec["pluck"] else voice(m, .25, .004, 14, .9)) * .7, .5 * np.sin(j))
        for j in ([0, 6, 10] if rec["pluck"] else [0]):
            put(dawn, s0 + j, (pluck(ch[j % 4] + 12, 1.2) if rec["pluck"] else voice(ch[0], 3.5, 1.2, .2, .2)), .3 * np.sin(j))
        for j in range(16):
            i = s0 + j
            if j % 4 == 0 and (bar % 8 != 7 or j < 12):
                t = T(.33); put(pulse, i, 1.5 * np.sin(tau * (51 * t - 5 * np.exp(-36 * t))) * np.exp(-8 * t))
            if rec["snare"] and j in (4, 12):
                t = T(.2); put(pulse, i, .5 * band(len(t), 600, 6000) * np.exp(-18 * t))
            if j % 2 == 0:  # bass/sequence pulse
                t = T(.17); put(pulse, i, voice(root + (12 if j % 8 == 6 else 0), .17, .004, 6, .8) * .6)
            t = T(.08); put(pulse, i, band(len(t), 7000, 12000) * np.exp(-t * (40 if j % 4 == 2 else 90)) * (.12 if j % 4 == 2 else .05), .3 * (-1) ** j)
    delay(lead); delay(dawn)
    if not rec["pluck"]:  # moon: huge space, quieter dawn = vacuum drone
        for d, g in [(16, .4), (32, .25), (48, .15)]:
            lead += g * np.roll(lead, int(round(step * d * R)), axis=0)
    pk = lambda v, p: v * (p / (np.max(np.abs(v)) + 1e-9))  # city stem peaks from tools/audio.py
    return {"pad": pk(pad, .32), "pulse": pk(np.tanh(.8 * pulse), .53), "lead": pk(lead, .32), "dawn": pk(dawn, .34 if rec["pluck"] else .2)}


# ---------- ElevenLabs generation ----------
def el_voice(a, cat):
    v = cat[a.get("speaker", "voice")]; body = {"text": a["text"], "model_id": v["model_id"], "voice_settings": v["settings"]}
    if "seed" in a: body["seed"] = a["seed"]
    usage["tts_chars"] += len(a["text"])
    voice_id = v.get("voice_id") or ava_voice_id(cat)
    raw = request("POST", f"/v1/text-to-speech/{voice_id}", {"output_format": "mp3_44100_128"}, body)
    return decode(raw, 1)


def el_sfx(a):
    body = {"text": a["prompt"], "duration_seconds": a["duration"], "prompt_influence": a.get("influence", .3),
            "loop": bool(a.get("loop")), "model_id": "eleven_text_to_sound_v2"}
    usage["sfx_seconds"] += a["duration"]
    return decode(request("POST", "/v1/sound-generation", {"output_format": "mp3_44100_128"}, body), 2 if a.get("stereo") else 1)


def el_compose(prompt, ms, mc):
    usage["music_seconds"] += ms / 1000
    body = {"prompt": prompt, "music_length_ms": ms, "model_id": mc["model_id"], "force_instrumental": True}
    return request("POST", "/v1/music", {"output_format": "mp3_44100_128"}, body)


def beat_offset(x, beat):
    """Start offset (s) in [0.5, 0.5+beat) whose beat grid best matches onsets: cut loops on a downbeat."""
    m = x.mean(axis=1) if x.ndim == 2 else x
    hop = 160; e = np.sqrt(np.add.reduceat(m ** 2, np.arange(0, len(m), hop)))
    on = np.maximum(0, np.diff(e)); fr = R / hop
    nb = int((len(m) / R - 1.5 - beat) / beat)
    score = lambda o: on[((o + beat * np.arange(nb)) * fr).astype(int)].sum()
    return float(max(np.arange(.5, .5 + beat, 1 / fr), key=score))


def el_music(a, cat):
    mc = cat["music"]; beat = 60 / mc["bpm"]; n = int(round(mc["seconds"] * R)); xf = int(.25 * R)
    raw = el_compose(a["prompt"], mc["request_seconds"] * 1000, mc)
    mix = decode(raw, 2)
    off = int(beat_offset(mix, beat) * R)
    cut = lambda v: loop_xfade(v[off:off + n + xf], n, xf)
    stems = {}
    try:
        usage["stem_jobs"] += 1
        z = zipfile.ZipFile(io.BytesIO(request("POST", "/v1/music/stem-separation", {"output_format": "mp3_44100_128"}, {}, {"file": raw}, ext="zip")))
        for nm in z.namelist():
            if nm.endswith("/"): continue
            stems[Path(nm).stem.lower()] = decode(z.read(nm), 2)
    except SystemExit as e:
        print(f"  stem separation failed ({e}); using full mix in pad", file=sys.stderr)
    out = {}
    for role, keys in mc["stem_map"].items():
        parts = [v for k, v in stems.items() if any(w in k for w in keys)]
        out[role] = sum(cut(p[:len(mix)]) for p in parts) if parts else None
    if out.get("pad") is None:
        out = {"pad": cut(mix), "pulse": np.zeros((n, 2)), "lead": np.zeros((n, 2))}
    if out.get("pulse") is None: out["pulse"] = np.zeros((n, 2))
    if out.get("lead") is None:  # high-passed copy of the bed
        f = np.fft.rfftfreq(n, 1 / R)[:, None]
        out["lead"] = np.fft.irfft(np.fft.rfft(out["pad"], axis=0) * (f > 900), n=n, axis=0) * .7
    d = decode(el_compose(a["dawn_prompt"], mc["request_seconds"] * 1000, mc), 2)
    o2 = int(beat_offset(d, beat) * R)
    out["dawn"] = loop_xfade(d[o2:o2 + n + xf], n, xf)
    return out


# ---------- main ----------
def stage_music(a, cat, local):
    stems = local_music(a, cat) if local else el_music(a, cat)
    mix = sum(stems.values())
    cur, _ = measure(mix)
    gain = 10 ** ((cat["music"]["lufs"] - cur) / 20) if cur is not None else 1
    pk = max(float(np.max(np.abs(v * gain))) for v in stems.values())
    gain *= min(1, 10 ** (-1 / 20) / pk)  # every stem <= -1 dBFS sample peak; mix sits at the LUFS target or below
    res = {}
    for role, v in stems.items():
        name = f"{a['stage']}_{role}"
        v = (v * gain).astype(np.float32); write(name, v)
        res[name] = v
    return res


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--local", action="store_true"); ap.add_argument("--plan", action="store_true")
    ap.add_argument("--force", action="store_true"); ap.add_argument("--only", nargs="*")
    args = ap.parse_args()
    cat = json.loads(CAT.read_text())
    man = json.loads(MANIFEST.read_text()) if MANIFEST.exists() else {}
    todo = [a for a in cat["assets"] if not a.get("keep") and (not args.only or a["id"] in args.only)]
    if args.plan:
        for a in cat["assets"]:
            print(f"{a['stage']:9} {a['kind']:6} {a['id']:22} {'KEEP ' if a.get('keep') else ''}{a.get('text') or a.get('prompt')[:70]}")
        ch = sum(len(a["text"]) for a in todo if a["kind"] == "voice")
        sx = sum(a["duration"] for a in todo if a["kind"] == "sfx")
        mu = sum(1 + bool(a.get("dawn_prompt")) for a in todo if a["kind"] == "music") * cat["music"]["request_seconds"]
        print(f"\n{len(todo)} to generate: TTS {ch} chars, SFX {sx:.1f} s, music {mu} s + {sum(a['kind'] == 'music' for a in todo)} stem jobs")
        return
    if not args.local and not api_key():
        sys.exit("No ElevenLabs key found. Run with --local for placeholders.")
    OUT.mkdir(exist_ok=True)
    src = "local" if args.local else "elevenlabs"
    for a in todo:
        names = [f"{a['stage']}_{r}" for r in cat["music"]["roles"]] if a["kind"] == "music" else [a["id"]]
        if args.local and any(man.get(n, {}).get("source") == "elevenlabs" for n in names):
            continue  # never replace real generations with placeholders
        if not args.force and all((OUT / f"{n}.wav").exists() and man.get(n, {}).get("source") == src and man[n].get("hash") == hashlib.sha256(json.dumps(a, sort_keys=True).encode()).hexdigest()[:12] for n in names):
            continue
        print("->", a["id"], flush=True)
        if a["kind"] == "voice":
            if args.local:
                print("   skipped: no placeholder voices; generate in the copilot voice via the ElevenLabs MCP")
                continue
            raw = el_voice(a, cat)
            # The commentator uses a clean broadcast mix, without radio effects.
            if a.get("speaker") == "announcer":
                x = loudness(fade_ends(trim(raw)), -16., peak_db=-2.)
            else:
                x = sci_fi_polish(raw)
            write_mono(OUT / f"{a['id']}.wav", x)
            outs = {a["id"]: x}
        elif a["kind"] == "sfx":
            x = local_sfx(a) if args.local else el_sfx(a)
            if a.get("loop"):
                x = loop_xfade(x)
                x = loudness(x, -20.0)  # beds: -20 LUFS, the bus/gain sets the final level
            else:
                x = loudness(fade_ends(trim(x)), peak_db=-1.5)  # one-shots: sample peak -1.5 dBFS keeps true peak under -1 dBTP
            write(a["id"], x); outs = {a["id"]: x}
        else:
            outs = stage_music(a, cat, args.local)
        h = hashlib.sha256(json.dumps(a, sort_keys=True).encode()).hexdigest()[:12]
        for n, x in outs.items():
            lufs, tp = measure(x)
            man[n] = {"source": src, "stage": a["stage"], "kind": a["kind"], "hash": h, "seconds": round(len(x) / R, 3),
                      "channels": 1 if np.ndim(x) == 1 else 2, "lufs": lufs, "true_peak_db": tp,
                      "loop": bool(a.get("loop") or a["kind"] == "music")}
            if man[n]["loop"]: man[n]["seam"] = seam(np.asarray(x))
            print(f"   {n}: {man[n]}")
        MANIFEST.write_text(json.dumps(man, indent=1, sort_keys=True) + "\n")
    print("usage:", json.dumps(usage))


if __name__ == "__main__":
    main()
