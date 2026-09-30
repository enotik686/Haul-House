class_name SettingsPanel
extends ColorRect
## The settings screen as a full-screen overlay (main menu and pause menu):
## volumes, voice mode, window, graphics quality, screen effect switches,
## language. Every change goes straight to SettingsManager, applied and saved.
## Keeps working while the tree is paused. `closed` fires on "Готово" / Esc.

signal closed

const LOCALES: PackedStringArray = ["", "ru", "en"]
const RENDERERS: PackedStringArray = ["forward_plus", "mobile"]
const QUALITIES: PackedStringArray = ["low", "medium", "high"]
const VOICE_MODES: PackedStringArray = ["open", "ptt", "off"]

var _first: Control
## Other players in the session (set by the HUD): a volume slider each.
var crew_names: PackedStringArray = PackedStringArray()
var _crew_box: VBoxContainer
var _mic_meter: ProgressBar
var _mic_test: Button


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	color = Color(0.02, 0.035, 0.08, 0.86)
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = 520
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.035, 0.05, 0.11, 0.95)
	sb.border_color = Color(0.15, 0.19, 0.31)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(12)
	sb.set_content_margin_all(18)
	panel.add_theme_stylebox_override(&"panel", sb)
	center.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override(&"separation", 10)
	panel.add_child(col)
	var title := Label.new()
	title.text = tr("Настройки")
	title.add_theme_font_size_override(&"font_size", 32)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(title)
	var s: Node = SettingsManager

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override(&"h_separation", 16)
	grid.add_theme_constant_override(&"v_separation", 8)
	col.add_child(grid)
	_first = _slider(grid, tr("Общая громкость"), s.master_volume, func(v: float) -> void: s.master_volume = v)
	_slider(grid, tr("Звуки"), s.sfx_volume, func(v: float) -> void: s.sfx_volume = v)
	_slider(grid, tr("Музыка"), s.music_volume, func(v: float) -> void: s.music_volume = v)
	_slider(grid, tr("Голоса"), s.voice_volume, func(v: float) -> void: s.voice_volume = v)
	_choice(grid, tr("Голосовой чат"), [tr("Открытый микрофон"), tr("Нажми и говори (V)"), tr("Выключен")],
		VOICE_MODES.find(s.voice_mode), func(i: int) -> void: s.voice_mode = VOICE_MODES[i])
	var devices: PackedStringArray = AudioServer.get_input_device_list() if DisplayServer.get_name() != "headless" else PackedStringArray(["Default"])
	var current: int = maxi(0, devices.find(s.mic_device if not String(s.mic_device).is_empty() else "Default"))
	_choice(grid, tr("Микрофон"), Array(devices), current, func(i: int) -> void:
		s.mic_device = "" if devices[i] == "Default" else devices[i])
	_row_label(grid, tr("Проверка микрофона"))
	var mic_row := HBoxContainer.new()
	_mic_test = Button.new()
	_mic_test.text = tr("Проверить")
	_mic_test.toggle_mode = true
	_mic_test.toggled.connect(func(on: bool) -> void: VoiceService.mic_test(on))
	mic_row.add_child(_mic_test)
	_mic_meter = ProgressBar.new()
	_mic_meter.max_value = 1.0
	_mic_meter.show_percentage = false
	_mic_meter.custom_minimum_size = Vector2(150, 16)
	_mic_meter.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mic_meter.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mic_row.add_child(_mic_meter)
	grid.add_child(mic_row)
	_choice(grid, tr("Качество графики"), [tr("Низкое"), tr("Среднее"), tr("Высокое")],
		QUALITIES.find(s.quality), func(i: int) -> void: s.quality = QUALITIES[i])
	_choice(grid, tr("Рендер (после перезапуска)"), [tr("Полный (Forward+)"), tr("Лёгкий (Mobile, ноутбук и Deck)")],
		RENDERERS.find(s.renderer), func(i: int) -> void: s.renderer = RENDERERS[i])
	_choice(grid, tr("Язык"), [tr("Как в системе"), "Русский", "English"],
		LOCALES.find(s.locale), func(i: int) -> void: s.locale = LOCALES[i])
	# Per-player voice volume (0 = muted), filled on open() in a session.
	_crew_box = VBoxContainer.new()
	col.add_child(_crew_box)
	_check(col, tr("Полный экран"), s.fullscreen, func(on: bool) -> void: s.fullscreen = on)
	_check(col, tr("Эффект миниатюры (размытие краёв)"), s.tilt_shift, func(on: bool) -> void: s.tilt_shift = on)
	_check(col, tr("Зерно плёнки"), s.film_grain, func(on: bool) -> void: s.film_grain = on)
	_check(col, tr("Тряска камеры"), s.camera_shake, func(on: bool) -> void: s.camera_shake = on)
	_check(col, tr("Вспышки и замедления"), s.camera_flashes, func(on: bool) -> void: s.camera_flashes = on)
	var hint := Label.new()
	hint.text = tr("Качество графики полностью меняется со следующей смены.")
	hint.add_theme_font_size_override(&"font_size", 13)
	hint.modulate = Color(1, 1, 1, 0.6)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(hint)
	var done := Button.new()
	done.text = tr("Готово")
	done.custom_minimum_size = Vector2(0, 44)
	done.pressed.connect(close)
	col.add_child(done)


