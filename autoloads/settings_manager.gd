extends Node
## Player settings in user://settings.cfg: audio volumes, window, language.

const SETTINGS_PATH: String = "user://settings.cfg"

var master_volume: float = 1.0
var sfx_volume: float = 1.0
var voice_volume: float = 1.0
## "open" (voice gate), "ptt" (hold push_to_talk) or "off".
var voice_mode: String = "open"
## Mic level (RMS) that opens the voice gate in open mode.
var mic_gate: float = 0.02
var fullscreen: bool = false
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
	voice_mode = cfg.get_value("audio", "voice_mode", voice_mode)
	mic_gate = cfg.get_value("audio", "mic_gate", mic_gate)
	fullscreen = cfg.get_value("video", "fullscreen", fullscreen)
	locale = cfg.get_value("general", "locale", locale)


func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "master", master_volume)
	cfg.set_value("audio", "sfx", sfx_volume)
	cfg.set_value("audio", "voice", voice_volume)
	cfg.set_value("audio", "voice_mode", voice_mode)
	cfg.set_value("audio", "mic_gate", mic_gate)
	cfg.set_value("video", "fullscreen", fullscreen)
	cfg.set_value("general", "locale", locale)
	var err: Error = cfg.save(SETTINGS_PATH)
	if err != OK:
		push_error("Cannot write settings: %s" % error_string(err))


func apply() -> void:
	AudioBus.set_bus_volume(&"Master", master_volume)
	AudioBus.set_bus_volume(&"Voice", voice_volume)
	AudioBus.set_bus_volume(&"SFX", sfx_volume)
	if not locale.is_empty():
		TranslationServer.set_locale(locale)
	if DisplayServer.get_name() != "headless":
		var mode: DisplayServer.WindowMode = DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED
		DisplayServer.window_set_mode(mode)
	EventBus.settings_changed.emit()
