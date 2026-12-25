"""Generate 6 original CC0 chiptune tracks (procedural synth).

Exact BPM known -> no beat detection needed. 80-100s each, OGG output.
"""
import os
import sys

import numpy as np
import soundfile as sf

PROJ = r"C:\Users\chunyin.kung\projects\010-drum"
OUT_DIR = os.path.join(PROJ, "assets", "music")
SR = 44100

# id, bpm, bars, root midi, scale, mood
TRACKS = [
    ("tutorial_breeze", 100, 40, 60, "major", "calm"),
    ("pixel_parade", 120, 44, 62, "major", "bright"),
    ("neon_noodle", 128, 48, 57, "minor", "groove"),
    ("bamboo_bounce", 132, 48, 64, "major", "playful"),
    ("turbo_taco", 150, 52, 59, "minor", "driving"),
    ("encore_fireworks", 160, 56, 67, "major", "hype"),
]

MAJOR = [0, 2, 4, 5, 7, 9, 11]
MINOR = [0, 2, 3, 5, 7, 8, 10]


def midi_to_freq(m: int) -> float:
    return 440.0 * 2.0 ** ((m - 69) / 12.0)


def square(t: np.ndarray, freq: float, duty: float = 0.5) -> np.ndarray:
    ph = (t * freq) % 1.0
    return np.where(ph < duty, 1.0, -1.0)


def triangle(t: np.ndarray, freq: float) -> np.ndarray:
    ph = (t * freq) % 1.0
    return 4.0 * np.abs(ph - 0.5) - 1.0


def saw(t: np.ndarray, freq: float) -> np.ndarray:
    return 2.0 * ((t * freq) % 1.0) - 1.0


def noise(rng: np.random.Generator, n: int) -> np.ndarray:
    return rng.uniform(-1.0, 1.0, n)


def adsr(n: int, sr: int, a: float, d: float, s: float, r: float) -> np.ndarray:
    env = np.zeros(n)
    ai, di, ri = int(a * sr), int(d * sr), int(r * sr)
    si = max(0, n - ai - di - ri)
    pos = 0
    if ai > 0:
        env[pos:pos + ai] = np.linspace(0, 1, ai)
        pos += ai
    if di > 0:
        env[pos:pos + di] = np.linspace(1, s, di)
        pos += di
    env[pos:pos + si] = s
    pos += si
    if ri > 0 and pos < n:
        env[pos:n] = np.linspace(s, 0, n - pos)
    return env


