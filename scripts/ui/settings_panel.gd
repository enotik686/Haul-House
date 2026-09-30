class_name SettingsPanel
extends ColorRect
## The settings screen as a full-screen overlay (main menu and pause menu),
## laid out like our Please Stay Dead settings: a frosted backdrop, a card with
## the title, tabs (Основное: language, window, sound, voice; Графика: quality,
## renderer, screen effects; Управление: the keys), rows "name — control",
## section headers with a rule, toggles as switches, sliders with a percent.
## Every change goes straight to SettingsManager, applied and saved. Keeps
## working while the tree is paused. `closed` fires on "Готово" / Esc.

signal closed

const LOCALES: PackedStringArray = ["", "ru", "en"]
const RENDERERS: PackedStringArray = ["forward_plus", "mobile"]
const QUALITIES: PackedStringArray = ["low", "medium", "high"]
const VOICE_MODES: PackedStringArray = ["open", "ptt", "off"]
const PANEL_WIDTH: float = 760.0
## The keys tab: [name, action].
const CONTROLS: Array = [
	["Отъезд (удерживать)", "depart"],
	["Идти", "move_left|move_right|climb|back"], ["Прыжок", "jump"], ["Взять / отпустить", "grab"],
	["Позвать Боба", "call_bot"], ["Темп шага", "pace_down|pace_up"], ["Эмоции", "emote"],
	["Рация (держать)", "radio_talk"], ["Говорить (держать)", "push_to_talk"], ["Клип", "clip"], ["Пауза", "pause"],
]

var _first: Control
## Other players in the session (set by the HUD): a volume slider each.
var crew_names: PackedStringArray = PackedStringArray()
var _crew_grid: GridContainer
var _mic_meter: ProgressBar
var _mic_test: Button
var _grid: GridContainer
var _done: Button


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	color = Color(UiTheme.CARD_DEEP, 0.55)
	var blur := ShaderMaterial.new()
	blur.shader = load("res://assets/shaders/backdrop_blur.gdshader")
	material = blur
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = PANEL_WIDTH
	var sb := UiTheme.box(Color(UiTheme.CARD_DEEP, 0.97), UiTheme.INK, 3, 22, 6)
	sb.set_content_margin_all(24)
	panel.add_theme_stylebox_override(&"panel", sb)
	center.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override(&"separation", 12)
	panel.add_child(col)
	var title := UiTheme.title(tr("Настройки"), 40)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(title)

	var tabs := TabContainer.new()
	tabs.custom_minimum_size.y = 470.0
	_style_tabs(tabs)
	col.add_child(tabs)
	var s: Node = SettingsManager

	# Основное.
	_grid = _new_tab(tabs, tr("Основное"))
	_first = _choice(tr("Язык"), [tr("Как в системе"), "Русский", "English"],
		LOCALES.find(s.locale), func(i: int) -> void: s.locale = LOCALES[i])
	_toggle(tr("Полный экран"), s.fullscreen, func(on: bool) -> void: s.fullscreen = on)
	_header(tr("Звук"))
	_volume(tr("Общая громкость"), s.master_volume, func(v: float) -> void: s.master_volume = v)
	_volume(tr("Звуки"), s.sfx_volume, func(v: float) -> void: s.sfx_volume = v)
	_volume(tr("Музыка"), s.music_volume, func(v: float) -> void: s.music_volume = v)
	_volume(tr("Голоса"), s.voice_volume, func(v: float) -> void: s.voice_volume = v)
	_header(tr("Голосовой чат"))
	_choice(tr("Режим"), [tr("Открытый микрофон"), tr("Нажми и говори (V)"), tr("Выключен")],
		VOICE_MODES.find(s.voice_mode), func(i: int) -> void: s.voice_mode = VOICE_MODES[i])
	var devices: PackedStringArray = AudioServer.get_input_device_list() if DisplayServer.get_name() != "headless" else PackedStringArray(["Default"])
	var current: int = maxi(0, devices.find(s.mic_device if not String(s.mic_device).is_empty() else "Default"))
	_choice(tr("Микрофон"), Array(devices), current, func(i: int) -> void:
		s.mic_device = "" if devices[i] == "Default" else devices[i])
	var mic_row := HBoxContainer.new()
	mic_row.add_theme_constant_override(&"separation", 10)
	_mic_test = Button.new()
	_mic_test.text = tr("Проверить")
	_mic_test.toggle_mode = true
	UiTheme.menu_button(_mic_test, false, 15)
	_mic_test.toggled.connect(func(on: bool) -> void: VoiceService.mic_test(on))
	mic_row.add_child(_mic_test)
	_mic_meter = ProgressBar.new()
	_mic_meter.max_value = 1.0
	_mic_meter.show_percentage = false
	_mic_meter.custom_minimum_size = Vector2(120, 14)
	_mic_meter.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mic_meter.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mic_row.add_child(_mic_meter)
	_row(tr("Проверка микрофона"), mic_row)
	# Per-player voice volume (0 = muted), filled on open() in a session.
	_crew_grid = _grid

	# Графика.
	var main_grid: GridContainer = _grid
	_grid = _new_tab(tabs, tr("Графика"))
	_choice(tr("Качество"), [tr("Низкое"), tr("Среднее"), tr("Высокое")],
		QUALITIES.find(s.quality), func(i: int) -> void: s.quality = QUALITIES[i])
	_choice(tr("Рендер (после перезапуска)"), [tr("Полный (Forward+)"), tr("Лёгкий (Mobile, ноутбук и Deck)")],
		RENDERERS.find(s.renderer), func(i: int) -> void: s.renderer = RENDERERS[i])
	_header(tr("Эффекты"))
	_toggle(tr("Эффект миниатюры (размытие краёв)"), s.tilt_shift, func(on: bool) -> void: s.tilt_shift = on)
	_toggle(tr("Зерно плёнки"), s.film_grain, func(on: bool) -> void: s.film_grain = on)
	_toggle(tr("Тряска камеры"), s.camera_shake, func(on: bool) -> void: s.camera_shake = on)
	_toggle(tr("Вспышки и замедления"), s.camera_flashes, func(on: bool) -> void: s.camera_flashes = on)
	var hint := Label.new()
	hint.text = tr("Качество графики полностью меняется со следующей смены.")
	hint.add_theme_font_size_override(&"font_size", 14)
	hint.add_theme_color_override(&"font_color", UiTheme.MUTE)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.custom_minimum_size.x = 300
	_grid.add_child(hint)

	# Управление.
	_grid = _new_tab(tabs, tr("Управление"))
	for c: Array in CONTROLS:
		_row(tr(c[0]), _keycaps(String(c[1]).split("|")))
	_row(tr("Камера"), _keycap_label(tr("ПКМ — повернуть, СКМ — сброс")))
	_grid = main_grid

	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_child(buttons)
	_done = Button.new()
	_done.text = tr("Готово")
	_done.custom_minimum_size = Vector2(220, 0)
	UiTheme.menu_button(_done, true, 22)
	_done.pressed.connect(close)
	buttons.add_child(_done)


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
	for c: Node in _crew_grid.get_children():
		if c.has_meta(&"crew"):
			c.queue_free()
	if crew_names.is_empty():
		return
	var keep: GridContainer = _grid
	_grid = _crew_grid
	var before: int = _grid.get_child_count()
	_header(tr("Голоса бригады (0 — без звука)"))
	for n: String in crew_names:
		var player_name: String = n
		_volume(player_name, SettingsManager.player_voice_gain(player_name), func(v: float) -> void:
			SettingsManager.player_volumes[player_name] = v)
	for i: int in range(before, _grid.get_child_count()):
		_grid.get_child(i).set_meta(&"crew", true)
	_grid = keep


