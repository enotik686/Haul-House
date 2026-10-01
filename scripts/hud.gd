class_name Hud
extends CanvasLayer
## In-shift HUD: money, dawn timer, noise bar, toasts, pause panel.
## Built in code (placeholder UI); results live in scenes/results. Keeps working while the tree is paused.
## Minimum numbers on screen, per the design: money, dawn, noise, item chips.

signal resume_pressed
signal menu_pressed

const COL_INK := Color(0.93, 0.95, 0.97)
const COL_MUTE := Color(0.58, 0.63, 0.75)
const COL_LAMP := Color(1.0, 0.71, 0.27)
const COL_DANGER := Color(1.0, 0.35, 0.3)
const COL_OK := Color(0.36, 0.84, 0.63)
const TOAST_TIME: float = 3.4
const PACE_PIPS: int = 8

## False in network games: the pause menu opens but the world keeps running.
var pause_tree: bool = true

var _money: Label
var _money_max: Label
var _time: Label
var _dawn: ProgressBar
var _noise: VuMeter
var _noise_state: Label
var _monster_state: Label
var _monster_active: bool = false
var _threshold: int = 100
var _chips: GridContainer
var _status: Label
var _controls: VBoxContainer
var _pace: Label
var _gear: Label
var _toasts: VBoxContainer
var _pause: Control
var _settings: SettingsPanel
var _title_card: Control
var _talkers: VBoxContainer
## Hold the emote key: the wheel (House reads what was picked).
var emote_wheel: EmoteWheel


## Crisp 2D copies of the scene's floating labels (House sets its root).
var screen_labels: ScreenLabels


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 10
	# Floating text first, under every panel.
	screen_labels = ScreenLabels.new()
	add_child(screen_labels)
	_build()
	EventBus.noise_changed.connect(set_noise)
	set_noise(NoiseManager.level)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"pause"):
		if _pause.visible:
			resume_pressed.emit()
		else:
			show_pause(true)
		get_viewport().set_input_as_handled()


func set_money(money: int, maximum: int) -> void:
	_money.text = "$%d" % money
	_money_max.text = tr("из $%d") % maximum


func set_time(left: float, total: float) -> void:
	var s: int = ceili(maxf(0.0, left))
	_time.text = "%d:%02d" % [floori(s / 60.0), s % 60]
	# An alarm clock: red for the last minute, blinking in the last ten seconds.
	var blink: bool = left < 10.0 and fmod(left, 1.0) < 0.35
	_time.add_theme_color_override(&"font_color", (COL_DANGER if left < 60.0 else COL_INK) if not blink else Color(COL_DANGER, 0.3))
	_dawn.value = 1.0 - left / total if total > 0.0 else 1.0


func set_noise(level: float) -> void:
	_noise.value = level
	if _monster_active:
		return
	var hot: bool = level > 70.0
	_noise_state.text = tr("ТИШЕ!") if hot else tr("тихо")
	_noise_state.add_theme_color_override(&"font_color", COL_LAMP if hot else COL_MUTE)


## While the monster is awake the noise panel says so.
func set_monster(active: bool, threshold: int = 100) -> void:
	if threshold != _threshold:
		_threshold = threshold
		# The red zone of the meter starts a little before the threshold.
		_noise.red_from = threshold - 20.0
		_noise.queue_redraw()
		if not active:
			_monster_state.text = tr("порог %d") % threshold
	if active == _monster_active:
		return
	_monster_active = active
	_noise.alarm = active
	_monster_state.text = tr("идёт на шум") if active else tr("порог %d") % _threshold
	_monster_state.add_theme_color_override(&"font_color", COL_DANGER if active else COL_MUTE)
	_noise_state.text = tr("ДОМ ПРОСНУЛСЯ") if active else ""
	_noise_state.add_theme_color_override(&"font_color", COL_DANGER)
	if not active:
		set_noise(_noise.value)


## One chip per item to haul; delivered ones turn green.
func set_items(colors: Array[Color], delivered: Array[bool]) -> void:
	for c: Node in _chips.get_children():
		c.queue_free()
	for i: int in colors.size():
		var chip := ColorRect.new()
		chip.custom_minimum_size = Vector2(14, 9)
		chip.color = COL_OK if delivered[i] else colors[i]
		_chips.add_child(chip)


