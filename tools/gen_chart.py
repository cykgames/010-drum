"""Generate 80 charts (20 songs x 4 difficulties) + charts/index.json.

Deterministic: seeded per (song, difficulty). Notes land on the beat grid
(bpm + phase from beats.json). Patterns per difficulty follow the design doc:
  easy   : quarter notes, big every 4 bars, no rolls
  normal : quarters + some eighths, big every 4 bars, roll every 8 bars
  hard   : eighth patterns, big every 2 bars, roll every 4 bars
  oni    : sixteenth bursts, big every bar, roll every 2 bars
"""
import json
import os
import sys
import zlib

PROJ = r"C:\Users\chunyin.kung\projects\010-drum"
CHARTS = os.path.join(PROJ, "charts")
MANIFEST = os.path.join(PROJ, "tools", "music_manifest.json")
BEATS = os.path.join(PROJ, "tools", "beats.json")

DIFFS = ["easy", "normal", "hard", "oni"]

# song id -> (display name, rating 1..7). Order within rating by bpm.
SONGS = {
    "tutorial_breeze": ("Tutorial Breeze", 1),
    "pixel_parade": ("Pixel Parade", 2),
    "chipscape": ("Chipscape", 2),
    "strut": ("Strut", 2),
    "your_call": ("Your Call", 3),
    "neon_noodle": ("Neon Noodle", 3),
    "we_are_prophet": ("We Are Prophet", 3),
    "society_in_ruins": ("Society in Ruins", 3),
    "dentaneosuchus_hunt": ("Dentaneosuchus Hunt", 4),
    "bumbly_march": ("Bumbly March", 4),
    "tech_live": ("Tech Live", 4),
    "bamboo_bounce": ("Bamboo Bounce", 4),
    "celtic_impulse": ("Celtic Impulse", 5),
    "eightbit_dungeon_boss": ("8-Bit Dungeon Boss", 5),
    "pixel_peeker_polka": ("Pixel Peeker Polka", 5),
    "jaunty_gumption": ("Jaunty Gumption", 6),
    "lasso_lady": ("Lasso Lady", 6),
    "cipher": ("Cipher", 6),
    "turbo_taco": ("Turbo Taco", 6),
    "encore_fireworks": ("Encore Fireworks", 7),
}

CHAPTER_NAMES = ["First Beat", "Street Groove", "Summer Fest", "Neon Alley",
                 "World Drums", "Final Showdown", "Oni Island", "Encore"]


