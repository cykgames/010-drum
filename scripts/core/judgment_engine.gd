## Judgment engine: pure state machine, time injected. No nodes, no audio.
## The controller samples the audio clock and calls hit()/update() with it.
class_name JudgmentEngine
extends RefCounted

const WINDOW_PERFECT := 0.045
const WINDOW_GREAT := 0.090
const WINDOW_GOOD := 0.135
const BIG_CHORD_WINDOW := 0.060  # second finger must land within this of first

## Active judgment windows (seconds), configurable per instance via
## configure_windows(). They default to the constants above.
## NOTE: the design doc (artifacts/010-drum-design/gameplay.md) specified
## 30/65/110 ms; the shipped default is the more forgiving 45/90/135 ms for
## casual mobile play. The design value is offered as the "Taiko" preset in
## Settings. See README "Design vs implementation".
var window_perfect := WINDOW_PERFECT
var window_great := WINDOW_GREAT
var window_good := WINDOW_GOOD

const GRADE_PERFECT := 0
const GRADE_GREAT := 1
const GRADE_GOOD := 2
const GRADE_MISS := 3

const PTS_PERFECT := 300
const PTS_GREAT := 200
const PTS_GOOD := 100
const PTS_ROLL_HIT := 100

const GAUGE_START := 0.5
const GAUGE_CLEAR := 0.55
const GAUGE_PERFECT := 0.012
const GAUGE_GREAT := 0.008
const GAUGE_GOOD := 0.005
const GAUGE_MISS := -0.020
const GAUGE_ROLL_HIT := 0.002

enum State { READY, PLAYING, FINISHED }

var chart: ChartData
var state: int = State.READY
## Accessibility: single tap on a big note scores full (default ON = 好按).
var big_note_single_tap: bool = true

var song_time := 0.0
var score := 0
var combo := 0
var max_combo := 0
var counts := {GRADE_PERFECT: 0, GRADE_GREAT: 0, GRADE_GOOD: 0, GRADE_MISS: 0}
var gauge := GAUGE_START
var finished := false

# note state: 0 pending, 1 hit, 2 missed/ended
var _note_state: Array = []
var _head := 0  # first note not yet fully resolved
# roll bookkeeping, parallel to notes
var _roll_hits_left: Array = []
# pending big-note chord: note index -> {"sides": Array[String], "first_t": float}
var _pending_big := {}
# events emitted for the view layer (drained by controller)
var events: Array = []  # [{"kind":"hit","grade":int,"side":String,"t":float,"big":bool}, {"kind":"miss",...}, {"kind":"roll_hit",...}]


func setup(p_chart: ChartData, p_single_tap: bool = true) -> void:
	chart = p_chart
	big_note_single_tap = p_single_tap
	state = State.READY
	song_time = 0.0
	score = 0
	combo = 0
	max_combo = 0
	counts = {GRADE_PERFECT: 0, GRADE_GREAT: 0, GRADE_GOOD: 0, GRADE_MISS: 0}
	gauge = GAUGE_START
	finished = false
	_note_state.clear()
	_roll_hits_left.clear()
	_pending_big.clear()
	events.clear()
	for i in chart.notes.size():
		_note_state.append(0)
		var n: Dictionary = chart.notes[i]
		if n["type"] == ChartData.TYPE_ROLL:
			_roll_hits_left.append(int(n["hits"]))
		else:
			_roll_hits_left.append(0)


## Set the judgment windows in seconds (perfect < great < good). Called by the
## controller from SaveManager settings; defaults to the WINDOW_* constants.
func configure_windows(perfect: float, great: float, good: float) -> void:
	window_perfect = perfect
	window_great = great
	window_good = good


func start() -> void:
	state = State.PLAYING


func _grade_points(grade: int, big: bool) -> int:
	var base := PTS_PERFECT if grade == GRADE_PERFECT else (PTS_GREAT if grade == GRADE_GREAT else PTS_GOOD)
	return base * 2 if big else base


func _grade_gauge(grade: int, big: bool) -> float:
	var g := GAUGE_PERFECT if grade == GRADE_PERFECT else (GAUGE_GREAT if grade == GRADE_GREAT else GAUGE_GOOD)
	return g * 2.0 if big else g