func _changed() -> void:
	SettingsManager.apply()
	SettingsManager.save_settings()


## One tab: a scrolling two-column grid (name, control).
func _new_tab(tabs: TabContainer, title: String) -> GridContainer:
	var scroll := ScrollContainer.new()
	scroll.name = title
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tabs.add_child(scroll)
	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 16)
	scroll.add_child(margin)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override(&"h_separation", 24)
	grid.add_theme_constant_override(&"v_separation", 10)
	margin.add_child(grid)
	return grid


## Tabs as text with a butter underline on the open one; the page under them
## a faint sheet.
func _style_tabs(tabs: TabContainer) -> void:
	var flat := StyleBoxFlat.new()
	flat.draw_center = false
	flat.content_margin_left = 18
	flat.content_margin_right = 18
	flat.content_margin_top = 6
	flat.content_margin_bottom = 8
	var selected := flat.duplicate() as StyleBoxFlat
	selected.border_color = UiTheme.BUTTER
	selected.border_width_bottom = 4
	var hovered := flat.duplicate() as StyleBoxFlat
	hovered.border_color = Color(UiTheme.BUTTER, 0.4)
	hovered.border_width_bottom = 4
	tabs.add_theme_stylebox_override(&"tab_unselected", flat)
	tabs.add_theme_stylebox_override(&"tab_selected", selected)
	tabs.add_theme_stylebox_override(&"tab_hovered", hovered)
	tabs.add_theme_stylebox_override(&"tab_focus", hovered)
	var page := StyleBoxFlat.new()
	page.bg_color = Color(1, 1, 1, 0.03)
	page.border_color = Color(UiTheme.BUTTER, 0.25)
	page.border_width_top = 2
	page.set_corner_radius_all(10)
	tabs.add_theme_stylebox_override(&"panel", page)
	tabs.add_theme_font_override(&"font", UiTheme.font(900))
	tabs.add_theme_font_size_override(&"font_size", 22)
	tabs.add_theme_color_override(&"font_selected_color", UiTheme.BUTTER)
	tabs.add_theme_color_override(&"font_unselected_color", UiTheme.MUTE)
	tabs.add_theme_color_override(&"font_hovered_color", UiTheme.CREAM)


