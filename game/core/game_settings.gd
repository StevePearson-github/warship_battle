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
var safe_mode_notice := false   ## set when we fell back from Ultra after an unclean exit

const RUNNING_FLAG := "user://ultra_running.flag"

## Everything a quality level changes, in one place. Keys:
##   scale      main-viewport render scale (FSR upscales when < 1)
##   shadow     directional/positional shadow map size
##   ocean_sub  ocean mesh subdivisions in the strike cut-away
##   fx         particle density multiplier (strike effects, dust)
##   msaa       Viewport.MSAA_* for the 3D viewports
##   ssr_steps  screen-space reflection steps (0 = off)
const PROFILES := {
	Quality.LOW:    {"scale": 0.67, "shadow": 1024, "ocean_sub": 120, "fx": 0.5,  "msaa": 0, "ssr_steps": 0},
	Quality.MEDIUM: {"scale": 0.80, "shadow": 2048, "ocean_sub": 200, "fx": 0.75, "msaa": 0, "ssr_steps": 0},
	Quality.HIGH:   {"scale": 0.88, "shadow": 2048, "ocean_sub": 300, "fx": 1.0,  "msaa": 1, "ssr_steps": 48},
	Quality.ULTRA:  {"scale": 1.0,  "shadow": 4096, "ocean_sub": 450, "fx": 1.5,  "msaa": 2, "ssr_steps": 96},
}


static func profile(q: int) -> Dictionary:
	return PROFILES[clampi(q, Quality.LOW, Quality.ULTRA)]


## Particle count scaled by the current quality (never below 1).
func fx_count(base: int) -> int:
	return maxi(1, roundi(base * profile(quality).fx))


## Weak GPUs (integrated, software) get Low, mobile gets Medium, others High.
## Ultra is never chosen automatically.
static func default_quality() -> int:
	if OS.has_feature("mobile"):
		return Quality.MEDIUM
	if DisplayServer.get_name() == "headless":
		return Quality.HIGH
	var name := RenderingServer.get_video_adapter_name().to_lower()
	if name.contains("llvmpipe") or name.contains("swiftshader") or name.contains("basic render"):
		return Quality.LOW
	if RenderingServer.get_video_adapter_type() == RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU:
		return Quality.MEDIUM
	return Quality.HIGH


func _ready() -> void:
	_check_unclean_ultra()
	load_settings()
	apply()
	# A window-mode change requested before the window is fully shown can be
	# ignored (seen on multi-monitor Windows), so repeat it once things settle.
	apply_window_mode.call_deferred()
	get_tree().create_timer(0.5).timeout.connect(apply_window_mode)


func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK:
		quality = default_quality()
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
	quality = clampi(quality, Quality.LOW, Quality.ULTRA)
	if _ultra_crashed:
		quality = Quality.HIGH
		safe_mode_notice = true
		_ultra_crashed = false
		save_settings()


var _ultra_crashed := false


## Ultra drops a flag file while active and removes it on a clean exit. If the
## flag is still there at launch, the last session never exited cleanly (e.g. a
## GPU driver hang), so fall back to High instead of repeating it.
func _check_unclean_ultra() -> void:
	if FileAccess.file_exists(RUNNING_FLAG):
		_ultra_crashed = true
		DirAccess.remove_absolute(ProjectSettings.globalize_path(RUNNING_FLAG))


func _update_ultra_flag() -> void:
	var on := quality == Quality.ULTRA and DisplayServer.get_name() != "headless"
	var have := FileAccess.file_exists(RUNNING_FLAG)
	if on and not have:
		var f := FileAccess.open(RUNNING_FLAG, FileAccess.WRITE)
		if f:
			f.store_string("1")
	elif not on and have:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(RUNNING_FLAG))


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_EXIT_TREE:
		if FileAccess.file_exists(RUNNING_FLAG):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(RUNNING_FLAG))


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
	_update_ultra_flag()
	_apply_bus("Master", master_volume)
	_apply_bus("Music", music_volume)
	_apply_bus("SFX", sfx_volume)
	_apply_bus("Voice", voice_volume)
	changed.emit()


func _apply_bus(bus_name: String, v: float) -> void:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx >= 0:
		AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(v, 0.0001)))
