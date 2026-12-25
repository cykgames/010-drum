## Results screen: stars, score, rank, counts, RETRY / NEXT / SONGS.
extends Node


func _ready() -> void:
	var r: Dictionary = SaveManager.last_result
	var bg := ColorRect.new()
	bg.color = Color("23243f")
	bg.size = Vector2(540, 960)
	add_child(bg)

	var cleared: bool = bool(r.get("cleared", false))
	var head := Label.new()
	head.text = "CLEAR!" if cleared else "FAILED"
	head.position = Vector2(0, 60)
	head.size = Vector2(540, 80)
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	head.add_theme_font_size_override("font_size", 64)
	head.add_theme_color_override("font_color",
		Color("7cff6b") if cleared else Color("ff4d6a"))
	add_child(head)

	# stars
	var stars := int(r.get("stars", 0))
	var star_row := Label.new()
	var star_txt := ""
	for i in range(3):
		star_txt += "★" if i < stars else "☆"
	star_row.text = star_txt
	star_row.position = Vector2(0, 160)
	star_row.size = Vector2(540, 90)
	star_row.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	star_row.add_theme_font_size_override("font_size", 72)
	star_row.add_theme_color_override("font_color", Color("ffd23e"))
	add_child(star_row)

	var score_lbl := Label.new()
	score_lbl.text = "SCORE  %d" % int(r.get("score", 0))
	score_lbl.position = Vector2(0, 280)
	score_lbl.size = Vector2(540, 50)
	score_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	score_lbl.add_theme_font_size_override("font_size", 40)
	add_child(score_lbl)

	var rank_lbl := Label.new()
	rank_lbl.text = "RANK %s   ·   MAX COMBO %d" % [str(r.get("rank", "-")),
		int(r.get("max_combo", 0))]
	rank_lbl.position = Vector2(0, 340)
	rank_lbl.size = Vector2(540, 44)
	rank_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rank_lbl.add_theme_font_size_override("font_size", 30)
	rank_lbl.add_theme_color_override("font_color", Color("3ec8ff"))
	add_child(rank_lbl)

	var counts: Dictionary = r.get("counts", {})
	var detail := "PERFECT %d    GREAT %d\nGOOD %d    MISS %d" % [
		int(counts.get("0", 0)), int(counts.get("1", 0)),
		int(counts.get("2", 0)), int(counts.get("3", 0))]
	var detail_lbl := Label.new()
	detail_lbl.text = detail
	detail_lbl.position = Vector2(0, 410)
	detail_lbl.size = Vector2(540, 90)
	detail_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	detail_lbl.add_theme_font_size_override("font_size", 28)
	add_child(detail_lbl)

	# buttons
	var retry := _button("RETRY", Color("ff6b57"))
	retry.position = Vector2(70, 560)
	retry.pressed.connect(_retry)
	add_child(retry)

	var next_id := int(r.get("level_id", 1)) + 1
	var can_next := next_id <= SaveManager.unlock.total_levels \
		and SaveManager.unlock.is_unlocked(next_id)
	var next_btn := _button("NEXT" if can_next else "SONGS", Color("2ec4b6"))
	next_btn.position = Vector2(70, 700)
	next_btn.pressed.connect(func() -> void:
		if can_next:
			SaveManager.next_level = next_id
			get_tree().change_scene_to_file("res://scenes/game.tscn")
		else:
			get_tree().change_scene_to_file("res://scenes/level_select.tscn"))
	add_child(next_btn)

	var songs := _button("SONGS", Color("5a6288"))
	songs.position = Vector2(70, 840)
	songs.size = Vector2(400, 90)
	songs.pressed.connect(func() -> void:
		get_tree().change_scene_to_file("res://scenes/level_select.tscn"))
	add_child(songs)


func _retry() -> void:
	get_tree().reload_current_scene()


func _button(text: String, col: Color) -> Button:
	var b := Button.new()
	b.size = Vector2(400, 112)
	b.text = text
	b.add_theme_font_size_override("font_size", 40)
	b.add_theme_stylebox_override("normal", _flat(col))
	b.add_theme_stylebox_override("pressed", _flat(col.darkened(0.25)))
	b.add_theme_stylebox_override("hover", _flat(col.lightened(0.1)))
	return b


func _flat(col: Color) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = col
	s.corner_radius_top_left = 24
	s.corner_radius_top_right = 24
	s.corner_radius_bottom_left = 24
	s.corner_radius_bottom_right = 24
	return s