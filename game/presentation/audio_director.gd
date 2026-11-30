class_name AudioDirector
extends Node
## Music crossfades, pooled SFX, and a voice queue that ducks the music.

const SFX_DIR := "res://assets/audio/sfx/"
const VOICE_DIR := "res://assets/audio/voice/"
const MUSIC_DIR := "res://assets/audio/music/"

var _music_a: AudioStreamPlayer
var _music_b: AudioStreamPlayer
var _music_current := ""
var _voice: AudioStreamPlayer
var _voice_queue: Array[String] = []
var _pool: Array[AudioStreamPlayer] = []
var _cache := {}


func _ready() -> void:
	_ensure_bus("Music")
	_ensure_bus("SFX")
	_ensure_bus("Voice")
	_music_a = _make_player("Music")
	_music_b = _make_player("Music")
	_music_a.process_mode = Node.PROCESS_MODE_ALWAYS
	_music_b.process_mode = Node.PROCESS_MODE_ALWAYS
	_voice = _make_player("Voice")
	_voice.finished.connect(_next_voice)
	for i in 16:
		_pool.append(_make_player("SFX"))
	GameSettings.apply()


func _ensure_bus(name: String) -> void:
	if AudioServer.get_bus_index(name) >= 0:
		return
	AudioServer.add_bus()
	var idx := AudioServer.bus_count - 1
	AudioServer.set_bus_name(idx, name)
	AudioServer.set_bus_send(idx, "Master")
	if name == "Music":
		var comp := AudioEffectCompressor.new()
		comp.sidechain = "Voice"
		comp.threshold = -24.0
		comp.ratio = 4.0
		comp.release_ms = 400.0
		AudioServer.add_bus_effect(idx, comp)


func _make_player(bus: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = bus
	add_child(p)
	return p


func _load(path: String) -> AudioStream:
	if not _cache.has(path):
		_cache[path] = load(path) if ResourceLoader.exists(path) else null
	return _cache[path]


func sfx(name: String, volume_db := 0.0, pitch_jitter := 0.04) -> void:
	var s := _load(SFX_DIR + name + ".wav")
	if s == null:
		return
	for p in _pool:
		if not p.playing:
			p.stream = s
			p.volume_db = volume_db
			p.pitch_scale = 1.0 + randf_range(-pitch_jitter, pitch_jitter)
			p.play()
			return
	_pool[0].stop()
	_pool[0].stream = s
	_pool[0].play()


## Queue a voice line. `interrupt` clears anything pending.
func voice(name: String, interrupt := false) -> void:
	if interrupt:
		_voice_queue.clear()
		_voice.stop()
	_voice_queue.append(name)
	if not _voice.playing:
		_next_voice()


func _next_voice() -> void:
	while not _voice_queue.is_empty():
		var s := _load(VOICE_DIR + _voice_queue.pop_front() + ".wav")
		if s != null:
			_voice.stream = s
			_voice.play()
			return


func music(name: String, fade := 1.5) -> void:
	if name == _music_current:
		return
	_music_current = name
	var incoming := _music_b if _music_a.playing else _music_a
	var outgoing := _music_a if incoming == _music_b else _music_b
	if outgoing.playing:
		var t := create_tween()
		t.tween_property(outgoing, "volume_db", -60.0, fade)
		t.tween_callback(outgoing.stop)
	if name == "":
		return
	var s := _load(MUSIC_DIR + name + ".ogg")
	if s == null:
		return
	if s is AudioStreamOggVorbis:
		(s as AudioStreamOggVorbis).loop = true
	incoming.stream = s
	incoming.volume_db = -60.0
	incoming.play()
	var t2 := create_tween()
	t2.tween_property(incoming, "volume_db", 0.0, fade)