def render_track(tid: str, bpm: int, bars: int, root: int, scale_name: str,
                 mood: str) -> np.ndarray:
    scale = MAJOR if scale_name == "major" else MINOR
    beat = 60.0 / bpm
    total_s = bars * 4 * beat
    n_total = int(total_s * SR)
    out = np.zeros(n_total)
    rng = np.random.default_rng(hash(tid) & 0xFFFF)

    # chord progression: I - V - vi - IV (major) or i - VI - III - VII (minor)
    if scale_name == "major":
        prog = [0, 4, 5, 3]
    else:
        prog = [0, 5, 2, 6]

    def add_note(start_s: float, dur_s: float, freq: float, wave, vol: float,
                 a=0.01, d=0.05, s=0.7, r=0.08):
        i0 = int(start_s * SR)
        n = int(dur_s * SR)
        if i0 >= n_total or n <= 0:
            return
        n = min(n, n_total - i0)
        t = np.arange(n) / SR
        sig = wave(t, freq) * vol
        env = adsr(n, SR, a, d, s, r)
        out[i0:i0 + n] += sig * env

    def add_drum(start_s: float, kind: str):
        i0 = int(start_s * SR)
        if i0 >= n_total:
            return
        if kind == "kick":
            n = int(0.12 * SR)
            n = min(n, n_total - i0)
            t = np.arange(n) / SR
            freq = 150 * np.exp(-t * 30) + 40
            phase = np.cumsum(freq) / SR
            sig = np.sin(2 * np.pi * phase) * np.exp(-t * 25) * 0.9
            out[i0:i0 + n] += sig
        elif kind == "snare":
            n = int(0.1 * SR)
            n = min(n, n_total - i0)
            t = np.arange(n) / SR
            sig = (noise(rng, n) * 0.5 + np.sin(2 * np.pi * 180 * t) * 0.3) \
                * np.exp(-t * 30) * 0.5
            out[i0:i0 + n] += sig
        elif kind == "hat":
            n = int(0.04 * SR)
            n = min(n, n_total - i0)
            t = np.arange(n) / SR
            sig = noise(rng, n) * np.exp(-t * 60) * 0.25
            out[i0:i0 + n] += sig

    # melody: walk the scale, seeded per bar for variety but deterministic
    melody_deg = 0
    for bar in range(bars):
        bar_t = bar * 4 * beat
        chord_deg = prog[bar % 4]
        # bass: root on beats 1 and 3
        for b in (0, 2):
            add_note(bar_t + b * beat, beat * 0.9,
                     midi_to_freq(root + scale[chord_deg % 7] - 12),
                     triangle, 0.30, a=0.005, d=0.02, s=0.8, r=0.05)
        # drums
        add_drum(bar_t, "kick")
        add_drum(bar_t + 2 * beat, "kick")
        add_drum(bar_t + 1 * beat, "snare")
        add_drum(bar_t + 3 * beat, "snare")
        for e in range(8):
            add_drum(bar_t + e * beat / 2, "hat")
        # melody: 8th notes, mostly chord tones + passing tones
        for e in range(8):
            if mood == "calm" and e % 2 == 1:
                continue  # calm: quarter notes only
            if rng.random() < 0.15:
                continue  # rest
            step = int(rng.integers(-2, 3))
            melody_deg = (melody_deg + step) % 7
            octave = 12 if rng.random() < 0.3 else 0
            deg = (chord_deg + melody_deg) % 7
            oct_shift = 12 * (deg // 7)
            freq = midi_to_freq(root + scale[deg] + oct_shift + octave)
            dur = beat / 2 if mood != "calm" else beat
            wave = square if mood in ("bright", "hype", "driving") else saw
            add_note(bar_t + e * beat / 2, dur * 0.85, freq, wave, 0.16,
                     a=0.005, d=0.03, s=0.6, r=0.04)
        # arpeggio pad on chord (soft triangle, whole note)
        for ci, cdeg in enumerate([chord_deg, (chord_deg + 2) % 7, (chord_deg + 4) % 7]):
            add_note(bar_t, beat * 3.8,
                     midi_to_freq(root + scale[cdeg % 7] + 12 * (cdeg // 7)),
                     triangle, 0.07, a=0.05, d=0.1, s=0.5, r=0.2)

    # fade in/out
    fade = int(0.5 * SR)
    out[:fade] *= np.linspace(0, 1, fade)
    out[-fade:] *= np.linspace(1, 0, fade)
    # normalize
    peak = np.max(np.abs(out))
    if peak > 0:
        out = out / peak * 0.85
    return out


def main() -> int:
    os.makedirs(OUT_DIR, exist_ok=True)
    import json
    man_path = os.path.join(PROJ, "tools", "music_manifest.json")
    manifest = {}
    if os.path.exists(man_path):
        with open(man_path) as f:
            for t in json.load(f):
                manifest[t["id"]] = t
    for tid, bpm, bars, root, scale_name, mood in TRACKS:
        dst = os.path.join(OUT_DIR, tid + ".ogg")
        if not os.path.exists(dst):
            data = render_track(tid, bpm, bars, root, scale_name, mood)
            # streaming chunked write (libsndfile 1.2.2 stack-overflow workaround)
            f = sf.SoundFile(dst, "w", samplerate=SR, channels=1,
                             format="OGG", subtype="VORBIS")
            chunk = 5 * SR
            for i in range(0, len(data), chunk):
                f.write(data[i:i + chunk])
            f.close()
            print(f"[gen ] {tid}: {len(data)/SR:.1f}s {os.path.getsize(dst)/1e6:.2f} MB")
        else:
            print(f"[skip] {tid}")
        info = sf.info(dst)
        manifest[tid] = {"id": tid, "url": "", "license": "CC0-1.0",
                         "author": "cykagent (procedural)", "bpm": bpm,
                         "duration_s": info.duration}
    with open(man_path, "w") as f:
        json.dump(list(manifest.values()), f, indent=2)
    print(f"DONE: manifest has {len(manifest)} tracks")
    return 0


if __name__ == "__main__":
    sys.exit(main())