# 010-drum — Technical Design Document

- **Game**: `010-drum`, Taiko-style rhythm game (don / ka, big notes)
- **Engine**: Godot 4.7.2, `gl_compatibility` renderer (desktop + mobile)
- **Target**: Android portrait, low-end phones (60 fps, no Forward+ features)
- **Family reference**: `001-parkour` … `009-shooter` — `project.godot`,
  `scripts/`, `scenes/`, `tools/test_*.tscn` headless tests, shared `fx/`
  VFX suite, `export_presets.cfg`. This document follows those conventions
  and deliberately does **not** introduce a new framework.
- **Status**: design only. No game code exists yet. Decisions below are
  binding for the first implementation wave unless a headless test or an
  on-device measurement proves otherwise.

---

## 0. Decision summary

| # | Decision | Rationale (one line) |
|---|----------|----------------------|
| D1 | One non-2D `AudioStreamPlayer` for music; pooled non-2D players for SFX | No positional audio in a rhythm game; 2D adds nothing |
| D2 | All scheduling/judgment uses one `audio_clock()` = `get_playback_position()` + calibrated offset | Frame `delta` drifts, hitches, and breaks on pause |
| D3 | Charts are JSON, generated deterministically (BPM + seed) or hand-authored | Diffable, Python-generatable, no `.import` churn, ~20 KB/chart |
| D4 | Highway is a single `Node2D._draw()` — zero per-note nodes | One canvas item, no instantiation churn, trivially 60 fps |
| D5 | Judgment/score/unlock are pure `RefCounted` classes, time injected | Headless-testable without audio, display, or nodes |
| D6 | Input judged in `_input()` against the clock sampled in the same call | Avoids up-to-one-frame (16.7 ms) judgment error |
| D7 | Big notes require two simultaneous touches (one per side) | Matches Taiko; single touch caps at Good |

---

## 1. Audio-visual sync architecture

### 1.1 Player choice: `AudioStreamPlayer`, never `AudioStreamPlayer2D`

- **Music**: exactly one dedicated `AudioStreamPlayer` (`MusicPlayer`),
  bus `Music`, `stream_paused` for pause. No `2D` variant: the drum is
  centered, there is no listener position, and `AudioStreamPlayer2D`
  attenuation/panning would only add failure modes.
- **SFX** (hit drum, miss thud, UI): a fixed pool of 8–12 plain
  `AudioStreamPlayer` nodes on bus `SFX`, round-robin, `play()` only —
  never `queue_free()`/`instantiate()` per hit. Pool size 8 is enough:
  worst case is two simultaneous big-note hits + one UI sound.
- **Buses**: `default_bus_layout.tres` with `Master → Music`, `Master → SFX`.
  Music volume is independent so SFX never masks the beat.
- **Format**: music as OGG Vorbis (looping, `loop_mode` off for songs),
  SFX as WAV (short, sample-accurate). Import: `force/44100` is **not**
  set — keep native rate; do not resample in code.

### 1.2 The one clock: `audio_clock()`

```gdscript
# scripts/game/audio_clock.gd — RefCounted, wraps the music player
func song_position() -> float:
    if not player.playing:
        return _frozen_position
    return player.get_playback_position() + _calibrated_offset
```

Rules:

1. **Single source of truth.** Highway rendering, miss detection, and
   judgment all call `song_position()`. Nothing else may compute song
   time: no `Time.get_ticks_usec()` accumulation, no `_process(delta)`
   accumulation, no `Engine.time_scale` tricks. `delta` accumulation
   drifts on frame hitches and is wrong after pause; `get_playback_position()`
   is driven by the audio server, so it freezes correctly with
   `stream_paused = true` and resumes without a jump.
