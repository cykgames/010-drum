"""Fetch open-source tracks, verify hashes, trim, convert to OGG.

Build-time cache: skips download when the converted OGG already exists.
Office proxy is used automatically via env (urllib picks up http_proxy).
"""
import hashlib
import os
import sys
import urllib.request

import numpy as np
import soundfile as sf

PROJ = r"C:\Users\chunyin.kung\projects\010-drum"
RAW_DIR = os.path.join(PROJ, "tools", "music_raw")
OUT_DIR = os.path.join(PROJ, "assets", "music")
MAX_SECONDS = 100.0
FADE_S = 2.0

# id, url, license, author, bpm (0 = detect), sha256 ("" = skip verify)
TRACKS = [
    ("lasso_lady", "https://opengameart.org/sites/default/files/lassolady_4.ogg",
     "CC0-1.0", "Various OpenGameArt artists", 140,
     "bf1bcd2f81953142d8a2e79766d37ca0bde5c11a435f109f026b0cb937ce6085"),
    ("chipscape", "https://opengameart.org/sites/default/files/chipscape.oggvorbis.ogg",
     "CC0-1.0", "OpenGameArt artist", 0, ""),
    ("strut", "https://opengameart.org/sites/default/files/Strut.oggvorbis.ogg",
     "CC0-1.0", "OpenGameArt artist", 0, ""),
    ("we_are_prophet", "https://opengameart.org/sites/default/files/bu-offensive-birds.mp3",
     "CC0-1.0", "TinyWorlds", 0, ""),
    ("society_in_ruins", "https://opengameart.org/sites/default/files/Society%20in%20Ruins_0.mp3",
     "CC0-1.0", "Spring Spring", 0, ""),
    ("dentaneosuchus_hunt", "https://incompetech.com/music/royalty-free/mp3-royaltyfree/Dentaneosuchus%20Hunt.mp3",
     "CC-BY-4.0", "Kevin MacLeod (incompetech.com)", 114,
     "9db6b36ce1f47769a4f3b5c36c4a06981dea0e7a8fa9d44d7d30ddf180760ace"),
    ("your_call", "https://incompetech.com/music/royalty-free/mp3-royaltyfree/Your%20Call.mp3",
     "CC-BY-4.0", "Kevin MacLeod (incompetech.com)", 120,
     "0dd7f6592a0e66a234f9a2c0afc0ff5583e200bcb9aa2950e7b5bc4066a04041"),
    ("celtic_impulse", "https://incompetech.com/music/royalty-free/mp3-royaltyfree/Celtic%20Impulse.mp3",
     "CC-BY-4.0", "Kevin MacLeod (incompetech.com)", 144,
     "25db9b02ceb9875234f323cc89d38dcdbff2f0bb232d1dd0f662aa9ca5eddd8f"),
    ("bumbly_march", "https://incompetech.com/music/royalty-free/mp3-royaltyfree/Bumbly%20March.mp3",
     "CC-BY-4.0", "Kevin MacLeod (incompetech.com)", 120,
     "c43e98729a91f72f6f03d63d2929b367dc31e7fef7640fc6ba8d5867765798d2"),
    ("tech_live", "https://incompetech.com/music/royalty-free/mp3-royaltyfree/Tech%20Live.mp3",
     "CC-BY-4.0", "Kevin MacLeod (incompetech.com)", 124, ""),
    ("jaunty_gumption", "https://incompetech.com/music/royalty-free/mp3-royaltyfree/Jaunty%20Gumption.mp3",
     "CC-BY-4.0", "Kevin MacLeod (incompetech.com)", 146, ""),
    ("eightbit_dungeon_boss", "https://incompetech.com/music/royalty-free/mp3-royaltyfree/8bit%20Dungeon%20Boss.mp3",
     "CC-BY-4.0", "Kevin MacLeod (incompetech.com)", 134, ""),
    ("cipher", "https://incompetech.com/music/royalty-free/mp3-royaltyfree/Cipher2.mp3",
     "CC-BY-4.0", "Kevin MacLeod (incompetech.com)", 150, ""),
    ("pixel_peeker_polka", "https://incompetech.com/music/royalty-free/mp3-royaltyfree/Pixel%20Peeker%20Polka%20-%20faster.mp3",
     "CC-BY-4.0", "Kevin MacLeod (incompetech.com)", 144, ""),
]


