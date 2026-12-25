## Chart data model. Pure RefCounted, no nodes.
## A chart = one song x one difficulty. Times are seconds (float).
class_name ChartData
extends RefCounted

const TYPE_DON := "don"
const TYPE_KA := "ka"
const TYPE_BIG_DON := "big_don"
const TYPE_BIG_KA := "big_ka"
const TYPE_ROLL := "roll"

var song_id: String = ""
var difficulty: String = "easy"
var bpm: float = 120.0
var audio_path: String = ""
var offset_ms: float = 0.0
var duration_s: float = 0.0
## Sorted by t. Each note: {"t": float, "type": String, "dur": float, "hits": int}
var notes: Array = []


static func is_valid_type(t: String) -> bool:
	return t == TYPE_DON or t == TYPE_KA or t == TYPE_BIG_DON \
		or t == TYPE_BIG_KA or t == TYPE_ROLL


static func note_base_points(n: Dictionary) -> int:
	## Max score a single note can yield (perfect, full big bonus).
	match n.get("type", ""):
		TYPE_DON, TYPE_KA:
			return 300
		TYPE_BIG_DON, TYPE_BIG_KA:
			return 600
		TYPE_ROLL:
			return 100 * int(n.get("hits", 0))
	return 0


func max_score() -> int:
	var total := 0
	for n in notes:
		total += note_base_points(n)
	return total


func note_count() -> int:
	return notes.size()