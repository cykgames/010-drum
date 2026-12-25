"""Generate SFX: hit_don, hit_ka, miss, clear, ui. Short WAVs, 44.1k mono."""
import os
import sys

import numpy as np
import soundfile as sf

PROJ = r"C:\Users\chunyin.kung\projects\010-drum"
OUT = os.path.join(PROJ, "assets", "audio", "sfx")
SR = 44100


def write(name: str, data: np.ndarray) -> None:
    os.makedirs(OUT, exist_ok=True)
    peak = np.max(np.abs(data))
    if peak > 0:
        data = data / peak * 0.9
    sf.write(os.path.join(OUT, name + ".wav"), data, SR)
    print(f"[sfx ] {name}: {len(data)/SR*1000:.0f}ms")


def hit_don() -> np.ndarray:
    """Low taiko 'don': pitch-dropping sine + body thump."""
    n = int(0.18 * SR)
    t = np.arange(n) / SR
    freq = 220 * np.exp(-t * 18) + 70
    phase = np.cumsum(freq) / SR
    body = np.sin(2 * np.pi * phase) * np.exp(-t * 16)
    click = np.random.default_rng(1).uniform(-1, 1, n) * np.exp(-t * 200) * 0.3
    return (body + click) * np.exp(-t * 4)


def hit_ka() -> np.ndarray:
    """High rim 'ka': bandpass noise click + short ring."""
    n = int(0.09 * SR)
    t = np.arange(n) / SR
    rng = np.random.default_rng(2)
    noise = rng.uniform(-1, 1, n)
    # crude bandpass: difference of smoothed noise
    k = np.ones(8) / 8
    smooth = np.convolve(noise, k, mode="same")
    band = noise - smooth
    ring = np.sin(2 * np.pi * 1800 * t) * np.exp(-t * 60) * 0.4
    return (band * 0.7 + ring) * np.exp(-t * 30)


def miss() -> np.ndarray:
    """Dull thud for miss."""
    n = int(0.15 * SR)
    t = np.arange(n) / SR
    freq = 120 * np.exp(-t * 10) + 50
    phase = np.cumsum(freq) / SR
    return np.sin(2 * np.pi * phase) * np.exp(-t * 14) * 0.7


def clear() -> np.ndarray:
    """Bright arpeggio ding for level clear."""
    n = int(0.6 * SR)
    t = np.arange(n) / SR
    out = np.zeros(n)
    for i, f in enumerate([523.25, 659.25, 783.99, 1046.5]):  # C5 E5 G5 C6
        i0 = int(i * 0.09 * SR)
        seg = int(0.25 * SR)
        if i0 + seg > n:
            seg = n - i0
        tt = np.arange(seg) / SR
        out[i0:i0 + seg] += np.sin(2 * np.pi * f * tt) * np.exp(-tt * 8) * 0.5
    return out


def ui() -> np.ndarray:
    """Short click for menu taps."""
    n = int(0.04 * SR)
    t = np.arange(n) / SR
    return np.sin(2 * np.pi * 1200 * t) * np.exp(-t * 80) * 0.5


def main() -> int:
    write("hit_don", hit_don())
    write("hit_ka", hit_ka())
    write("miss", miss())
    write("clear", clear())
    write("ui", ui())
    print("DONE")
    return 0


if __name__ == "__main__":
    sys.exit(main())