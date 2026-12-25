# 010 · CykDrum

A taiko-style rhythm game for Android (portrait), built with Godot 4.7.2
(`gl_compatibility` renderer). Tap the drum pads in time with scrolling notes.

- **80 levels** = 20 open-licensed songs × 4 difficulties (easy / normal / hard / oni).
- **Note types:** don (drum face), ka (drum rim), roll (hold), big (chord / single-tap).
- **Judgment:** PERFECT / GREAT / GOOD / MISS, combo, gauge, 1–3 stars, unlock progression.
- **Music:** CC0 / CC-BY only — see [`CREDITS.md`](CREDITS.md) for full attribution.

## Running & testing

Headless tests (each prints `DRUM_TEST_PASS` / `DRUM_TEST_FAIL`):

```
godot --headless --path . res://tools/test_judgment.tscn   # judgment engine boundaries
godot --headless --path . res://tools/test_charts_all.tscn # all 80 charts validate
godot --headless --path . res://tools/test_flow.tscn       # menu -> select -> play -> results -> unlock
```

Chart generation / validation: `tools/gen_chart.py`, `tools/validate_charts.py`.

## Design vs implementation

The game was designed with four LLM workers (see
`~/cykagent/workspace/artifacts/010-drum-design/`). Where the shipped
implementation intentionally diverges from the design docs:

### Judgment windows

| | PERFECT | GREAT | GOOD |
|---|---|---|---|
| **Design** (`gameplay.md`) | 30 ms | 65 ms | 110 ms |
| **Implementation default** | 45 ms | 90 ms | 135 ms |

The design specified tighter, more accurate windows (30/65/110 ms). The shipped
default is the more forgiving **45/90/135 ms**, chosen for casual mobile play
where a wider window is friendlier to new players.

The windows are **not hardcoded**: they are configurable at runtime and stored
in `user://settings.cfg` (`gameplay/window_*_ms`). The main-menu **Settings**
offers three presets:

- **Taiko** — 30 / 65 / 110 ms (the design-doc values)
- **Standard** — 45 / 90 / 135 ms (default)
- **Relaxed** — 60 / 120 / 180 ms

`JudgmentEngine.configure_windows(perfect, great, good)` applies them; the
controller reads the saved values on level start. The `WINDOW_PERFECT/GREAT/GOOD`
constants remain as the compile-time defaults.

### Level structure

The design proposed ~68 chapters (6 chapters × 10 + a bonus island). The
implementation ships **80 levels = 20 songs × 4 difficulties**, which gives the
same content a cleaner difficulty-ramp structure and maps directly onto the
song library.

## License

Code: see repo. Music: CC0 / CC-BY per track, attributed in `CREDITS.md`.