2. **Latency offset is calibrated, not assumed.** `get_playback_position()`
   reports the stream position the audio server has *mixed*, which leads
   what the user actually hears by the output latency
   (`AudioServer.get_output_latency()`). The sign and magnitude of the
   correction are device-dependent, so:
   - `_calibrated_offset` defaults to `0.0` and is **never** hard-coded
     from `get_output_latency()` in production code.
   - A first-run / settings calibration (tap along to a metronome, or
     tap the beat flash) measures the offset and stores it in
     `user://settings.cfg` under `audio_offset_ms`.
   - The calibration routine must be validated on the real test phones
     (A57 / A54) before the default is changed. Until then, Perfect
     windows (§4) are the safety margin.
3. **Guard the first frames.** `get_playback_position()` may return `0.0`
   before the first audio frame is mixed. `GameController` must not
   judge or spawn until `player.playing and song_position() > 0.0` (or a
   100 ms grace after `play()`), and must treat a non-monotonic sample
   (position going backwards by > 50 ms) as a restart, not a hit.
4. **No seeking mid-song.** `play(from_position)` is used only at song
   start (count-in offset). Mid-song `seek` desyncs the audio server
   buffer and is forbidden.

### 1.3 Note scheduling driven by the audio clock

- `GameController._process(_delta)` ignores `_delta` for timing. Each
  frame it polls `song_position()` once, then:
  1. advances the chart head pointer (see §3.3),
  2. asks `JudgmentEngine.update(song_time)` for newly-missed notes,
  3. calls `HighwayView.queue_redraw()` (positions are recomputed in
     `_draw()` from the same `song_time`).
- Spawn/despawn is a pure function of `note.time_s - song_time`
  (§3.3). A 200 ms frame hitch therefore only delays one redraw; notes
  do not accumulate error, because their position is recomputed from
  the clock, not integrated.
- Count-in: `play()` is called, then a 1-beat lead-in is baked into the
  chart (`first_note_time >= 1.0 * 60.0 / bpm`). No separate countdown
  timer that could drift from the audio.

### 1.4 Input timestamp compensation (touch latency)

- Godot `InputEventScreenTouch` carries no reliable device timestamp,
  so the event receipt time is taken as `Time.get_ticks_usec()` at the
  top of `_input()`, and — critically — `song_position()` is sampled
  **in the same `_input()` call**, before the next frame. Judging in
  `_process()` instead would add up to one frame (16.7 ms at 60 fps,
  33 ms at 30 fps) of systematic lateness, which is ~40 % of the
  Perfect window.
- A second, user-calibrated `input_offset_ms` (default `0`) is added to
  the sampled song time: `judge_time = song_position() + input_offset_ms / 1000.0`.
  This absorbs touch-panel latency that the audio calibration cannot
  see. It is stored separately from `audio_offset_ms` so the two
  calibrations never fight.
- Input mapping (portrait, Taiko-style):
  - Left half of the drum area → `don`; right half → `ka`.
  - `InputEventScreenTouch` only; `emulate_mouse_from_touch = false`
    in `project.godot` so a touch is never double-counted as a mouse
    click. Multi-touch is required for big notes (§4.3).
  - Keyboard fallback for desktop testing: `D`/`F` = don, `J`/`K` = ka.
    Same `JudgmentEngine.hit(side, judge_time)` entry point.
- `InputEventScreenDrag` is ignored for judgment (only touch-down
  counts). A touch that starts outside the drum area is ignored, not
  buffered.

---

## 2. Chart data format

### 2.1 Format: JSON (not GDScript `Resource`)

| Criterion | JSON | `.tres` Resource |
|-----------|------|------------------|
| Authoring | Python generator, `jq`, any editor | Editor only, or fragile text |
| Diff / review | Clean, one note per line | Noisy, `uid` churn |
| Load cost | `FileAccess` + `JSON.parse_string`, ~ms | Resource loader + import pipeline |
| Repo bloat | ~20 KB per 500-note chart | Similar, plus `.import` files |
| Validation | Explicit schema check in loader | Implicit, fails late |

**Decision: JSON.** A `Resource` buys nothing here — charts are data,
not behaviour, and the loader normalizes them into a plain `ChartData`
`RefCounted` (§2.3) anyway.

### 2.2 Schema

