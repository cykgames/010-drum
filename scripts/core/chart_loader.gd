## Chart JSON loader + validator. Pure static, headless-testable.
class_name ChartLoader
extends RefCounted

const VALID_DIFFICULTIES := ["easy", "normal", "hard", "oni"]


## Load a chart from a res:// or user:// JSON path.
## Returns ChartData or null on any error (missing file, bad schema).
static func load_chart(path: String) -> ChartData:
	if not FileAccess.file_exists(path):
		return null
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return null
	var text := f.get_as_text()
	f.close()
	var json := JSON.new()
	if json.parse(text) != OK:
		return null
	var data = json.data
	if typeof(data) != TYPE_DICTIONARY:
		return null
	return from_dict(data)


## Build ChartData from an already-parsed dict. Returns null if invalid.
static func from_dict(data: Dictionary) -> ChartData:
	if not data.has("notes") or typeof(data["notes"]) != TYPE_ARRAY:
		return null
	if not data.has("song_id") or typeof(data["song_id"]) != TYPE_STRING:
		return null
	if data.has("difficulty"):
		if typeof(data["difficulty"]) != TYPE_STRING:
			return null
		if not (data["difficulty"] in VALID_DIFFICULTIES):
			return null
	var c := ChartData.new()
	c.song_id = data["song_id"]
	if data.has("difficulty"):
		c.difficulty = data["difficulty"]
	c.bpm = float(data.get("bpm", 120.0))
	c.audio_path = str(data.get("audio", ""))
	c.offset_ms = float(data.get("offset_ms", 0.0))
	c.duration_s = float(data.get("duration_s", 0.0))
	var prev_t := -1.0
	for raw in data["notes"]:
		if typeof(raw) != TYPE_DICTIONARY:
			return null
		if not raw.has("t") or not raw.has("type"):
			return null
		var t := float(raw["t"])
		if t < 0.0:
			return null
		if t < prev_t:
			return null  # notes must be sorted by t
		prev_t = t
		var ntype := str(raw["type"])
		if not ChartData.is_valid_type(ntype):
			return null
		var n := {"t": t, "type": ntype}
		if ntype == ChartData.TYPE_ROLL:
			if not raw.has("dur") or not raw.has("hits"):
				return null
			var dur := float(raw["dur"])
			var hits := int(raw["hits"])
			if dur <= 0.0 or hits <= 0:
				return null
			n["dur"] = dur
			n["hits"] = hits
		c.notes.append(n)
	if c.duration_s <= 0.0 and not c.notes.is_empty():
		var last: Dictionary = c.notes[c.notes.size() - 1]
		c.duration_s = float(last["t"]) + 2.0
	return c