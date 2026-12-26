## Game controller: owns music, engine, view, HUD. Drives everything from
## the audio clock. Builds its child nodes in code (minimal .tscn).
extends Node

const MANIFEST_PATH := "res://charts/index.json"

var level_id := 1
var chart: ChartData
var engine: JudgmentEngine
var music: MusicPlayer
var view: HighwayView
var input_node: DrumInput

var paused := false
var ended := false

# HUD
var score_label: Label
var combo_label: Label
var gauge_bar: ColorRect
var gauge_bg: ColorRect
var pause_btn: Button
var pause_overlay: ColorRect
var _last_score := -1
var _last_combo := -1


func _ready() -> void:
	level_id = SaveManager.next_level
	_ready_after_args()


func _ready_after_args() -> void:
	music = MusicPlayer.new()
	add_child(music)
	view = HighwayView.new()
	add_child(view)
	input_node = DrumInput.new()
	input_node.hit.connect(_on_hit)
	add_child(input_node)
	_build_hud()
	var manifest := _load_manifest()
	if manifest.is_empty():
		_go_menu()
		return
	var entry := _level_entry(manifest, level_id)
	if entry.is_empty():
		_go_menu()
		return
	chart = ChartLoader.load_chart(str(entry["chart"]))
	if chart == null:
		_go_menu()
		return
	engine = JudgmentEngine.new()
	engine.setup(chart, SaveManager.get_big_note_single_tap())
	var w: Dictionary = SaveManager.get_judgment_windows_ms()
	engine.configure_windows(w["perfect"] / 1000.0, w["great"] / 1000.0,
		w["good"] / 1000.0)
	view.engine = engine
	if not music.play_music(str(entry["audio"])):
		_go_menu()
		return
	engine.start()
	input_node.enabled = true


func _load_manifest() -> Dictionary:
	if not FileAccess.file_exists(MANIFEST_PATH):
		return {}
	var f := FileAccess.open(MANIFEST_PATH, FileAccess.READ)
	if f == null:
		return {}
	var json := JSON.new()
	var d := {}
	if json.parse(f.get_as_text()) == OK and typeof(json.data) == TYPE_DICTIONARY:
		d = json.data
	f.close()
	return d


func _level_entry(manifest: Dictionary, id: int) -> Dictionary:
	for lv in manifest.get("levels", []):
		if int(lv["id"]) == id:
			return lv
	return {}


func _build_hud() -> void:
	score_label = Label.new()
	score_label.position = Vector2(20, 16)
	score_label.add_theme_font_size_override("font_size", 34)
	score_label.text = "0"
	add_child(score_label)

	combo_label = Label.new()
	combo_label.position = Vector2(170, 60)
	combo_label.size = Vector2(200, 60)
	combo_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	combo_label.add_theme_font_size_override("font_size", 44)
	combo_label.modulate = Color(1, 1, 1, 0)
	add_child(combo_label)

	gauge_bg = ColorRect.new()
	gauge_bg.position = Vector2(360, 24)
	gauge_bg.size = Vector2(120, 18)
	gauge_bg.color = Color(0, 0, 0, 0.4)
	add_child(gauge_bg)
	gauge_bar = ColorRect.new()
	gauge_bar.position = Vector2(360, 24)
	gauge_bar.size = Vector2(120, 18)
	gauge_bar.color = Color("7cff6b")
	add_child(gauge_bar)

	pause_btn = Button.new()
	pause_btn.position = Vector2(450, 12)
	pause_btn.size = Vector2(76, 76)
	pause_btn.text = "II"
	pause_btn.add_theme_font_size_override("font_size", 30)
	pause_btn.pressed.connect(_toggle_pause)
	add_child(pause_btn)

	pause_overlay = ColorRect.new()
	pause_overlay.position = Vector2.ZERO
	pause_overlay.size = Vector2(540, 960)
	pause_overlay.color = Color(0, 0, 0, 0.6)
	pause_overlay.visible = false
	add_child(pause_overlay)
	_build_pause_buttons()


func _build_pause_buttons() -> void:
	var resume := _big_button("RESUME", Color("ff6b57"))
	resume.pressed.connect(_toggle_pause)
	pause_overlay.add_child(resume)
	var restart := _big_button("RESTART", Color("2ec4b6"))
	restart.pressed.connect(_restart)
	pause_overlay.add_child(restart)
	var quit := _big_button("QUIT", Color("5a6288"))
	quit.pressed.connect(_go_menu)
	pause_overlay.add_child(quit)
	# stack vertically
	var y := 380.0
	for c in pause_overlay.get_children():
		if c is Button:
			c.position = Vector2(70, y)
			y += 140.0