```json
{
  "version": 1,
  "id": "lvl_001",
  "title": "First Beat",
  "bpm": 120.0,
  "offset_ms": 0,
  "duration_s": 62.4,
  "music": "res://assets/music/lvl_001.ogg",
  "seed": 12345,
  "difficulty": 1,
  "notes": [
    { "time_s": 2.000, "type": "don", "big": false },
    { "time_s": 2.500, "type": "ka",  "big": false },
    { "time_s": 4.000, "type": "don", "big": true  }
  ]
}
```

- `notes[]` is the only required array. Each note is exactly
  `{time_s: float, type: "don"|"ka", big: bool}`.
- `time_s` is seconds from song start (audio clock domain, §1.2).
  Times are rounded to milliseconds by the generator; the loader
  rejects non-finite or negative values.
- `offset_ms` shifts the whole chart (for songs whose first beat is
  not at 0.0). Applied once at load: `time_s += offset_ms / 1000.0`.
- `seed` is recorded even for hand-authored charts (`seed: 0` = hand).
  It makes generated charts byte-reproducible (§2.4).

### 2.3 Loader contract

`scripts/core/chart_loader.gd` (`ChartLoader.load_chart(path) -> ChartData`):

1. Read file, `JSON.parse_string`; on parse error return `null` and
   log the path — never crash the menu.
2. Validate: `version == 1`, `notes` is an Array, every note has a
   valid `type` and numeric `time_s`, notes are **strictly increasing**
   in `time_s` (unsorted charts are rejected, not silently sorted —
   a generator bug must fail loudly in tests).
3. Apply `offset_ms`, build `ChartData` (RefCounted) holding a sorted
   `Array[Dictionary]` plus `note_count`, `duration_s`, `bpm`.
4. Cache by path in a dictionary; charts are loaded once per level
   select, never per frame.

### 2.4 Authoring: deterministic generator + hand-authored overrides

- **Generator** (`tools/gen_chart.py`, Python, stdlib only): given
  `--bpm`, `--seed`, `--difficulty`, `--duration`, `--out`, it emits a
  chart deterministically:
  - Beat grid from BPM; subdivision by difficulty (1: quarter notes,
    2: quarter + occasional eighth, 3+: eighths + occasional sixteenth).
  - `random.Random(seed)` only — no `time`, no global RNG — so the
    same arguments produce a byte-identical file (sorted keys, fixed
    float formatting). This is asserted by `tools/test_chart_gen.py`.
  - Rules enforced by construction: minimum gap between notes
    (`>= 0.5 * beat` at difficulty 1, `>= 0.25 * beat` above), big
    notes only on beat boundaries and at most 1 in 8 notes, don/ka
    alternation biased against 4+ same-type runs.
- **Hand-authored** charts live in the same `charts/` directory and
  take precedence: the generator never overwrites an existing file
  without `--force`. Hand charts are the norm for the first 10 levels;
  generated charts fill the 60+ level catalogue.
- **60+ levels without bloat**: one JSON per level (~10–30 KB) plus a
  single `charts/index.json` manifest:

  ```json
  { "levels": [
    { "id": "lvl_001", "chart": "charts/lvl_001.json",
      "title": "First Beat", "difficulty": 1, "bpm": 120.0,
      "duration_s": 62.4, "seed": 12345, "unlock_after": null }
  ] }
  ```

  The manifest is the only file the level-select screen reads; chart
  JSON is loaded lazily on play. Total chart data for 60 levels is
  ~1 MB — negligible next to the music. Music files are the real size
  cost and are handled by the export preset, not by chart design.

---

## 3. Note highway rendering

### 3.1 Layout

Portrait, drum centered at the bottom third. Notes fall vertically
from the top toward the drum (Taiko-style approach). The drum itself
is a static `TextureRect`/`Sprite2D` in the scene; only the notes move.

### 3.2 Rendering: one `Node2D._draw()`, zero per-note nodes

- `HighwayView` (`scripts/game/highway_view.gd`, extends `Node2D`)
  draws **all** visible notes in a single `_draw()` pass using
  pre-loaded textures (`draw_texture_rect` for don/ka, a ring texture
  for big notes). One canvas item, one draw batch, no per-note
  `Sprite2D`, no `instantiate()`, no scene tree churn.