## A section title in butter with a rule under it, across both columns.
func _header(text: String) -> void:
	var rule := StyleBoxFlat.new()
	rule.draw_center = false
	rule.border_color = Color(UiTheme.BUTTER, 0.3)
	rule.border_width_bottom = 2
	rule.content_margin_top = 14
	rule.content_margin_bottom = 4
	for column: int in 2:
		var l := Label.new()
		l.text = text if column == 0 else ""
		l.add_theme_font_override(&"font", UiTheme.font(900))
		l.add_theme_font_size_override(&"font_size", 22)
		l.add_theme_color_override(&"font_color", UiTheme.BUTTER)
		l.add_theme_stylebox_override(&"normal", rule)
		_grid.add_child(l)


func _row(text: String, control: Control) -> void:
	var l := Label.new()
	l.text = text
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 280
	_grid.add_child(l)
	control.custom_minimum_size.x = maxf(control.custom_minimum_size.x, 280)
	_grid.add_child(control)


func _choice(text: String, items: Array, selected: int, set_index: Callable) -> OptionButton:
	var ob := OptionButton.new()
	for it: String in items:
		ob.add_item(it)
	ob.selected = maxi(0, selected)
	UiTheme.menu_button(ob, false, 17)
	ob.item_selected.connect(func(i: int) -> void:
		set_index.call(i)
		_changed())
	_row(text, ob)
	return ob


## A switch at the right end of the row.
func _toggle(text: String, on: bool, set_on: Callable) -> CheckButton:
	var cb := CheckButton.new()
	cb.button_pressed = on
	cb.alignment = HORIZONTAL_ALIGNMENT_RIGHT
	cb.toggled.connect(func(v: bool) -> void:
		set_on.call(v)
		_changed())
	_row(text, cb)
	return cb


## A slider that fills up to the value, with the percent after it.
func _volume(text: String, value: float, set_value: Callable) -> HSlider:
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 12)
	var sl := HSlider.new()
	sl.min_value = 0.0
	sl.max_value = 1.0
	sl.step = 0.05
	sl.value = value
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var pct := Label.new()
	pct.custom_minimum_size.x = 56
	pct.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	pct.text = "%d%%" % roundi(value * 100.0)
	sl.value_changed.connect(func(v: float) -> void:
		pct.text = "%d%%" % roundi(v * 100.0)
		set_value.call(v)
		_changed())
	row.add_child(sl)
	row.add_child(pct)
	_row(text, row)
	return sl


## The keys of one or more actions as little keycaps.
func _keycaps(actions: PackedStringArray) -> Control:
	var row := HFlowContainer.new()
	row.add_theme_constant_override(&"h_separation", 6)
	for a: String in actions:
		if not InputMap.has_action(a):
			continue
		for e: InputEvent in InputMap.action_get_events(a):
			if e is InputEventKey or e is InputEventMouseButton:
				row.add_child(_keycap_label(_key_name(e)))
				break
	return row


func _key_name(e: InputEvent) -> String:
	if e is InputEventKey:
		var k: InputEventKey = e
		var code: Key = k.physical_keycode if k.physical_keycode != KEY_NONE else k.keycode
		return OS.get_keycode_string(code)
	var mb: InputEventMouseButton = e
	match mb.button_index:
		MOUSE_BUTTON_WHEEL_UP: return tr("Колесо ↑")
		MOUSE_BUTTON_WHEEL_DOWN: return tr("Колесо ↓")
		MOUSE_BUTTON_LEFT: return tr("ЛКМ")
		MOUSE_BUTTON_RIGHT: return tr("ПКМ")
	return tr("Мышь")


func _keycap_label(text: String) -> Label:
	var l := Label.new()
	l.text = text
	var cap := UiTheme.box(UiTheme.CREAM, UiTheme.INK, 2, 8, 3)
	cap.content_margin_left = 10
	cap.content_margin_right = 10
	cap.content_margin_top = 2
	cap.content_margin_bottom = 2
	l.add_theme_stylebox_override(&"normal", cap)
	l.add_theme_color_override(&"font_color", UiTheme.INK)
	l.add_theme_font_override(&"font", UiTheme.font(900))
	l.add_theme_font_size_override(&"font_size", 16)
	return l
