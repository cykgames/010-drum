## Highway + drum pads + FX, all in ONE _draw() canvas item.
## Zero per-note nodes: positions are pure clock math (headless-testable
## via the static helpers below).
class_name HighwayView
extends Node2D

const LANE_X := 270.0
const LANE_W := 170.0
const Y_TOP := -60.0
const Y_HIT := 620.0
const LEAD_TIME := 1.2
const HIT_RING_R := 58.0

const COL_BG := Color("23243f")
const COL_LANE := Color("2c2e52")
const COL_DON := Color("ff4d6a")
const COL_KA := Color("3ec8ff")
const COL_BIG := Color("ffd23e")
const COL_ROLL := Color("ffe066")
const COL_LINE := Color("ffffff")
const COL_PAD_L := Color("3a1b2e")
const COL_PAD_R := Color("16283a")
const COL_PERFECT := Color("7cff6b")
const COL_GREAT := Color("ffd23e")
const COL_GOOD := Color("3ec8ff")
const COL_MISS := Color("ff4d6a")

var engine: JudgmentEngine
var song_time := 0.0
var fx_list: Array = []  # {"kind","x","y","t0","dur","color","text"}
var pad_flash := {"don": -10.0, "ka": -10.0}
var shake_t := -10.0
var shake_amp := 0.0
var now := 0.0  # wall clock for FX (Time.get_ticks_msec()/1000)
var _fx_seq := 0  # stagger overlapping judgment texts


## Pure math: y position of a note at song time `st`.
## At st == t - LEAD_TIME -> Y_TOP; at st == t -> Y_HIT.
static func note_y(t_note: float, st: float, y_top: float = Y_TOP,
		y_hit: float = Y_HIT, lead: float = LEAD_TIME) -> float:
	var progress := (st - (t_note - lead)) / lead
	return y_top + progress * (y_hit - y_top)


static func note_visible(t_note: float, st: float, lead: float = LEAD_TIME,
		margin: float = 0.2) -> bool:
	return st >= t_note - lead - margin and st <= t_note + JudgmentEngine.WINDOW_GOOD + margin


func add_fx(kind: String, x: float, y: float, dur: float, color: Color, text := "") -> void:
	fx_list.append({"kind": kind, "x": x, "y": y, "t0": now, "dur": dur,
		"color": color, "text": text})
	if fx_list.size() > 24:
		fx_list.pop_front()


## Always-on pad feedback: fires on EVERY tap, hit or whiff.
func pad_tap_fx(side: String) -> void:
	pad_flash[side] = now
	var cx := 135.0 if side == "don" else 405.0
	add_fx("padring", cx, 840.0, 0.25,
		COL_DON if side == "don" else COL_KA)


func hit_fx(grade: int, side: String, big: bool) -> void:
	var col := COL_PERFECT if grade == JudgmentEngine.GRADE_PERFECT else (
		COL_GREAT if grade == JudgmentEngine.GRADE_GREAT else COL_GOOD)
	var txt := "PERFECT" if grade == JudgmentEngine.GRADE_PERFECT else (
		"GREAT" if grade == JudgmentEngine.GRADE_GREAT else "GOOD")
	add_fx("ring", LANE_X, Y_HIT, 0.35, col)
	# stagger judgment text so rapid hits don't stack on one spot
	var y := Y_HIT - 90.0 - float(_fx_seq % 3) * 46.0
	_fx_seq += 1
	add_fx("text", LANE_X, y, 0.5, col, txt)
	pad_flash[side] = now
	if big:
		shake_t = now
		shake_amp = 6.0


func miss_fx() -> void:
	var y := Y_HIT - 90.0 - float(_fx_seq % 3) * 46.0
	_fx_seq += 1
	add_fx("text", LANE_X, y, 0.5, COL_MISS, "MISS")


func roll_fx(side: String) -> void:
	pad_flash[side] = now
	add_fx("ring", LANE_X, Y_HIT, 0.2, COL_ROLL)


func _process(_delta: float) -> void:
	now = float(Time.get_ticks_msec()) / 1000.0
	# prune expired fx
	var keep := []
	for f in fx_list:
		if now - f["t0"] < f["dur"]:
			keep.append(f)
	fx_list = keep
	queue_redraw()


func _draw() -> void:
	# screen shake (root transform would fight stretch; offset draw origin)
	var shake := Vector2.ZERO
	if now - shake_t < 0.18:
		var k := 1.0 - (now - shake_t) / 0.18
		shake = Vector2(randf_range(-1, 1), randf_range(-1, 1)) * shake_amp * k
	draw_set_transform(shake, 0.0, Vector2.ONE)
	# background
	draw_rect(Rect2(0, 0, 540, 960), COL_BG)
	# lane
	draw_rect(Rect2(LANE_X - LANE_W / 2, 0, LANE_W, Y_HIT + 40), COL_LANE)
	# beat pulse line at judgment
	var pulse := 0.5 + 0.5 * sin(song_time * TAU * 2.0)
	draw_circle(Vector2(LANE_X, Y_HIT), HIT_RING_R + 6.0 * pulse,
		Color(1, 1, 1, 0.10))
	draw_arc(Vector2(LANE_X, Y_HIT), HIT_RING_R, 0, TAU, 48, COL_LINE, 5.0)
	# notes
	if engine != null:
		_draw_notes()
	# drum pads
	_draw_pad(Rect2(0, 700, 270, 260), COL_PAD_L, COL_DON, "don", "DON")
	_draw_pad(Rect2(270, 700, 270, 260), COL_PAD_R, COL_KA, "ka", "KA")
	# fx
	_draw_fx()


