"""Beat detection: estimate BPM + phase from an OGG via spectral flux.

Outputs tools/beats.json: {song_id: {"bpm": float, "phase_s": float}}
phase_s = time of the first downbeat (beat 0).
"""
import json
import os
import sys

import numpy as np
import soundfile as sf

PROJ = r"C:\Users\chunyin.kung\projects\010-drum"
MUSIC = os.path.join(PROJ, "assets", "music")
OUT = os.path.join(PROJ, "tools", "beats.json")


def onset_envelope(data: np.ndarray, sr: int, hop: int = 512, win: int = 2048):
    if data.ndim > 1:
        data = data.mean(axis=1)
    n = len(data)
    if n < win + hop:
        return None, hop / sr
    frames = (n - win) // hop
    idx = np.arange(win)[None, :] + hop * np.arange(frames)[:, None]
    frames_arr = data[idx]
    spec = np.abs(np.fft.rfft(frames_arr, axis=-1))
    # spectral flux (half-wave rectified difference)
    flux = np.sum(np.maximum(spec[1:] - spec[:-1], 0), axis=1)
    flux = flux - flux.mean()
    return flux, hop / sr


def estimate_bpm(flux: np.ndarray, frame_dt: float):
    """Autocorrelation over 90..180 BPM."""
    best_bpm, best_score = 120.0, -1e18
    lags = np.arange(int(60 / 180 / frame_dt), int(60 / 90 / frame_dt) + 1)
    f = flux - flux.mean()
    for lag in lags:
        if lag >= len(f):
            continue
        score = np.dot(f[:-lag], f[lag:])
        if score > best_score:
            best_score = score
            best_bpm = 60.0 / (lag * frame_dt)
    return best_bpm


def estimate_phase(flux: np.ndarray, frame_dt: float, bpm: float):
    """Comb filter: find offset maximizing onset energy on the beat grid."""
    period = 60.0 / bpm / frame_dt  # in frames
    best_off, best_score = 0.0, -1e18
    f = np.maximum(flux - flux.mean(), 0)
    n = len(f)
    for off in np.arange(0, period, 0.5):
        idx = np.arange(int(off), n, period).astype(int)
        idx = idx[idx < n]
        if len(idx) < 4:
            continue
        score = f[idx].sum()
        if score > best_score:
            best_score = score
            best_off = off
    return best_off * frame_dt


def main() -> int:
    result = {}
    # known-BPM metadata wins over autocorrelation (avoids octave errors)
    known = {}
    man_path = os.path.join(PROJ, "tools", "music_manifest.json")
    if os.path.exists(man_path):
        with open(man_path) as f:
            for t in json.load(f):
                if t.get("bpm"):
                    known[t["id"]] = float(t["bpm"])
    # procedural tracks: exact BPM known from gen_music.py
    for tid, bpm in [("tutorial_breeze", 100), ("pixel_parade", 120),
                     ("neon_noodle", 128), ("bamboo_bounce", 132),
                     ("turbo_taco", 150), ("encore_fireworks", 160)]:
        known[tid] = float(bpm)
    for fn in sorted(os.listdir(MUSIC)):
        if not fn.endswith(".ogg"):
            continue
        sid = fn[:-4]
        path = os.path.join(MUSIC, fn)
        data, sr = sf.read(path)
        flux, frame_dt = onset_envelope(data, sr)
        if flux is None:
            print(f"[skip] {sid}: too short")
            continue
        if sid in known:
            bpm = known[sid]
            src = "meta"
        else:
            bpm = estimate_bpm(flux, frame_dt)
            src = "detect"
        phase = estimate_phase(flux, frame_dt, bpm)
        result[sid] = {"bpm": round(bpm, 2), "phase_s": round(phase, 4),
                       "bpm_src": src}
        print(f"[beat] {sid}: bpm={bpm:.1f} ({src}) phase={phase:.3f}s")
    with open(OUT, "w") as f:
        json.dump(result, f, indent=2)
    print(f"DONE: {len(result)} songs -> {OUT}")
    return 0


if __name__ == "__main__":
    sys.exit(main())