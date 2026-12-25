"""Chart validator: hard rules from the design doc (gameplay.md sec 3.2).

Checks every chart in charts/index.json:

HARD ERRORS (unambiguous design rules):
  1. min gap between consecutive graded notes (don/ka/big_don/big_ka):
       easy >= 200ms, normal >= 125ms, hard >= 80ms, oni >= 60ms
  2. no graded note may fall inside a roll's active window
     (roll hits must not share judgment with other notes).

WARNINGS (density guidance; the design table is internally inconsistent --
see README "design vs implementation" -- so these are reported, not fatal):
  3. peak 1s sliding window over graded notes vs cap (easy 2.5 / normal 4.0
     / hard 6.0 / oni 9.0), scaled by bpm/140.
  4. average NPS vs range (easy 0.8-1.6 / normal 1.6-2.6 / hard 2.6-4.0 /
     oni 4.0-6.0), scaled by bpm/140.

Exit code 0 = no hard errors, 1 = any hard error.
"""
import json
import os
import sys

PROJ = r"C:\Users\chunyin.kung\projects\010-drum"
CHARTS = os.path.join(PROJ, "charts")

GRADED = {"don", "ka", "big_don", "big_ka"}
MIN_GAP_MS = {"easy": 200.0, "normal": 125.0, "hard": 80.0, "oni": 60.0}
PEAK_CAP = {"easy": 2.5, "normal": 4.0, "hard": 6.0, "oni": 9.0}
NPS_RANGE = {"easy": (0.8, 1.6), "normal": (1.6, 2.6),
             "hard": (2.6, 4.0), "oni": (4.0, 6.0)}
REF_BPM = 140.0


def validate(chart: dict):
    """Returns (errors, warnings, stats)."""
    errs, warns = [], []
    diff = chart["difficulty"]
    bpm = float(chart.get("bpm") or 120.0)
    scale = bpm / REF_BPM
    notes = chart["notes"]
    graded = [n for n in notes if n["type"] in GRADED]
    rolls = [n for n in notes if n["type"] == "roll"]

    # 1) min gap between consecutive graded notes (hard)
    ts = sorted(float(n["t"]) for n in graded)
    min_gap = None
    for a, b in zip(ts, ts[1:]):
        gap = (b - a) * 1000.0
        if min_gap is None or gap < min_gap:
            min_gap = gap
    if min_gap is not None and min_gap < MIN_GAP_MS[diff] - 1e-6:
        errs.append("min gap %.1fms < %.0fms" % (min_gap, MIN_GAP_MS[diff]))

    # 2) no graded note inside a roll window (hard)
    for r in rolls:
        rt, re = float(r["t"]), float(r["t"]) + float(r["dur"])
        for n in graded:
            if rt <= float(n["t"]) <= re:
                errs.append("graded note at %.3f inside roll [%.3f, %.3f]"
                            % (float(n["t"]), rt, re))
                break

    # 3) peak 1s sliding window (warning, bpm-scaled cap)
    peak = 0
    j = 0
    for i in range(len(ts)):
        while ts[i] - ts[j] >= 1.0:
            j += 1
        peak = max(peak, i - j + 1)
    cap_scaled = PEAK_CAP[diff] * scale
    if peak > cap_scaled + 1e-6:
        warns.append("peak 1s window %d > %.2f (scaled cap, bpm=%.0f)"
                     % (peak, cap_scaled, bpm))

    # 4) average NPS (warning, bpm-scaled range)
    nps = None
    if len(ts) >= 2 and ts[-1] > ts[0]:
        nps = (len(ts) - 1) / (ts[-1] - ts[0])
        lo, hi = NPS_RANGE[diff]
        if nps < lo * scale - 1e-6 or nps > hi * scale + 1e-6:
            warns.append("avg NPS %.2f outside [%.2f, %.2f] (scaled, bpm=%.0f)"
                         % (nps, lo * scale, hi * scale, bpm))

    stats = {"min_gap_ms": min_gap, "peak_1s": peak, "nps": nps,
             "graded": len(graded), "rolls": len(rolls)}
    return errs, warns, stats


def main() -> int:
    with open(os.path.join(CHARTS, "index.json")) as f:
        idx = json.load(f)
    levels = idx["levels"]
    hard_fail = []
    warn_list = []
    per_diff = {d: [0, 0] for d in MIN_GAP_MS}
    for lv in levels:
        cpath = os.path.join(PROJ, lv["chart"].replace("res://", "").replace("/", os.sep))
        with open(cpath) as f:
            chart = json.load(f)
        errs, warns, st = validate(chart)
        d = lv["difficulty"]
        per_diff[d][1] += 1
        if errs:
            hard_fail.append((lv["id"], lv["song"], d, errs))
        else:
            per_diff[d][0] += 1
        if warns:
            warn_list.append((lv["id"], lv["song"], d, warns, st))
    print("validated %d charts" % len(levels))
    for d in ("easy", "normal", "hard", "oni"):
        p, t = per_diff[d]
        print("  %-6s %d/%d pass (hard rules)" % (d, p, t))
    if hard_fail:
        print("HARD FAILURES (%d):" % len(hard_fail))
        for lid, song, d, errs in hard_fail:
            print("  lvl %03d %s/%s: %s" % (lid, song, d, "; ".join(errs)))
    if warn_list:
        print("DENSITY WARNINGS (%d):" % len(warn_list))
        for lid, song, d, warns, st in warn_list:
            print("  lvl %03d %s/%s: %s" % (lid, song, d, "; ".join(warns)))
    if hard_fail:
        return 1
    print("ALL_CHARTS_PASS (hard rules)")
    return 0


if __name__ == "__main__":
    sys.exit(main())