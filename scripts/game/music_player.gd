## Music + SFX playback. One AudioStreamPlayer for music (never 2D),
## pooled players for SFX. Audio clock = playback position + calibrated offset.
class_name MusicPlayer
extends Node

const SFX_POOL_SIZE := 6

var music: AudioStreamPlayer
var _sfx_pool: Array[AudioStreamPlayer] = []
var _sfx_idx := 0
var _stream_cache := {}


func _ready() -> void:
	music = AudioStreamPlayer.new()
	music.bus = &"Music"
	add_child(music)
	for i in SFX_POOL_SIZE:
		var p := AudioStreamPlayer.new()
		p.bus = &"SFX"
		add_child(p)
		_sfx_pool.append(p)


func load_stream(path: String) -> AudioStream:
	if _stream_cache.has(path):
		return _stream_cache[path]
	var stream: AudioStream = null
	if ResourceLoader.exists(path):
		stream = load(path)
	_stream_cache[path] = stream
	return stream


func play_music(path: String) -> bool:
	var stream := load_stream(path)
	if stream == null:
		return false
	music.stream = stream
	music.play()
	return true


func stop_music() -> void:
	music.stop()


func pause_music() -> void:
	music.stream_paused = true


func resume_music() -> void:
	music.stream_paused = false


## Raw playback position (seconds since play()).
func position() -> float:
	return music.get_playback_position()


func playing() -> bool:
	return music.playing and not music.stream_paused


func play_sfx(path: String, volume_db: float = 0.0) -> void:
	var stream := load_stream(path)
	if stream == null:
		return
	var p := _sfx_pool[_sfx_idx]
	_sfx_idx = (_sfx_idx + 1) % _sfx_pool.size()
	p.stream = stream
	p.volume_db = volume_db
	p.play()