- Why not `MultiMesh2D`? It is the right tool for hundreds of
  identical instances; a rhythm highway shows at most ~8 notes at
  once (lead time 1.2 s × max density). `_draw()` is simpler, needs
  no shader, and works identically on `gl_compatibility`.
- Why not one `Node2D` per note? Node creation/freeing per note is
  GC and scene-tree overhead on low-end devices, and each node is a
  separate canvas item. Rejected.
- **Object pooling** therefore applies to *effects*, not notes:
  hit bursts and judgment popups use a fixed pool of 16 `Sprite2D`
  nodes managed by `fx/VisualFx.gd` (family-shared suite, copied
  verbatim from 009). Notes themselves are never pooled — they are
  drawn, not instantiated.
- `queue_redraw()` is called once per `_process()` frame from
  `GameController` (which already polls the clock). `_draw()` reads
  the current `song_time` passed in by the controller; it never
  queries the audio player itself.

### 3.3 Spawn / despawn window and position math

- `LEAD_TIME = 1.2` s (approach time). A note is drawn iff
  `-MISS_WINDOW <= note.time_s - song_time <= LEAD_TIME`.
- Screen position is a pure function of the clock:

  ```
  progress = 1.0 - (note.time_s - song_time) / LEAD_TIME   # 0..1
  y = top_y + progress * (drum_y - top_y)
  ```

  No velocity integration, so frame hitches do not accumulate error.
- The controller keeps a head index into the sorted `notes` array and
  advances it monotonically; `_draw()` iterates only the visible
  slice `[head, head + visible_count)`. It never scans the whole
  chart per frame. Despawn is implicit: once
  `note.time_s - song_time < -MISS_WINDOW` the note is no longer in
  the slice (and `JudgmentEngine.update()` has already marked it
  missed, §4).
- Big notes draw at 1.4× scale with a ring; don/ka use distinct
  colours (red / blue) and shapes so colour-blind players can tell
  them apart by shape alone.

---

## 4. Judgment engine

### 4.1 Pure logic, no nodes

`scripts/core/judgment_engine.gd` — `class_name JudgmentEngine extends RefCounted`.
It has **no** `Node`, `AudioStreamPlayer`, or `Time` dependency. All
time is injected as a `float` parameter. This is what makes §5 possible:
tests drive it with a fake clock and assert exact outcomes.

```gdscript
func reset(chart: ChartData) -> void
func hit(side: String, song_time: float) -> Dictionary  # {grade, note_index, ...}
func update(song_time: float) -> Array                  # newly missed notes
func state() -> Dictionary                              # combo, score, counts, rank
```

### 4.2 Windows and scoring

> **Canonical spec (unified 2026-12-25)**: judgment windows are
> **configurable parameters** (`configure_windows()` on the engine,
> persisted in `user://settings.cfg`), default **45 / 90 / 135 ms**
> as shown below. This is the single source of truth; gameplay.md
> originally proposed 30/65/110 ms (arcade baseline) and has been
> aligned to these values. Rationale: one standard across design
> docs, and touch+audio latency on phones (30–80 ms) makes a 30 ms
> Perfect window too strict. Players can switch presets in Settings
> (Taiko 30/65/110, Standard 45/90/135 default, Relaxed 60/120/180).

Windows are symmetric around `note.time_s` (seconds):

| Grade | Window (default) | Base score |
|-------|--------|-----------|
| Perfect | ±0.045 | 300 |
| Great   | ±0.090 | 200 |
| Good    | ±0.135 | 100 |
| Miss    | beyond ±0.135, or wrong type | 0 |

- `hit()` finds the nearest **unjudged** note of the requested `type`
  within the Good window. If the nearest note is of the other type,
  the hit is a whiff: no note is consumed, combo is **not** reset
  (a stray tap must not punish), and the result is `{grade: "none"}`.
  The note itself is still judged by `update()` when it passes.
