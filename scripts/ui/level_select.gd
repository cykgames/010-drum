## Level select: 20 songs x 4 difficulties = 80 levels, grouped by chapter.
extends Node

const MANIFEST_PATH := "res://charts/index.json"
const DIFF_LABEL := {"easy": "E", "normal": "N", "hard": "H", "oni": "O"}
const DIFF_COL := {"easy": Color("7cff6b"), "normal": Color("3ec8ff"),
	"hard": Color("ffd23e"), "oni": Color("ff4d6a")}


func _ready() -> void:
	var bg := ColorRect.new()
	bg.color = Color("23243f")
	bg.size = Vector2(540, 960)
	add_child(bg)

	var title := Label.new()
	title.text = "SONGS"
	title.position = Vector2(0, 16)
	title.size = Vector2(460, 60)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 44)
	add_child(title)

	var back := Button.new()
	back.text = "<"
	back.position = Vector2(12, 16)
	back.size = Vector2(70, 60)
	back.add_theme_font_size_override("font_size", 36)
	back.pressed.connect(func() -> void:
		get_tree().change_scene_to_file("res://scenes/main_menu.tscn"))
	add_child(back)

	var scroll := ScrollContainer.new()
	scroll.position = Vector2(0, 90)
	scroll.size = Vector2(540, 870)
	add_child(scroll)
	var list := VBoxContainer.new()
	list.custom_minimum_size = Vector2(540, 0)
	scroll.add_child(list)

	var manifest := _load_manifest()
	var levels: Array = manifest.get("levels", [])
	# group by song
	var songs := {}
	var song_order := []
	for lv in levels:
		var sid := str(lv["song"])
		if not songs.has(sid):
			songs[sid] = []
			song_order.append(sid)
		songs[sid].append(lv)
	for sid in song_order:
		_build_song_row(list, sid, songs[sid])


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


func _build_song_row(parent: Node, song_id: String, levels: Array) -> void:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(520, 0)
	parent.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	panel.add_child(box)

	var name_lbl := Label.new()
	name_lbl.text = song_id.replace("_", " ").capitalize()
	name_lbl.add_theme_font_size_override("font_size", 28)
	name_lbl.add_theme_color_override("font_color", Color("ffd23e"))
	box.add_child(name_lbl)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	box.add_child(row)
	# sort by difficulty order
	var order := {"easy": 0, "normal": 1, "hard": 2, "oni": 3}
	levels.sort_custom(func(a, b): return order[a["difficulty"]] < order[b["difficulty"]])
	for lv in levels:
		var id := int(lv["id"])
		var diff := str(lv["difficulty"])
		var unlocked := SaveManager.unlock.is_unlocked(id)
		var stars := int(SaveManager.unlock.progress.get(str(id), {}).get("stars", 0))
		var b := Button.new()
		b.custom_minimum_size = Vector2(118, 96)
		b.add_theme_font_size_override("font_size", 26)
		if not unlocked:
			b.text = "🔒"
			b.disabled = true
			b.modulate = Color(1, 1, 1, 0.35)
		else:
			var star_txt := ""
			for i in range(3):
				star_txt += "★" if i < stars else "☆"
			b.text = "%s\n%s" % [DIFF_LABEL[diff], star_txt]
			b.add_theme_color_override("font_color", DIFF_COL[diff])
			b.tooltip_text = "Level %d · %s" % [id, diff.capitalize()]
			b.pressed.connect(func() -> void:
				SaveManager.next_level = id
				get_tree().change_scene_to_file("res://scenes/game.tscn"))
		row.add_child(b)