func _draw_notes() -> void:
	var notes: Array = engine.chart.notes
	for i in range(engine._head, notes.size()):
		var n: Dictionary = notes[i]
		if engine._note_state[i] != 0:
			continue
		var t := float(n["t"])
		if not note_visible(t, song_time):
			continue
		var y := note_y(t, song_time)
		var ntype := str(n["type"])
		match ntype:
			"don":
				_draw_note_disc(Vector2(LANE_X, y), 34.0, COL_DON, false)
			"ka":
				_draw_note_ring(Vector2(LANE_X, y), 34.0, COL_KA)
			"big_don":
				_draw_note_disc(Vector2(LANE_X, y), 48.0, COL_DON, true)
			"big_ka":
				_draw_note_ring(Vector2(LANE_X, y), 48.0, COL_KA)
			"roll":
				_draw_roll(n, y)


func _draw_note_disc(pos: Vector2, r: float, col: Color, big: bool) -> void:
	# glow (pre-baked look: two alpha discs)
	draw_circle(pos, r + 8.0, Color(col.r, col.g, col.b, 0.25))
	draw_circle(pos, r, col)
	draw_circle(pos, r * 0.45, Color(1, 1, 1, 0.9))
	if big:
		draw_arc(pos, r + 5.0, 0, TAU, 40, COL_BIG, 5.0)


func _draw_note_ring(pos: Vector2, r: float, col: Color) -> void:
	draw_circle(pos, r + 8.0, Color(col.r, col.g, col.b, 0.22))
	draw_arc(pos, r, 0, TAU, 40, col, 12.0)
	draw_circle(pos, r * 0.3, Color(1, 1, 1, 0.85))


func _draw_roll(n: Dictionary, y_head: float) -> void:
	var t := float(n["t"])
	var dur := float(n["dur"])
	var y_tail := note_y(t + dur, song_time)
	var w := 90.0
	var rect := Rect2(LANE_X - w / 2, min(y_head, y_tail), w, absf(y_tail - y_head))
	draw_rect(rect, Color(COL_ROLL.r, COL_ROLL.g, COL_ROLL.b, 0.35))
	draw_rect(Rect2(LANE_X - w / 2, y_head - 8, w, 16), COL_ROLL)
	# remaining hits pips
	var left: int = engine._roll_hits_left[engine.chart.notes.find(n)]
	var total := int(n["hits"])
	for i in total:
		var px := LANE_X - w / 2 + 12.0 + i * float(w - 24.0) / maxf(1.0, float(total - 1))
		var c := Color(1, 1, 1, 0.9) if i < total - left else Color(1, 1, 1, 0.25)
		draw_circle(Vector2(px, y_head), 5.0, c)


func _draw_pad(rect: Rect2, bg: Color, accent: Color, side: String, label: String) -> void:
	draw_rect(rect, bg)
	var flashing: bool = now - pad_flash[side] < 0.12
	var center := Vector2(rect.get_center().x, rect.get_center().y + 10)
	var r := 95.0
	if flashing:
		draw_circle(center, r + 14.0, Color(accent.r, accent.g, accent.b, 0.5))
		draw_circle(center, r, Color(1, 1, 1, 0.85))
	else:
		draw_circle(center, r, Color(accent.r, accent.g, accent.b, 0.30))
		draw_arc(center, r, 0, TAU, 48, accent, 6.0)
	draw_string(ThemeDB.fallback_font, Vector2(center.x - 30, center.y + 12),
		label, HORIZONTAL_ALIGNMENT_LEFT, -1, 40,
		Color(1, 1, 1, 0.9) if flashing else Color(accent.r, accent.g, accent.b, 0.95))


func _draw_fx() -> void:
	for f in fx_list:
		var k: float = (now - f["t0"]) / f["dur"]  # 0..1
		match f["kind"]:
			"ring":
				var r: float = HIT_RING_R * (0.6 + 1.2 * k)
				draw_arc(Vector2(f["x"], f["y"]), r, 0, TAU, 40,
					Color(f["color"].r, f["color"].g, f["color"].b, 1.0 - k), 6.0)
			"text":
				var alpha: float = 1.0 - k * k
				var y: float = f["y"] - 30.0 * k
				draw_string(ThemeDB.fallback_font, Vector2(f["x"] - 70, y),
					f["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, 34,
					Color(f["color"].r, f["color"].g, f["color"].b, alpha))
			"padring":
				var pr: float = 60.0 + 55.0 * k
				draw_arc(Vector2(f["x"], f["y"]), pr, 0, TAU, 40,
					Color(f["color"].r, f["color"].g, f["color"].b, 0.8 * (1.0 - k)), 5.0)