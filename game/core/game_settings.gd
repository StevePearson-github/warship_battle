extends Node
## Autoload "GameSettings": persisted user preferences.

signal changed

const PATH := "user://settings.cfg"

enum Quality { LOW, MEDIUM, HIGH, ULTRA }

var player_name := "Admiral"
var quality := Quality.HIGH
var master_volume := 0.9
var music_volume := 0.6
var sfx_volume := 0.9
var voice_volume := 1.0
var cinematics := true          ## ocean cut-away on each shot
var ai_speed := 1.0             ## multiplier for AI-vs-AI pacing
var relay_url := "ws://127.0.0.1:8787"
var fullscreen := false


func _ready() -> void:
	load_settings()
	apply()
	# A window-mode change requested before the window is fully shown can be
	# ignored (seen on multi-monitor Windows), so repeat it once things settle.
	apply_window_mode.call_deferred()
	get_tree().create_timer(0.5).timeout.connect(apply_window_mode)


func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK:
		if OS.has_feature("mobile"):
			quality = Quality.MEDIUM
		return
	player_name = cfg.get_value("player", "name", player_name)
	quality = cfg.get_value("video", "quality", quality)
	fullscreen = cfg.get_value("video", "fullscreen", fullscreen)
	cinematics = cfg.get_value("game", "cinematics", cinematics)
	ai_speed = cfg.get_value("game", "ai_speed", ai_speed)
	master_volume = cfg.get_value("audio", "master", master_volume)
	music_volume = cfg.get_value("audio", "music", music_volume)
	sfx_volume = cfg.get_value("audio", "sfx", sfx_volume)
	voice_volume = cfg.get_value("audio", "voice", voice_volume)
	relay_url = cfg.get_value("net", "relay_url", relay_url)


func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("player", "name", player_name)
	cfg.set_value("video", "quality", quality)
	cfg.set_value("video", "fullscreen", fullscreen)
	cfg.set_value("game", "cinematics", cinematics)
	cfg.set_value("game", "ai_speed", ai_speed)
	cfg.set_value("audio", "master", master_volume)
	cfg.set_value("audio", "music", music_volume)
	cfg.set_value("audio", "sfx", sfx_volume)
	cfg.set_value("audio", "voice", voice_volume)
	cfg.set_value("net", "relay_url", relay_url)
	cfg.save(PATH)


## True if the window is really fullscreen right now (including macOS green-button fullscreen).
func window_is_fullscreen() -> bool:
	var m := DisplayServer.window_get_mode()
	return m == DisplayServer.WINDOW_MODE_FULLSCREEN or m == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN


func apply_window_mode() -> void:
	if DisplayServer.get_name() == "headless" or OS.has_feature("mobile"):
		return
	if fullscreen == window_is_fullscreen():
		return
	if fullscreen:
		# Make sure fullscreen lands on the monitor the window is on, not monitor 0.
		DisplayServer.window_set_current_screen(DisplayServer.window_get_current_screen())
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)


func apply() -> void:
	apply_window_mode()
	_apply_bus("Master", master_volume)
	_apply_bus("Music", music_volume)
	_apply_bus("SFX", sfx_volume)
	_apply_bus("Voice", voice_volume)
	changed.emit()


func _apply_bus(bus_name: String, v: float) -> void:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx >= 0:
		AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(v, 0.0001)))