## A touch on `side` ("don"/"ka") at song time `t`.
## Returns grade consumed, or -1 if nothing was hit (whiff, forgiven).
func hit(side: String, t: float) -> int:
	if state != State.PLAYING:
		return -1
	song_time = t
	# 1) active roll? any pad counts.
	for i in range(_head, chart.notes.size()):
		var n: Dictionary = chart.notes[i]
		if n["type"] != ChartData.TYPE_ROLL:
			continue
		if _note_state[i] != 0:
			continue
		if t < n["t"] or t > float(n["t"]) + float(n["dur"]):
			continue
		if _roll_hits_left[i] <= 0:
			continue
		_roll_hits_left[i] -= 1
		score += PTS_ROLL_HIT
		gauge = clampf(gauge + GAUGE_ROLL_HIT, 0.0, 1.0)
		events.append({"kind": "roll_hit", "side": side, "t": t, "note": i})
		if _roll_hits_left[i] == 0:
			_note_state[i] = 1
			_advance_head()
		return -2  # roll hit consumed (not a graded note)
	# 2) graded notes: find closest pending note of matching side within GOOD window.
	var best_i := -1
	var best_dt := 1e9
	for i in range(_head, chart.notes.size()):
		var n: Dictionary = chart.notes[i]
		if _note_state[i] != 0:
			continue
		var ntype := str(n["type"])
		var side_ok := false
		if ntype == ChartData.TYPE_DON or ntype == ChartData.TYPE_BIG_DON:
			side_ok = side == "don" or ntype == ChartData.TYPE_BIG_DON
		elif ntype == ChartData.TYPE_KA or ntype == ChartData.TYPE_BIG_KA:
			side_ok = side == "ka" or ntype == ChartData.TYPE_BIG_KA
		if not side_ok:
			continue
		var dt := absf(float(n["t"]) - t)
		if dt <= window_good and dt < best_dt:
			best_dt = dt
			best_i = i
	if best_i < 0:
		return -1  # whiff
	var note: Dictionary = chart.notes[best_i]
	var ntype := str(note["type"])
	var big := ntype == ChartData.TYPE_BIG_DON or ntype == ChartData.TYPE_BIG_KA
	if not big:
		var grade := _grade_for_dt(best_dt)
		_note_state[best_i] = 1
		_apply_grade(grade, side, t, false)
		_advance_head()
		return grade
	# big note: chord aggregation
	if big_note_single_tap:
		var grade := _grade_for_dt(best_dt)
		_note_state[best_i] = 1
		_apply_grade(grade, side, t, true)
		_advance_head()
		return grade
	if _pending_big.has(best_i):
		var pb: Dictionary = _pending_big[best_i]
		var sides: Array = pb["sides"]
		if side in sides:
			return -1  # same side twice, ignore
		sides.append(side)
		if sides.size() >= 2:
			# complete: grade by earliest correct touch
			_pending_big.erase(best_i)
			var g := _grade_for_dt(absf(float(pb["first_t"]) - float(note["t"])))
			_note_state[best_i] = 1
			_apply_grade(g, side, t, true)
			_advance_head()
			return g
		return -1  # waiting for second finger
	_pending_big[best_i] = {"sides": [side], "first_t": t}
	return -1  # first finger, not judged yet


func _grade_for_dt(dt: float) -> int:
	if dt <= window_perfect:
		return GRADE_PERFECT
	if dt <= window_great:
		return GRADE_GREAT
	return GRADE_GOOD


func _apply_grade(grade: int, side: String, t: float, big: bool) -> void:
	counts[grade] += 1
	score += _grade_points(grade, big)
	gauge = clampf(gauge + _grade_gauge(grade, big), 0.0, 1.0)
	if grade == GRADE_GOOD and big and not big_note_single_tap:
		pass  # single-touch big caps at Good, combo preserved (not reset)
	if grade == GRADE_MISS:
		combo = 0
	else:
		combo += 1
		max_combo = maxi(max_combo, combo)
	events.append({"kind": "hit", "grade": grade, "side": side, "t": t, "big": big})


func _advance_head() -> void:
	while _head < chart.notes.size() and _note_state[_head] != 0:
		_head += 1


## Advance the clock. Marks expired notes as miss. Returns number of new misses.
func update(t: float) -> int:
	if state != State.PLAYING:
		return 0
	song_time = t
	var new_misses := 0
	# resolve expired pending big chords (chord window passed or note expired)
	for idx in _pending_big.keys():
		var n: Dictionary = chart.notes[idx]
		var pb: Dictionary = _pending_big[idx]
		if t > float(pb["first_t"]) + BIG_CHORD_WINDOW \
				or t > float(n["t"]) + window_good:
			_pending_big.erase(idx)
			if _note_state[idx] == 0:
				# single-touch cap: Good, combo preserved (not reset)
				_note_state[idx] = 1
				_apply_grade(GRADE_GOOD, "don", float(n["t"]), true)
				_advance_head()
	# expire notes past the good window
	for i in range(_head, chart.notes.size()):
		var n: Dictionary = chart.notes[i]
		if _note_state[i] != 0:
			continue
		var ntype := str(n["type"])
		if ntype == ChartData.TYPE_ROLL:
			if t > float(n["t"]) + float(n["dur"]):
				_note_state[i] = 1  # roll ended; unfilled hits = fewer points, no penalty
				_advance_head()
			continue
		if t > float(n["t"]) + window_good:
			_note_state[i] = 2
			counts[GRADE_MISS] += 1
			combo = 0
			gauge = clampf(gauge + GAUGE_MISS, 0.0, 1.0)
			events.append({"kind": "miss", "side": "", "t": float(n["t"]), "big": false})
			new_misses += 1
			_advance_head()
		else:
			break  # notes sorted; nothing further can expire
	return new_misses


func finish() -> void:
	if state == State.FINISHED:
		return
	state = State.FINISHED
	finished = true


func is_cleared() -> bool:
	return gauge >= GAUGE_CLEAR


func total_notes() -> int:
	return chart.notes.size()


func judged_notes() -> int:
	var done := 0
	for s in _note_state:
		if s != 0:
			done += 1
	return done


func accuracy() -> float:
	var total := total_notes()
	if total == 0:
		return 0.0
	var w: float = counts[GRADE_PERFECT] * 1.0 + counts[GRADE_GREAT] * 0.65 \
		+ counts[GRADE_GOOD] * 0.3
	return w / float(total)


func rank() -> String:
	var a := accuracy()
	if a >= 0.95:
		return "S"
	if a >= 0.85:
		return "A"
	if a >= 0.70:
		return "B"
	if a >= 0.50:
		return "C"
	return "D"


## Stars: 1 = cleared, 2 = score >= 75% of max, 3 = full combo (0 miss).
func stars() -> int:
	if not is_cleared():
		return 0
	var s := 1
	if chart.max_score() > 0 and score >= int(float(chart.max_score()) * 0.75):
		s = 2
	if counts[GRADE_MISS] == 0:
		s = 3
	return s