## Tools taken from the van rack ("gear 2/4: ...").
func set_gear(names: PackedStringArray, most: int) -> void:
	var text: String = tr("СНАРЯЖЕНИЕ %d/%d") % [names.size(), most]
	text += ": " + ", ".join(names) if not names.is_empty() else "  " + tr("— возьми у фургона (E)")
	if _gear.text != text:
		_gear.text = text


## Walking pace (mouse wheel) as pips: slow ... full.
## Pace and health of the players at this screen (one line each: two on one
## screen, else one). `stats`: [{"name": String ("" = alone), "pace", "hp" (0..1),
## "down"}]. Paces show here only, never over the heads.
func set_stats(stats: Array[Dictionary]) -> void:
	var lines := PackedStringArray()
	for s: Dictionary in stats:
		var pips: int = pace_pips(float(s["pace"]))
		var hp_pips: int = clampi(ceili(float(s["hp"]) * 10.0), 0, 10)
		var who: String = String(s["name"]) + "  " if not String(s["name"]).is_empty() else ""
		var hp_text: String = tr("без сознания") if s.get("down", false) else "█".repeat(hp_pips) + "░".repeat(10 - hp_pips)
		lines.append(who + tr("ТЕМП") + "  " + "▮".repeat(pips) + "▯".repeat(PACE_PIPS - pips))
		lines.append(who + "♥  " + hp_text)
	var text: String = "\n".join(lines)
	if _pace.text != text:
		_pace.text = text
	var low: bool = false
	for s: Dictionary in stats:
		low = low or float(s["hp"]) < 0.34
	_pace.modulate = COL_DANGER if low else Color.WHITE


func set_pace(pace: float) -> void:
	var pips: int = pace_pips(pace)
	_pace.text = tr("ТЕМП") + "  " + "▮".repeat(pips) + "▯".repeat(PACE_PIPS - pips)


## 1..PACE_PIPS filled pips for a pace in pace_min..1.
static func pace_pips(pace: float) -> int:
	var lo: float = GameManager.balance.pace_min
	return clampi(roundi(1.0 + (pace - lo) / (1.0 - lo) * (PACE_PIPS - 1)), 1, PACE_PIPS)


func set_status(text: String) -> void:
	_status.text = text


func status_text() -> String:
	return _status.text


func toast(text: String, color: Color = COL_INK) -> void:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.025, 0.035, 0.085, 0.8)
	style.border_color = color.darkened(0.35)
	style.set_border_width_all(1)
	style.set_corner_radius_all(8)
	style.set_content_margin_all(5)
	panel.add_theme_stylebox_override(&"panel", style)
	var l := _label(text, 13, color)
	l.custom_minimum_size.x = 360
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	panel.add_child(l)
	_toasts.add_child(panel)
	# At most three at once (a burst of events in one frame too: queue_free keeps
	# a node counted until the frame ends, so take the old ones out now).
	while _toasts.get_child_count() > 3:
		var old: Node = _toasts.get_child(0)
		_toasts.remove_child(old)
		old.queue_free()
	var tw: Tween = panel.create_tween()
	tw.tween_interval(TOAST_TIME)
	tw.tween_property(panel, ^"modulate:a", 0.0, 0.4)
	tw.tween_callback(panel.queue_free)


## The players talking right now, each with a mic mark.
func set_talkers(names: PackedStringArray) -> void:
	if _talkers == null:
		return
	while _talkers.get_child_count() > names.size():
		_talkers.get_child(_talkers.get_child_count() - 1).free()
	while _talkers.get_child_count() < names.size():
		_talkers.add_child(_label("", 15, COL_OK))
	for i: int in names.size():
		(_talkers.get_child(i) as Label).text = "◉ " + names[i]


## Names of the other players, for their volume sliders in the settings.
func set_crew(names: PackedStringArray) -> void:
	if _settings != null:
		_settings.crew_names = names


