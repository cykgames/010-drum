## Autoload: settings + progress persistence (user://).
extends Node

const SETTINGS_PATH := "user://settings.cfg"
const PROGRESS_PATH := "user://progress.json"

var settings: ConfigFile = ConfigFile.new()
var unlock: UnlockManager = UnlockManager.new()
## Transient: result of the most recent play (read by results screen).
var last_result := {}
## Transient: level id chosen from menu (read by game controller).
var next_level := 1


func _ready() -> void:
	settings.load(SETTINGS_PATH)
	load_progress()


func save_settings() -> void:
	settings.save(SETTINGS_PATH)


func get_audio_offset_ms() -> float:
	return float(settings.get_value("audio", "offset_ms", 0.0))


func set_audio_offset_ms(v: float) -> void:
	settings.set_value("audio", "offset_ms", v)
	save_settings()


func get_big_note_single_tap() -> bool:
	return bool(settings.get_value("gameplay", "big_note_single_tap", true))


func set_big_note_single_tap(v: bool) -> void:
	settings.set_value("gameplay", "big_note_single_tap", v)
	save_settings()


## Judgment windows in milliseconds (perfect/great/good). Configurable at
## runtime; defaults match JudgmentEngine's shipped constants (45/90/135 ms,
## the forgiving mobile default). The design doc specified 30/65/110 ms,
## offered in-game as the "Taiko" preset. See README "Design vs implementation".
func get_judgment_windows_ms() -> Dictionary:
	return {
		"perfect": int(settings.get_value("gameplay", "window_perfect_ms", 45)),
		"great": int(settings.get_value("gameplay", "window_great_ms", 90)),
		"good": int(settings.get_value("gameplay", "window_good_ms", 135)),
	}


func set_judgment_windows_ms(perfect: int, great: int, good: int) -> void:
	settings.set_value("gameplay", "window_perfect_ms", perfect)
	settings.set_value("gameplay", "window_great_ms", great)
	settings.set_value("gameplay", "window_good_ms", good)
	save_settings()


func load_progress() -> void:
	unlock = UnlockManager.new()
	if not FileAccess.file_exists(PROGRESS_PATH):
		return
	var f := FileAccess.open(PROGRESS_PATH, FileAccess.READ)
	if f == null:
		return
	var json := JSON.new()
	if json.parse(f.get_as_text()) == OK and typeof(json.data) == TYPE_DICTIONARY:
		unlock = UnlockManager.from_dict(json.data)
	f.close()


func save_progress() -> void:
	var f := FileAccess.open(PROGRESS_PATH, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify(unlock.to_dict(), "\t"))
	f.close()


func record_result(level_id: int, stars: int, score: int, max_combo: int, fc: bool) -> void:
	if unlock.record_result(level_id, stars, score, max_combo, fc):
		save_progress()