extends Node
## Player settings in user://settings.cfg: audio volumes, window, language.

const SETTINGS_PATH: String = "user://settings.cfg"

var master_volume: float = 1.0
var sfx_volume: float = 1.0
var voice_volume: float = 1.0
var music_volume: float = 0.8
## "open" (voice gate), "ptt" (hold push_to_talk) or "off".
var voice_mode: String = "open"
## Mic level (RMS) that opens the voice gate in open mode.
var mic_gate: float = 0.02
var fullscreen: bool = false
## Graphics preset: "low" (no volumetric fog, SSAO, dust; small shadows),
## "medium" or "high". Read by Diorama and the views when a house is built.
var quality: String = "medium"
## Screen comfort switches (docs/roadmap.md: every screen effect can be
## turned off). Tilt-shift = miniature blur at the frame edges.
var tilt_shift: bool = true
var film_grain: bool = true
var camera_shake: bool = true
## Slow-mo, flashes and the catch close-up (phase 12).
var camera_flashes: bool = true
## Empty = follow the OS locale.
var locale: String = ""


func _ready() -> void:
	load_settings()
	apply()


func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) != OK:
		return
	master_volume = cfg.get_value("audio", "master", master_volume)
	sfx_volume = cfg.get_value("audio", "sfx", sfx_volume)
	voice_volume = cfg.get_value("audio", "voice", voice_volume)
	music_volume = cfg.get_value("audio", "music", music_volume)
	voice_mode = cfg.get_value("audio", "voice_mode", voice_mode)
	mic_gate = cfg.get_value("audio", "mic_gate", mic_gate)
	fullscreen = cfg.get_value("video", "fullscreen", fullscreen)
	quality = cfg.get_value("video", "quality", quality)
	tilt_shift = cfg.get_value("video", "tilt_shift", tilt_shift)
	film_grain = cfg.get_value("video", "film_grain", film_grain)
	camera_shake = cfg.get_value("video", "camera_shake", camera_shake)
	camera_flashes = cfg.get_value("video", "camera_flashes", camera_flashes)
	locale = cfg.get_value("general", "locale", locale)


func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "master", master_volume)
	cfg.set_value("audio", "sfx", sfx_volume)
	cfg.set_value("audio", "voice", voice_volume)
	cfg.set_value("audio", "music", music_volume)
	cfg.set_value("audio", "voice_mode", voice_mode)
	cfg.set_value("audio", "mic_gate", mic_gate)
	cfg.set_value("video", "fullscreen", fullscreen)
	cfg.set_value("video", "quality", quality)
	cfg.set_value("video", "tilt_shift", tilt_shift)
	cfg.set_value("video", "film_grain", film_grain)
	cfg.set_value("video", "camera_shake", camera_shake)
	cfg.set_value("video", "camera_flashes", camera_flashes)
	cfg.set_value("general", "locale", locale)
	var err: Error = cfg.save(SETTINGS_PATH)
	if err != OK:
		push_error("Cannot write settings: %s" % error_string(err))


func apply() -> void:
	AudioBus.set_bus_volume(&"Master", master_volume)
	AudioBus.set_bus_volume(&"Voice", voice_volume)
	AudioBus.set_bus_volume(&"SFX", sfx_volume)
	AudioBus.set_bus_volume(&"Music", music_volume)
	TranslationServer.set_locale(locale if not locale.is_empty() else OS.get_locale_language())
	if DisplayServer.get_name() != "headless":
		var mode: DisplayServer.WindowMode = DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED
		DisplayServer.window_set_mode(mode)
		var shadow_size: int = 1024 if quality == "low" else (4096 if quality == "high" else 2048)
		RenderingServer.directional_shadow_atlas_set_size(shadow_size, quality != "low")
		var vp: Viewport = get_viewport()
		vp.positional_shadow_atlas_size = shadow_size * 2
		vp.msaa_3d = Viewport.MSAA_DISABLED if quality == "low" else Viewport.MSAA_2X
	EventBus.settings_changed.emit()
