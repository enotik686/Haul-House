class_name FriendsWindow
extends Control
## Steam friends list for the online hub: who plays Haul House now, who is
## online, with an "Invite" button each (a Steam lobby invite: the friend gets
## our in-game popup, or a Steam notification). Offline friends are folded.
## No direct IP connections anywhere: Steam invites and "Join game" only.

const COL_INK := Color(0.93, 0.95, 0.97)
const COL_MUTE := Color(0.58, 0.63, 0.75)
const COL_LAMP := Color(1.0, 0.71, 0.27)
const COL_OK := Color(0.36, 0.84, 0.63)

var _list: VBoxContainer
var _show_offline: bool = false
var _invited: Dictionary[int, bool] = {}


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(520, 560)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.08, 0.15)
	sb.border_color = COL_LAMP
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(12)
	sb.set_content_margin_all(18)
	panel.add_theme_stylebox_override(&"panel", sb)
	center.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override(&"separation", 10)
	panel.add_child(col)
	var title := Label.new()
	title.text = tr("Пригласить друзей")
	title.add_theme_font_size_override(&"font_size", 26)
	title.add_theme_color_override(&"font_color", COL_LAMP)
	col.add_child(title)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_list)
	var row := HBoxContainer.new()
	col.add_child(row)
	var overlay := Button.new()
	overlay.text = tr("Оверлей Steam")
	overlay.pressed.connect(SteamService.invite_friends)
	row.add_child(overlay)
	var fill := Control.new()
	fill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(fill)
	var close := Button.new()
	close.text = tr("Закрыть")
	close.custom_minimum_size = Vector2(120, 0)
	close.pressed.connect(queue_free)
	row.add_child(close)
	close.grab_focus.call_deferred()
	_fill()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel"):
		queue_free()
		get_viewport().set_input_as_handled()


func _fill() -> void:
	for c: Node in _list.get_children():
		c.queue_free()
	var friends: Array[Dictionary] = SteamService.friends()
	if not SteamService.available:
		_list.add_child(_label(tr("Steam не запущен"), COL_MUTE))
		return
	var offline: int = 0
	for f: Dictionary in friends:
		if not f["online"] and not _show_offline:
			offline += 1
			continue
		var row := HBoxContainer.new()
		var name_label := _label(f["name"], COL_INK if f["online"] else COL_MUTE)
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_label.clip_text = true
		row.add_child(name_label)
		var state := _label(tr("в игре") if f["in_game"] else (tr("в сети") if f["online"] else tr("не в сети")),
			COL_OK if f["in_game"] else COL_MUTE)
		row.add_child(state)
		var b := Button.new()
		b.custom_minimum_size = Vector2(140, 34)
		var id: int = f["id"]
		b.text = tr("Приглашён") if _invited.has(id) else tr("Пригласить")
		b.disabled = _invited.has(id)
		b.pressed.connect(func() -> void:
			if SteamService.invite_friend(id):
				_invited[id] = true
				_fill())
		row.add_child(b)
		_list.add_child(row)
	if offline > 0:
		var more := Button.new()
		more.flat = true
		more.text = tr("Показать не в сети (%d)") % offline
		more.pressed.connect(func() -> void:
			_show_offline = true
			_fill())
		_list.add_child(more)
	if friends.is_empty():
		_list.add_child(_label(tr("Список друзей пуст"), COL_MUTE))


func _label(text: String, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_color_override(&"font_color", color)
	return l
