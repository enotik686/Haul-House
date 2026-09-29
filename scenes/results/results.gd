extends Control
## Shift results: earnings, stars, what was hauled and in what shape, what was
## left behind, a few stats and the house record. Reads GameManager.last_result.

const COL_INK := Color(0.93, 0.95, 0.97)
const COL_MUTE := Color(0.58, 0.63, 0.75)
const COL_LAMP := Color(1.0, 0.71, 0.27)
const COL_DANGER := Color(1.0, 0.42, 0.37)
const COL_OK := Color(0.36, 0.84, 0.63)

@onready var _col: VBoxContainer = %Column


func _ready() -> void:
	var r: ShiftResult = GameManager.last_result
	if r == null:
		r = ShiftResult.new()
	_build(r)


func _build(r: ShiftResult) -> void:
	_add(_label(tr("Всё в фургоне") if r.won else tr("Рассвет застал вас"), 14, COL_LAMP))
	_add(_label("$%d" % r.money, 56, COL_INK))
	_add(_label("★".repeat(r.stars) + "☆".repeat(3 - r.stars), 38, COL_LAMP))
	if r.new_best:
		_add(_label(tr("Новый рекорд!"), 16, COL_LAMP))
	_add_week_report(SaveManager.last_report)
	# Funny awards: the part people screenshot.
	for a: Dictionary in r.awards:
		var line: String = "%s — %s (%s)" % [tr(a["title"]), a["name"], tr(a["detail"]) % a["value"]]
		_add(_label(line, 15, COL_LAMP))

	# Item list: damage is the story of the shift.
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 4)
	for e: Dictionary in r.items:
		var row := HBoxContainer.new()
		var name_label := _label(tr(e["name"]), 16, COL_INK)
		name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(name_label)
		var detail: Label
		if e["delivered"]:
			var integrity: int = roundi(e["integrity"])
			var text: String = "$%d" % e["value"]
			if integrity < 100:
				text = tr("цел на %d%%") % integrity + "   " + text
			detail = _label(text, 16, COL_OK if integrity >= 100 else COL_LAMP)
		else:
			detail = _label(tr("осталось в доме"), 16, COL_DANGER)
		detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(detail)
		list.add_child(row)
	_add(list)

	var t: int = floori(r.time)
	var stats := GridContainer.new()
	stats.columns = 2
	stats.add_theme_constant_override("h_separation", 24)
	for pair: Array in [
		[tr("Вывезено"), tr("%d из %d") % [r.delivered_count, r.total_count]],
		[tr("Время"), "%d:%02d" % [floori(t / 60.0), t % 60]],
		[tr("Дом просыпался"), str(r.wakes)],
		[tr("Оглушений"), str(r.stuns)],
		[tr("Боб споткнулся"), str(r.stumbles)],
		[tr("Касса"), "$%d" % SaveManager.data.money],
	]:
		var k := _label(pair[0], 13, COL_MUTE)
		k.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		k.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		stats.add_child(k)
		var v := _label(pair[1], 16, COL_INK)
		v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		stats.add_child(v)
	_add(stats)

	var again := _button(tr("Ещё раз"))
	again.pressed.connect(_on_again)
	# In a network game only the host restarts, for everyone.
	again.disabled = GameManager.current_house == null or (NetService.is_online() and not NetService.is_host())
	if NetService.is_online() and not NetService.is_host():
		again.text = tr("Ждём хоста…")
	if Replay.duration(GameManager.last_replay) > 0.0:
		var replay := _button(tr("Повтор"))
		replay.pressed.connect(GameManager.show_replay)
	# Online the host takes the whole crew back to the hub.
	if not NetService.is_online() or NetService.is_host():
		var garage := _button(tr("В гараж"))
		garage.pressed.connect(GameManager.go_to_garage)
	var online: bool = GameManager.mode == GameManager.Mode.ONLINE or NetService.is_online()
	var menu := _button(tr("Покинуть сессию") if online else tr("В меню"))
	menu.pressed.connect(GameManager.leave_online if online else GameManager.go_to_menu)
	(menu if again.disabled else again).grab_focus()


## Where the week stands, and the rent verdict after its last shift.
func _add_week_report(rep: Dictionary) -> void:
	if rep.is_empty():
		return
	if not rep["settled"]:
		_add(_label(tr("Неделя %d: смена %d из %d. За неделю $%d, аренда $%d.") % [
			rep["week"], rep["shift"], rep["shifts_per_week"], rep["week_earnings"], rep["rent"]], 14, COL_INK))
	elif rep["paid"]:
		_add(_label(tr("Аренда $%d оплачена. Впереди неделя %d.") % [rep["rent"], rep["next_week"]], 16, COL_OK))
	else:
		_add(_label(tr("Не хватило на аренду $%d. Неделя начинается заново.") % rep["rent"], 16, COL_DANGER))


func _on_again() -> void:
	if NetService.is_host():
		GameManager.start_net_shift(GameManager.current_house)
	else:
		GameManager.start_shift(GameManager.current_house)


func _add(c: Control) -> void:
	_col.add_child(c)


func _label(text: String, font_size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override(&"font_size", font_size)
	l.add_theme_color_override(&"font_color", color)
	return l


func _button(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 46)
	_col.add_child(b)
	return b
