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
## Microphone device (AudioServer.input_device); empty = the system default.
var mic_device: String = ""
## Per-player voice volume by display name (0 = muted), remembered between
## sessions; players not listed are at 1.
var player_volumes: Dictionary = {}
var fullscreen: bool = false
## Graphics preset: "low" (no volumetric fog, SSAO, dust; small shadows),
## "medium" or "high". Read by Diorama and the views when a house is built.
var quality: String = "medium"
## Renderer for the next start: "forward_plus" (full look) or "mobile" (weak
## laptops, Steam Deck: no volumetric fog). Written to user://override.cfg,
## which project.godot names as its settings override.
var renderer: String = "forward_plus"
const OVERRIDE_PATH: String = "user://override.cfg"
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
	mic_device = cfg.get_value("audio", "mic_device", mic_device)
	player_volumes = cfg.get_value("audio", "player_volumes", player_volumes)
	fullscreen = cfg.get_value("video", "fullscreen", fullscreen)
	quality = cfg.get_value("video", "quality", quality)
	renderer = cfg.get_value("video", "renderer", renderer)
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
	cfg.set_value("audio", "mic_device", mic_device)
	cfg.set_value("audio", "player_volumes", player_volumes)
	cfg.set_value("video", "fullscreen", fullscreen)
	cfg.set_value("video", "quality", quality)
	cfg.set_value("video", "renderer", renderer)
	_write_renderer()
	cfg.set_value("video", "tilt_shift", tilt_shift)
	cfg.set_value("video", "film_grain", film_grain)
	cfg.set_value("video", "camera_shake", camera_shake)
	cfg.set_value("video", "camera_flashes", camera_flashes)
	cfg.set_value("general", "locale", locale)
	var err: Error = cfg.save(SETTINGS_PATH)
	if err != OK:
		push_error("Cannot write settings: %s" % error_string(err))


## How loud one player's voice is for us (their slider in the pause menu).
func player_voice_gain(player_name: String) -> float:
	return float(player_volumes.get(player_name, 1.0))


func apply() -> void:
	AudioBus.set_bus_volume(&"Master", master_volume)
	AudioBus.set_bus_volume(&"Voice", voice_volume)
	AudioBus.set_bus_volume(&"SFX", sfx_volume)
	AudioBus.set_bus_volume(&"Music", music_volume)
	var mic: String = mic_device if not mic_device.is_empty() else "Default"
	if DisplayServer.get_name() != "headless" and AudioServer.get_input_device_list().has(mic):
		AudioServer.input_device = mic
	_apply_language(locale if not locale.is_empty() else OS.get_locale_language())
	if DisplayServer.get_name() != "headless":
		var mode: DisplayServer.WindowMode = DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED
		DisplayServer.window_set_mode(mode)
		var shadow_size: int = 1024 if quality == "low" else (4096 if quality == "high" else 2048)
		RenderingServer.directional_shadow_atlas_set_size(shadow_size, quality != "low")
		var vp: Viewport = get_viewport()
		vp.positional_shadow_atlas_size = shadow_size * 2
		vp.msaa_3d = Viewport.MSAA_DISABLED if quality == "low" else Viewport.MSAA_2X
	EventBus.settings_changed.emit()


## The renderer takes effect on the next start (Godot reads it before any scene).
func _write_renderer() -> void:
	var o := ConfigFile.new()
	o.set_value("rendering", "renderer/rendering_method", renderer)
	o.save(OVERRIDE_PATH)


## The renderer this run started with.
func current_renderer() -> String:
	return RenderingServer.get_current_rendering_method()


## The Russian strings are the message ids, so Russian = no translation at all.
## Godot falls back to the fallback locale (en) for any other language, so the
## English table is only loaded while English is picked; otherwise a Russian
## player would get every string that has an English line in English.
func _apply_language(lang: String) -> void:
	var en: Translation = load("res://locale/en.po")
	if lang == "ru":
		TranslationServer.remove_translation(en)
	else:
		TranslationServer.add_translation(en)
	TranslationServer.set_locale(lang)