def download(url: str, dest: str) -> None:
    req = urllib.request.Request(url, headers={"User-Agent": "cykagent-music-fetch/1.0"})
    with urllib.request.urlopen(req, timeout=120) as r, open(dest, "wb") as f:
        while True:
            chunk = r.read(1 << 16)
            if not chunk:
                break
            f.write(chunk)


def sha256(path: str) -> str:
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for block in iter(lambda: f.read(1 << 20), b""):
            h.update(block)
    return h.hexdigest()


def trim_and_convert(src: str, dst: str) -> float:
    data, sr = sf.read(src, always_2d=True)
    dur = data.shape[0] / sr
    if dur > MAX_SECONDS:
        n = int(MAX_SECONDS * sr)
        data = data[:n]
        dur = MAX_SECONDS
    # fade out
    fade_n = int(FADE_S * sr)
    if fade_n > 0 and fade_n < data.shape[0]:
        env = np.linspace(1.0, 0.0, fade_n)[:, None]
        data[-fade_n:] *= env
    os.makedirs(os.path.dirname(dst), exist_ok=True)
    # streaming chunked write: libsndfile 1.2.2 stack-overflows on one big
    # OGG write; 5s chunks through an open handle are safe.
    channels = data.shape[1]
    f = sf.SoundFile(dst, "w", samplerate=sr, channels=channels,
                     format="OGG", subtype="VORBIS")
    chunk = 5 * sr
    for i in range(0, data.shape[0], chunk):
        f.write(data[i:i + chunk])
    f.close()
    return dur


def main() -> int:
    os.makedirs(RAW_DIR, exist_ok=True)
    os.makedirs(OUT_DIR, exist_ok=True)
    manifest = []
    for tid, url, lic, author, bpm, expect in TRACKS:
        out_ogg = os.path.join(OUT_DIR, tid + ".ogg")
        if os.path.exists(out_ogg):
            info, _ = sf.info(out_ogg)
            print(f"[skip] {tid} (cached, {info.duration:.1f}s)")
            manifest.append({"id": tid, "url": url, "license": lic,
                             "author": author, "bpm": bpm, "duration_s": info.duration})
            continue
        raw = os.path.join(RAW_DIR, os.path.basename(url.split("?")[0]))
        if not os.path.exists(raw):
            print(f"[get ] {tid} <- {url}")
            try:
                download(url, raw)
            except Exception as e:
                print(f"[FAIL] {tid}: {e}")
                return 1
        if expect:
            got = sha256(raw)
            if got != expect:
                print(f"[FAIL] {tid}: sha256 mismatch {got} != {expect}")
                return 1
            print(f"[ok  ] {tid} hash verified")
        dur = trim_and_convert(raw, out_ogg)
        size = os.path.getsize(out_ogg)
        print(f"[conv] {tid}: {dur:.1f}s -> {size/1e6:.2f} MB ogg")
        manifest.append({"id": tid, "url": url, "license": lic,
                         "author": author, "bpm": bpm, "duration_s": dur})
    # write manifest for chart gen (merge, don't clobber procedural entries)
    import json
    man_path = os.path.join(PROJ, "tools", "music_manifest.json")
    merged = {}
    if os.path.exists(man_path):
        with open(man_path) as f:
            for t in json.load(f):
                merged[t["id"]] = t
    for t in manifest:
        merged[t["id"]] = t
    with open(man_path, "w") as f:
        json.dump(list(merged.values()), f, indent=2)
    print(f"DONE: {len(manifest)} tracks fetched, manifest has {len(merged)}")
    return 0


if __name__ == "__main__":
    sys.exit(main())