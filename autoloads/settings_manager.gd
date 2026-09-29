extends Node
## Player settings in user://settings.cfg: audio volumes, window, language.

const SETTINGS_PATH: String = "user://settings.cfg"

var master_volume: float = 1.0
var sfx_volume: float = 1.0
var voice_volume: float = 1.0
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
	fullscreen = cfg.get_value("video", "fullscreen", fullscreen)
	locale = cfg.get_value("general", "locale", locale)


func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "master", master_volume)
	cfg.set_value("audio", "sfx", sfx_volume)
	cfg.set_value("audio", "voice", voice_volume)
	cfg.set_value("video", "fullscreen", fullscreen)
	cfg.set_value("general", "locale", locale)
	var err: Error = cfg.save(SETTINGS_PATH)
	if err != OK:
		push_error("Cannot write settings: %s" % error_string(err))


func apply() -> void:
	AudioBus.set_bus_volume(&"Master", master_volume)
	if not locale.is_empty():
		TranslationServer.set_locale(locale)
	if DisplayServer.get_name() != "headless":
		var mode: DisplayServer.WindowMode = DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED
		DisplayServer.window_set_mode(mode)
	EventBus.settings_changed.emit()