func open() -> void:
	visible = true
	_fill_crew()
	if _first != null:
		_first.grab_focus()


func close() -> void:
	visible = false
	if _mic_test != null and _mic_test.button_pressed:
		_mic_test.button_pressed = false
	closed.emit()


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		close()


func _process(_delta: float) -> void:
	if visible and _mic_meter != null:
		_mic_meter.value = VoiceService.local_level


## A slider per other player: how loud their voice is for you (0 = muted).
func _fill_crew() -> void:
	for c: Node in _crew_box.get_children():
		c.queue_free()
	if crew_names.is_empty():
		return
	var head := Label.new()
	head.text = tr("Голоса бригады (0 — без звука)")
	_crew_box.add_child(head)
	var grid := GridContainer.new()
	grid.columns = 2
	_crew_box.add_child(grid)
	for n: String in crew_names:
		var player_name: String = n
		_slider(grid, player_name, SettingsManager.player_voice_gain(player_name), func(v: float) -> void:
			SettingsManager.player_volumes[player_name] = v)


func _changed() -> void:
	SettingsManager.apply()
	SettingsManager.save_settings()


func _row_label(grid: Control, text: String) -> void:
	var l := Label.new()
	l.text = text
	grid.add_child(l)


func _slider(grid: Control, text: String, value: float, set_value: Callable) -> HSlider:
	_row_label(grid, text)
	var sl := HSlider.new()
	sl.min_value = 0.0
	sl.max_value = 1.0
	sl.step = 0.05
	sl.value = value
	sl.custom_minimum_size = Vector2(240, 28)
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sl.value_changed.connect(func(v: float) -> void:
		set_value.call(v)
		_changed())
	grid.add_child(sl)
	return sl


func _choice(grid: Control, text: String, items: Array, selected: int, set_index: Callable) -> OptionButton:
	_row_label(grid, text)
	var ob := OptionButton.new()
	for it: String in items:
		ob.add_item(it)
	ob.selected = maxi(0, selected)
	ob.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ob.item_selected.connect(func(i: int) -> void:
		set_index.call(i)
		_changed())
	grid.add_child(ob)
	return ob


func _check(parent: Control, text: String, on: bool, set_on: Callable) -> CheckBox:
	var cb := CheckBox.new()
	cb.text = text
	cb.button_pressed = on
	cb.toggled.connect(func(v: bool) -> void:
		set_on.call(v)
		_changed())
	parent.add_child(cb)
	return cb