func _big_button(text: String, col: Color) -> Button:
	var b := Button.new()
	b.size = Vector2(400, 112)
	b.text = text
	b.add_theme_font_size_override("font_size", 40)
	b.add_theme_stylebox_override("normal", _flat_style(col))
	b.add_theme_stylebox_override("pressed", _flat_style(col.darkened(0.25)))
	b.add_theme_stylebox_override("hover", _flat_style(col.lightened(0.1)))
	return b


func _flat_style(col: Color) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = col
	s.corner_radius_top_left = 24
	s.corner_radius_top_right = 24
	s.corner_radius_bottom_left = 24
	s.corner_radius_bottom_right = 24
	return s


func _process(_delta: float) -> void:
	if ended or paused or engine == null:
		return
	var st := music.position() + chart.offset_ms / 1000.0
	view.song_time = st
	engine.update(st)
	_drain_events(st)
	_update_hud()
	if st >= chart.duration_s or (not music.playing and st > 1.0):
		_end_song()


func _drain_events(_st: float) -> void:
	for ev in engine.events:
		match ev["kind"]:
			"hit":
				var grade: int = ev["grade"]
				view.hit_fx(grade, ev["side"], ev["big"])
				music.play_sfx("res://assets/audio/sfx/hit_%s.wav" % ev["side"],
					0.0 if grade == JudgmentEngine.GRADE_PERFECT else -6.0)
			"miss":
				view.miss_fx()
				music.play_sfx("res://assets/audio/sfx/miss.wav", -8.0)
			"roll_hit":
				view.roll_fx(ev["side"])
				music.play_sfx("res://assets/audio/sfx/hit_%s.wav" % ev["side"], -10.0)
	engine.events.clear()


func _update_hud() -> void:
	if engine.score != _last_score:
		_last_score = engine.score
		score_label.text = str(engine.score)
	if engine.combo != _last_combo:
		_last_combo = engine.combo
		if engine.combo >= 2:
			combo_label.text = "%d COMBO" % engine.combo
			combo_label.modulate = Color(1, 1, 1, 0.9)
		else:
			combo_label.modulate = Color(1, 1, 1, 0)
	var g := engine.gauge
	gauge_bar.size = Vector2(120 * g, 18)
	gauge_bar.color = Color("7cff6b") if g >= JudgmentEngine.GAUGE_CLEAR else Color("ff4d6a")


func _on_hit(side: String) -> void:
	if paused or ended or engine == null:
		return
	# pad feedback on EVERY tap, even whiffs
	view.pad_tap_fx(side)
	var st := music.position() + chart.offset_ms / 1000.0
	var grade := engine.hit(side, st)
	if grade == -2:
		pass  # roll fx handled via events drain
	elif grade >= 0:
		pass  # fx via events drain
	engine.update(st)
	_drain_events(st)
	_update_hud()


func _toggle_pause() -> void:
	if ended:
		return
	paused = not paused
	pause_overlay.visible = paused
	input_node.enabled = not paused
	if paused:
		music.pause_music()
	else:
		music.resume_music()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and not paused and not ended:
		_toggle_pause()


func _restart() -> void:
	paused = false
	pause_overlay.visible = false
	get_tree().reload_current_scene()


func _go_menu() -> void:
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")


func _end_song() -> void:
	ended = true
	input_node.enabled = false
	engine.finish()
	var stars := engine.stars()
	var fc: bool = engine.counts[JudgmentEngine.GRADE_MISS] == 0
	SaveManager.record_result(level_id, stars, engine.score, engine.max_combo, fc)
	music.play_sfx("res://assets/audio/sfx/clear.wav", 0.0) if stars > 0 \
		else music.play_sfx("res://assets/audio/sfx/miss.wav", 0.0)
	var result := {
		"level_id": level_id,
		"stars": stars,
		"score": engine.score,
		"rank": engine.rank(),
		"max_combo": engine.max_combo,
		"counts": engine.counts.duplicate(),
		"accuracy": engine.accuracy(),
		"cleared": engine.is_cleared(),
		"song": chart.song_id,
		"difficulty": chart.difficulty,
	}
	get_tree().change_scene_to_file("res://scenes/results.tscn")
	# pass result via autoload (read by results screen)
	SaveManager.last_result = result