- `update(song_time)` marks every unjudged note with
  `note.time_s + 0.135 < song_time` as Miss, resets combo, and
  returns the missed notes so the controller can play the miss SFX.
- Score: `score += base * (2 if note.big else 1)`. Combo is tracked
  (`combo`, `max_combo`) but does **not** multiply score — the formula
  stays linear and exactly testable. Accuracy and rank are derived
  from counts only:

  ```
  accuracy = (300*perfect + 200*great + 100*good) / (300 * total_notes) * 100
  rank: S >= 95, A >= 90, B >= 80, C >= 70, else D
  ```

- State machine: `IDLE → PLAYING → FINISHED` (plus `PAUSED` while
  `stream_paused`). `hit()`/`update()` are no-ops outside `PLAYING`.
  `FINISHED` is entered when `song_time >= chart.duration_s` and all
  notes are judged; the controller then writes the result and unlock
  state (§5, `test_unlock`).

### 4.3 Big notes

A big note requires **two** touches, one on each side, both within
the Good window of `note.time_s`. The first touch arms the note
(visual flash); the second completes it and grades by the *later*
touch's offset. A single touch on a big note grades at most `Good`
and consumes the note (no second chance) — this keeps the engine
deterministic without a pending-note timeout. `hit()` returns
`{grade, big_armed: bool}` so the controller can flash the drum.

---

## 5. Headless test plan

### 5.1 Harness convention (copied from 009)

Each test is a pair `tools/test_<name>.gd` + `tools/test_<name>.tscn`
(a bare `Node` with the script attached). The script:

- defines `_expect(cond, what)` counting failures,
- installs a watchdog `get_tree().create_timer(60.0)` that quits
  with code 1 on timeout,
- prints `DRUM_TEST_PASS` / `DRUM_TEST_FAIL` and calls
  `get_tree().quit(0)` / `get_tree().quit(1)`.

Run (Godot 4.7.2 console binary):

```
Godot_v4.7.2-stable_win64_console.exe --headless --fixed-fps 60 --path . res://tools/test_judgment.tscn
```

`tools/run_tests.cmd` runs every `test_*.tscn` in turn and exits
non-zero if any fails. Tests must never require audio playback, a
display, or touch hardware — the judgment engine takes injected
time, and the audio clock is tested through a fake player stub.

### 5.2 Test cases

| Test | Asserts |
|------|---------|
| `test_judgment` | Perfect/Great/Good boundaries at ±0.045/±0.090/±0.135 (both sides, ±1 ms inside/outside); wrong-type hit consumes nothing; `update()` misses exactly the expired notes and resets combo; big note needs two sides, single touch caps at Good; `hit()` outside `PLAYING` is a no-op |
| `test_chart_load` | Valid chart loads with correct `note_count`/`duration_s`; unsorted notes rejected; bad `type` rejected; negative `time_s` rejected; missing file returns `null` (no crash); `offset_ms` applied exactly once |
| `test_score` | A scripted hit sequence (known grades, incl. big notes) yields the exact expected `score`, `max_combo`, `accuracy`, and `rank`; all-miss run scores 0 / rank D; perfect run scores `300 * total` (×2 for big) |
| `test_unlock` | Clearing level N unlocks N+1 and only N+1; failing (rank D / incomplete) unlocks nothing; re-clearing does not regress progress; save → load round-trip preserves unlocked set and best scores (uses a temp `user://` path, cleaned up after) |
| `test_highway_math` | `progress`/`y` at `note.time_s - song_time == LEAD_TIME` (top), `== 0` (drum), `== -MISS_WINDOW` (despawn boundary); visible slice never includes notes outside the window; head index is monotonic across a simulated 200 ms hitch |
| `test_chart_gen` (Python) | Same `--bpm/--seed` produces byte-identical JSON; generated charts pass `ChartLoader` validation; min-gap and big-note rules hold for difficulties 1–5 |

### 5.3 What is deliberately not headless-tested