## The shift's title card during the intro: the house name big in its colour,
## its rule and the monsters underneath; fades in and out by itself.
func show_title(title: String, lines: PackedStringArray, accent: Color, delay: float, hold: float) -> void:
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	var big := _label(title, 64, accent.lightened(0.35))
	big.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	big.add_theme_color_override(&"font_outline_color", Color(0.02, 0.02, 0.05, 0.9))
	big.add_theme_constant_override(&"outline_size", 14)
	box.add_child(big)
	for line: String in lines:
		var l := _label(line, 20, COL_INK)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.add_theme_color_override(&"font_outline_color", Color(0.02, 0.02, 0.05, 0.9))
		l.add_theme_constant_override(&"outline_size", 8)
		box.add_child(l)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(box)
	center.modulate.a = 0.0
	add_child(center)
	var tw: Tween = center.create_tween()
	tw.tween_interval(delay)
	tw.tween_property(center, ^"modulate:a", 1.0, 0.5)
	tw.tween_interval(hold)
	tw.tween_property(center, ^"modulate:a", 0.0, 0.6)
	tw.tween_callback(center.queue_free)
	_title_card = center


## The replay's banner: a blinking red REC dot and REPLAY in the corner, the
## culprit line under it.
func show_replay_banner(line: String) -> void:
	var box := VBoxContainer.new()
	box.position = Vector2(24, 110)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var top := _label("●  " + tr("ВИДЕОПОВТОР"), 40, COL_DANGER)
	top.add_theme_color_override(&"font_outline_color", Color(0.02, 0.02, 0.05, 0.9))
	top.add_theme_constant_override(&"outline_size", 12)
	box.add_child(top)
	if not line.is_empty():
		var who := _label(line, 22, COL_INK)
		who.add_theme_color_override(&"font_outline_color", Color(0.02, 0.02, 0.05, 0.9))
		who.add_theme_constant_override(&"outline_size", 8)
		box.add_child(who)
	add_child(box)
	var tw: Tween = top.create_tween().set_loops()
	tw.tween_property(top, ^"modulate:a", 0.35, 0.5)
	tw.tween_property(top, ^"modulate:a", 1.0, 0.5)


## Removes the title card at once (the intro was skipped).
func hide_title() -> void:
	if is_instance_valid(_title_card):
		_title_card.queue_free()


func show_pause(on: bool) -> void:
	_pause.visible = on
	if not on and _settings != null:
		_settings.visible = false
	if pause_tree:
		get_tree().paused = on
	if on:
		(_pause.find_child("Resume", true, false) as Button).grab_focus()


# --- building ----------------------------------------------------------------


func _build() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 12)
	root.add_child(margin)

	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(col)

	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_theme_constant_override("separation", 10)
	col.add_child(top)

	# Money + item chips
	var money_box := _panel(top, 165)
	var money_col := VBoxContainer.new()
	money_box.add_child(money_col)
	var row := HBoxContainer.new()
	money_col.add_child(row)
	row.add_child(_label(tr("ВЫРУЧКА"), 11, COL_MUTE))
	_money_max = _label("", 11, COL_MUTE)
	_money_max.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_money_max.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(_money_max)
	_money = _label("$0", 20, COL_LAMP)
	money_col.add_child(_money)
	_chips = GridContainer.new()
	_chips.columns = 10
	_chips.add_theme_constant_override("h_separation", 3)
	_chips.add_theme_constant_override("v_separation", 3)
	money_col.add_child(_chips)
	_gear = _label("", 12, COL_MUTE)
	_gear.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_gear.custom_minimum_size.x = 145
	money_col.add_child(_gear)

	# Dawn
	var spacer_l := Control.new()
	spacer_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(spacer_l)
	var dawn_box := _panel(top, 120)
	var dawn_col := VBoxContainer.new()
	dawn_box.add_child(dawn_col)
	_dawn = _bar(1.0, Color(0.94, 0.64, 0.37))
	dawn_col.add_child(_dawn)
	var dawn_label := _label(tr("ДО РАССВЕТА"), 11, COL_MUTE)
	dawn_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dawn_col.add_child(dawn_label)
	_time = _label("0:00", 20, COL_INK)
	_time.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dawn_col.add_child(_time)
	var spacer_r := Control.new()
	spacer_r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer_r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(spacer_r)

	# Noise
	var noise_box := _panel(top, 170)
	var noise_col := VBoxContainer.new()
	noise_box.add_child(noise_col)
	var nrow := HBoxContainer.new()
	noise_col.add_child(nrow)
	nrow.add_child(_label(tr("ШУМ"), 11, COL_MUTE))
	_noise_state = _label("", 11, COL_MUTE)
	_noise_state.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_noise_state.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	nrow.add_child(_noise_state)
	_noise = VuMeter.new()
	_noise.custom_minimum_size = Vector2(150, 48)
	noise_col.add_child(_noise)
	_monster_state = _label(tr("порог 100"), 11, COL_MUTE)
	noise_col.add_child(_monster_state)
	_pace = _label("", 13, COL_INK)
	noise_col.add_child(_pace)

	_toasts = VBoxContainer.new()
	_toasts.alignment = BoxContainer.ALIGNMENT_CENTER
	_toasts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(_toasts)

	var fill := Control.new()
	fill.size_flags_vertical = Control.SIZE_EXPAND_FILL
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(fill)

	_status = _label("", 13, COL_MUTE)
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(_status)

	# Who is talking: a mark per voice, right side.
	_talkers = VBoxContainer.new()
	_talkers.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	_talkers.position.x -= 220
	_talkers.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_talkers)
	emote_wheel = EmoteWheel.new()
	emote_wheel.names = Character3D.EMOTE_NAMES
	root.add_child(emote_wheel)
	_pause = _overlay(root)
	var pcol := _overlay_column(_pause)
	pcol.add_child(_title_label(tr("Пауза")))
	var resume := _button(pcol, tr("Продолжить"), resume_pressed)
	resume.name = "Resume"
	_settings = SettingsPanel.new()
	_settings.visible = false
	_settings.closed.connect(func() -> void:
		_pause.visible = true
		resume.grab_focus())
	root.add_child(_settings)
	var settings_button := Button.new()
	settings_button.text = tr("Настройки")
	settings_button.custom_minimum_size = Vector2(0, 44)
	settings_button.pressed.connect(func() -> void:
		_pause.visible = false
		_settings.open())
	pcol.add_child(settings_button)
	_button(pcol, tr("В меню"), menu_pressed)