def gen_notes(bpm: float, phase: float, duration: float, diff: str,
              seed: int) -> list:
    import random
    rng = random.Random(seed)
    beat = 60.0 / bpm
    bar = 4 * beat
    notes = []
    # start after 2 bars (let the music establish), end 1 bar before the end
    start_bar = 2
    end_bar = max(start_bar + 1, int(duration // bar) - 1)
    for b in range(start_bar, end_bar):
        t0 = phase + b * bar
        if t0 > duration - bar:
            break
        phrase_end = (b - start_bar) % 4 == 3  # last bar of a 4-bar phrase
        # choose pattern by difficulty
        if diff == "easy":
            slots = [0.0, 1.0, 2.0, 3.0]  # quarter notes
        elif diff == "normal":
            slots = [0.0, 1.0, 1.5, 2.0, 3.0]
            if rng.random() < 0.4:
                slots.append(2.5)
        elif diff == "hard":
            slots = [0.0, 0.75, 1.5, 2.0, 2.5, 3.0, 3.5]
        else:  # oni
            slots = [0.0, 0.25, 0.5, 0.75, 1.5, 2.0, 2.25, 2.5, 3.0, 3.5]
        slots = sorted(set(slots))
        # roll placement (replaces the back half of the bar).
        # dur is 2 beats minus a 60ms guard so the roll ends strictly before
        # the next bar's first note (design rule: no graded note may share
        # judgment with a roll; the engine consumes boundary taps as roll hits).
        roll_dur = 2 * beat - 0.06
        roll = None
        if diff == "normal" and (b - start_bar) % 8 == 7:
            roll = (2.0, roll_dur, 6)
        elif diff == "hard" and (b - start_bar) % 4 == 3:
            roll = (2.0, roll_dur, 8)
        elif diff == "oni" and (b - start_bar) % 2 == 1:
            roll = (2.0, roll_dur, 10)
        if roll:
            slots = [s for s in slots if s < 2.0]
        # big note on phrase-final bar beat 1
        big = phrase_end  # all difficulties get a big note per 4-bar phrase
        if diff == "oni" and (b - start_bar) % 2 == 0 and not roll:
            big = True  # oni: big every other bar even without phrase end
        for s in slots:
            t = t0 + s * beat
            if t > duration - 0.5:
                continue
            if big and s == 0.0:
                notes.append({"t": round(t, 4),
                              "type": "big_don" if rng.random() < 0.5 else "big_ka"})
                big = False
                continue
            # don on beats 1 & 3, ka on beats 2 & 4 and all offbeats
            is_off = (s * 2) % 2 == 1
            is_backbeat = abs(s - 1.0) < 0.01 or abs(s - 3.0) < 0.01
            if is_off or is_backbeat:
                notes.append({"t": round(t, 4), "type": "ka"})
            else:
                notes.append({"t": round(t, 4), "type": "don"})
        if roll:
            notes.append({"t": round(t0 + roll[0] * beat, 4), "type": "roll",
                          "dur": round(roll[1], 4), "hits": roll[2]})
    # final note: big on the last bar
    last_bar_t = phase + end_bar * bar
    if last_bar_t < duration - 0.3:
        notes.append({"t": round(last_bar_t, 4), "type": "big_don"})
    notes.sort(key=lambda n: n["t"])
    return notes


def main() -> int:
    os.makedirs(CHARTS, exist_ok=True)
    with open(MANIFEST) as f:
        manifest = {t["id"]: t for t in json.load(f)}
    with open(BEATS) as f:
        beats = json.load(f)
    # procedural tracks have exact bpm; merge
    for tid, bpm in [("tutorial_breeze", 100), ("pixel_parade", 120),
                     ("neon_noodle", 128), ("bamboo_bounce", 132),
                     ("turbo_taco", 150), ("encore_fireworks", 160)]:
        if tid not in beats:
            beats[tid] = {"bpm": bpm, "phase_s": 0.0}
    # order songs: rating, then bpm
    ordered = sorted(SONGS.keys(),
                     key=lambda s: (SONGS[s][1], manifest.get(s, {}).get("bpm", 0)))
    levels = []
    chapters = [{"id": i + 1, "name": CHAPTER_NAMES[i]} for i in range(8)]
    lid = 0
    for sid in ordered:
        info = manifest.get(sid)
        if info is None:
            print(f"[skip] {sid}: not in manifest")
            continue
        bpm = beats.get(sid, {}).get("bpm", info.get("bpm") or 120)
        phase = beats.get(sid, {}).get("phase_s", 0.0)
        dur = info["duration_s"]
        for di, diff in enumerate(DIFFS):
            lid += 1
            seed = zlib.crc32(("%s|%s" % (sid, diff)).encode()) & 0x7FFFFFFF
            notes = gen_notes(bpm, phase, dur, diff, seed)
            chart = {
                "song_id": sid,
                "difficulty": diff,
                "bpm": bpm,
                "audio": f"res://assets/music/{sid}.ogg",
                "offset_ms": 0.0,
                "duration_s": dur,
                "notes": notes,
            }
            cpath = os.path.join(CHARTS, f"lvl_{lid:03d}.json")
            with open(cpath, "w") as f:
                json.dump(chart, f)
            levels.append({
                "id": lid,
                "chapter": (lid - 1) // 10 + 1,
                "song": sid,
                "difficulty": diff,
                "chart": f"res://charts/lvl_{lid:03d}.json",
                "audio": f"res://assets/music/{sid}.ogg",
                "name": SONGS[sid][0],
                "bpm": bpm,
            })
    index = {"levels": levels, "chapters": chapters}
    with open(os.path.join(CHARTS, "index.json"), "w") as f:
        json.dump(index, f, indent=1)
    print(f"DONE: {len(levels)} levels, {len(chapters)} chapters")
    # quick density report
    for diff in DIFFS:
        counts = [lv for lv in levels if lv["difficulty"] == diff]
        print(f"  {diff}: {len(counts)} levels")
    return 0


if __name__ == "__main__":
    sys.exit(main())