Real audio latency, touch-panel latency, and 60 fps on a low-end
device cannot be asserted headlessly. They are covered by the
on-device calibration (§1.2/§1.4) and a manual A57/A54 smoke pass
before release. The headless suite guarantees the *logic* is right;
calibration guarantees the *clock* is right.

---

## 6. File layout proposal

```
010-drum/
├── project.godot                 # gl_compatibility, portrait 540x960,
│                                 # stretch canvas_items, emulate_mouse_from_touch=false
├── export_presets.cfg           # Android arm64-v8a only (family rule)
├── icon.png
├── default_bus_layout.tres      # Master / Music / SFX
├── scripts/
│   ├── core/                    # pure logic, no Nodes (headless-tested)
│   │   ├── judgment_engine.gd   # §4
│   │   ├── chart_loader.gd      # §2.3
│   │   ├── chart_data.gd        # RefCounted chart model
│   │   ├── score_state.gd       # accuracy / rank derivation
│   │   ├── unlock_manager.gd    # §5 test_unlock
│   │   └── save_manager.gd      # user://settings.cfg + progress
│   ├── game/
│   │   ├── audio_clock.gd       # §1.2 (wraps MusicPlayer)
│   │   ├── music_player.gd      # single AudioStreamPlayer + SFX pool
│   │   ├── highway_view.gd      # §3.2 _draw()
│   │   ├── drum_input.gd        # §1.4 touch/keyboard -> hit()
│   │   └── game_controller.gd   # polls clock, drives engine + view
│   └── ui/
│       ├── main_menu.gd
│       ├── level_select.gd      # reads charts/index.json only
│       ├── results_screen.gd
│       └── calibration.gd      # audio + input offset measurement
├── scenes/
│   ├── main_menu.tscn
│   ├── level_select.tscn
│   ├── game.tscn                # MusicPlayer, HighwayView, drum, HUD
│   └── results.tscn
├── charts/
│   ├── index.json               # level manifest (§2.4)
│   └── lvl_001.json …           # one JSON per level
├── assets/
│   ├── music/                   # .ogg, one per level
│   ├── audio/sfx/               # .wav: hit_don, hit_ka, miss, ui
│   └── sprites/                 # note_don.png, note_ka.png, ring.png, drum.png
├── fx/                          # shared VFX suite, copied from 009 (VisualFx.gd etc.)
├── tools/
│   ├── gen_chart.py             # deterministic chart generator (§2.4)
│   ├── gen_music.py             # placeholder/chiptune music generator
│   ├── run_tests.cmd            # runs all test_*.tscn, aggregates exit code
│   ├── test_judgment.gd/.tscn
│   ├── test_chart_load.gd/.tscn
│   ├── test_score.gd/.tscn
│   ├── test_unlock.gd/.tscn
│   ├── test_highway_math.gd/.tscn
│   └── test_chart_gen.py
└── docs/
    └── (this design, kept as docs/tech.md in the repo)
```

`project.godot` specifics: `window/size/viewport_width=540`,
`viewport_height=960`, `stretch/mode="canvas_items"`,
`stretch/aspect="keep_width"` (portrait phones vary in height, not
width), `renderer/rendering_method="gl_compatibility"` and
`.mobile="gl_compatibility"`, `textures/vram_compression/import_etc2_astc=true`.

---

## 7. Risks and open questions

1. **Latency sign/magnitude** (§1.2): the `get_playback_position()`
   correction must be measured on A57/A54; the default offset stays
   `0.0` until calibration data exists. This is the single biggest
   sync risk.
2. **Music/chart alignment**: generated charts assume a metronomic
   track. Real songs need hand-authored charts or a reliable
   `offset_ms`/`first_beat_s`; do not ship generated charts against
   non-looping music without a listening pass.
3. **Big-note UX**: two-finger hits may feel awkward on small phones.
   If playtesting shows it, the fallback (single touch = Good cap,
   §4.3) is already implemented — no engine change needed.
4. **Lead time vs. difficulty**: 1.2 s is fixed in v1. If high-BPM
   levels feel rushed, make `LEAD_TIME` a per-level manifest field
   (default 1.2) rather than a global constant.