func _panel(parent: Control, width: float) -> PanelContainer:
	var p := PanelContainer.new()
	p.custom_minimum_size.x = width
	# Each panel only as tall as what it holds (an HBox stretches them all to
	# the tallest one otherwise).
	p.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.035, 0.05, 0.11, 0.7)
	sb.border_color = Color(0.15, 0.19, 0.31)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(10)
	sb.set_content_margin_all(8)
	p.add_theme_stylebox_override(&"panel", sb)
	parent.add_child(p)
	return p


func _bar(max_value: float, color: Color) -> ProgressBar:
	var b := ProgressBar.new()
	b.max_value = max_value
	b.show_percentage = false
	b.custom_minimum_size = Vector2(0, 12)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(1, 1, 1, 0.08)
	bg.set_corner_radius_all(6)
	var fg := StyleBoxFlat.new()
	fg.bg_color = color
	fg.set_corner_radius_all(6)
	b.add_theme_stylebox_override(&"background", bg)
	b.add_theme_stylebox_override(&"fill", fg)
	return b


func _label(text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override(&"font_size", size)
	l.add_theme_color_override(&"font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _title_label(text: String) -> Label:
	var l := _label(text, 44, COL_INK)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l


func _overlay(parent: Control) -> Control:
	var o := ColorRect.new()
	o.color = Color(0.02, 0.035, 0.08, 0.72)
	o.set_anchors_preset(Control.PRESET_FULL_RECT)
	o.visible = false
	parent.add_child(o)
	return o


func _overlay_column(overlay: Control) -> VBoxContainer:
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(center)
	var box := _panel(center, 380)
	var c := VBoxContainer.new()
	c.add_theme_constant_override("separation", 12)
	box.add_child(c)
	return c


func _button(parent: Control, text: String, sig: Signal) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 44)
	b.pressed.connect(sig.emit)
	parent.add_child(b)
	return b


## The keys, as a small see-through column in the bottom right corner.
func set_controls(lines: PackedStringArray) -> void:
	if _controls == null:
		_controls = VBoxContainer.new()
		_controls.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
		_controls.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		_controls.grow_vertical = Control.GROW_DIRECTION_BEGIN
		_controls.offset_right = -14
		_controls.offset_bottom = -12
		_controls.add_theme_constant_override(&"separation", 0)
		_controls.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_controls.modulate = Color(1, 1, 1, 0.55)
		add_child(_controls)
	for c: Node in _controls.get_children():
		c.queue_free()
	for line: String in lines:
		var l := _label(line, 12, COL_INK)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_controls.add_child(l)
