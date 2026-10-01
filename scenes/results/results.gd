extends Control
## Shift results: earnings, stars, what was hauled and in what shape, what was
## left behind, a few stats and the house record. Reads GameManager.last_result.

## Ink on the client's receipt (the results are a crumpled receipt: paper,
## handwriting, a red stamp for the stars).
const COL_INK := Color(0.16, 0.13, 0.12)
const COL_MUTE := Color(0.42, 0.37, 0.33)
const COL_LAMP := Color(0.72, 0.33, 0.1)
const COL_DANGER := Color(0.72, 0.13, 0.11)
const COL_OK := Color(0.16, 0.45, 0.26)
const PAPER := Color(0.95, 0.92, 0.83)
const STAMP := Color(0.78, 0.12, 0.12)
const HAND_FONT := "res://assets/fonts/Neucha-Regular.ttf"

@onready var _col: VBoxContainer = %Column


func _ready() -> void:
	var r: ShiftResult = GameManager.last_result
	if r == null:
		r = ShiftResult.new()
	_receipt()
	_build(r)


func _build(r: ShiftResult) -> void:
	var house_name: String = tr(GameManager.current_house.display_name) if GameManager.current_house != null else ""
	_add(_label(tr("КВИТАНЦИЯ № %04d") % (hash(Time.get_ticks_msec()) % 10000), 13, COL_MUTE))
	_add(_label(tr("Грузоперевозки «Грузчики»") + ("  ·  " + house_name if not house_name.is_empty() else ""), 15, COL_INK))
	_add(_label(tr("Уехали с добычей") if r.left_early else (tr("Всё в фургоне") if r.won else tr("Рассвет застал вас")), 14, COL_LAMP))
	_add(_label("$%d" % r.money, 56, COL_INK))
	# The stars as a red rubber stamp, slapped on a little crooked.
	var stamp := _label("★".repeat(r.stars) + "☆".repeat(3 - r.stars), 40, STAMP)
	stamp.add_theme_color_override(&"font_outline_color", Color(STAMP, 0.35))
	stamp.add_theme_constant_override(&"outline_size", 3)
	stamp.pivot_offset = Vector2(120, 25)
	stamp.rotation = deg_to_rad(-7.0)
	_add(stamp)
	if r.new_best:
		_add(_label(tr("Новый рекорд!"), 16, COL_LAMP))
	_add_photo()
	if not r.order_text.is_empty():
		var ok: String = (tr("выполнен") + "  +$%d" % r.order_bonus) if r.order_done else tr("не выполнен")
		var line := _label(tr("Заказ: %s — %s") % [tr(r.order_text), ok], 16, COL_OK if r.order_done else COL_DANGER)
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		line.custom_minimum_size.x = 460
		_add(line)
	_add_review(r.review)
	_add_week_report(SaveManager.last_report)
	# Funny awards: the part people screenshot.
	# At most five: the receipt is only so long (Awards.compute puts the best first).
	for a: Dictionary in r.awards.slice(0, 5):
		var line: String = "%s — %s (%s)" % [tr(a["title"]), a["name"], tr(a["detail"]) % a["value"]]
		_add(_label(line, 15, COL_LAMP))

	# The crew journal: experience, a new rank, new medals.
	var jl: String = tr("Опыт бригады +%d") % r.xp_gained
	if r.rank_after > r.rank_before:
		jl += "  ·  " + tr("Новое звание: %s!") % tr(Journal.RANKS[r.rank_after])
	_add(_label(jl, 15, COL_OK if r.rank_after > r.rank_before else COL_INK))
	for rk: int in range(r.rank_before + 1, r.rank_after + 1):
		var opened := PackedStringArray()
		for u: String in Journal.unlocks_at(rk, GameManager.catalog):
			opened.append(tr(u))
		if not opened.is_empty():
			var ol := _label(tr("Открыто: %s") % ", ".join(opened), 14, COL_OK)
			ol.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			_add(ol)
	for cid: String in r.challenges_finished:
		var ch: Array = Journal.CHALLENGES[cid]
		_add(_label(tr("Задание недели выполнено: %s  +$%d") % [tr(ch[0]) % int(ch[2]), int(ch[3])], 15, COL_OK))
	for mid: String in r.new_medals:
		_add(_label(tr("Медаль: %s") % tr(Journal.MEDALS[mid][0]), 15, COL_LAMP))
	for rid: String in r.new_rarities:
		var rd: ItemData = GameManager.catalog.rarity_by_id(StringName(rid))
		if rd != null:
			_add(_label(tr("Новая редкость на полке: %s") % tr(rd.display_name), 15, COL_LAMP))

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
		var replay := _button(tr("Видеоповтор"))
		replay.pressed.connect(GameManager.show_replay)
	if not GameManager.last_clip_path.is_empty() and FileAccess.file_exists(GameManager.last_clip_path):
		var mine := _button(tr("Мой клип (F8)"))
		mine.pressed.connect(func() -> void:
			var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(GameManager.last_clip_path))
			if parsed is Dictionary:
				GameManager.last_replay = parsed
				GameManager.show_replay())
	# Online the host takes the whole crew back to the hub.
	if not NetService.is_online() or NetService.is_host():
		var garage := _button(tr("В гараж"))
		garage.pressed.connect(GameManager.go_to_garage)
	var online: bool = GameManager.mode == GameManager.Mode.ONLINE or NetService.is_online()
	var menu := _button(tr("Покинуть сессию") if online else tr("В меню"))
	menu.pressed.connect(GameManager.leave_online if online else GameManager.go_to_menu)
	(menu if again.disabled else again).grab_focus()


## The client's review: their stars (out of 5) and a quote, in handwriting.
func _add_review(rev: Dictionary) -> void:
	if rev.is_empty():
		return
	var stars: int = int(rev.get("stars", 3))
	_add(_label(tr("Отзыв клиента") + "  " + "★".repeat(stars) + "☆".repeat(5 - stars), 15, COL_MUTE))
	var quote := _label("«" + Reviews.text_of(rev) + "»", 20, COL_INK)
	quote.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	quote.custom_minimum_size.x = 460
	_add(quote)


## The crew photo, pinned to the receipt a little crooked, with a save button
## (user://photos, and the Steam screenshot library when Steam runs).
func _add_photo() -> void:
	var img: Image = GameManager.last_photo
	if img == null:
		return
	var tex := TextureRect.new()
	tex.texture = ImageTexture.create_from_image(img)
	tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tex.custom_minimum_size = Vector2(384, 216)
	tex.pivot_offset = Vector2(192, 108)
	tex.rotation = deg_to_rad(2.5)
	_add(tex)
	var save := _button(tr("Сохранить фото"), true)
	save.pressed.connect(func() -> void:
		DirAccess.make_dir_recursive_absolute("user://photos")
		var stamp: String = Time.get_datetime_string_from_system().replace(":", "-")
		var path: String = ProjectSettings.globalize_path("user://photos/crew_%s.png" % stamp)
		if img.save_png(path) == OK:
			SteamService.add_screenshot(path, img.get_width(), img.get_height())
			save.text = tr("Фото сохранено")
			save.disabled = true
			OS.shell_show_in_file_manager(path))


## Wraps the column in the receipt: a cream paper panel, a little crooked,
## with creases and a torn edge (paper.gdshader), in handwriting.
func _receipt() -> void:
	var center: Node = _col.get_parent()
	# Leave room for the action bar at the bottom.
	(center as Control).offset_bottom = -92.0
	var paper := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = PAPER
	sb.set_content_margin_all(28)
	sb.content_margin_bottom = 40
	sb.shadow_color = Color(0, 0, 0, 0.45)
	sb.shadow_size = 14
	sb.shadow_offset = Vector2(6, 8)
	paper.add_theme_stylebox_override(&"panel", sb)
	var mat := ShaderMaterial.new()
	mat.shader = load("res://assets/shaders/paper.gdshader")
	paper.material = mat
	var theme := Theme.new()
	if ResourceLoader.exists(HAND_FONT):
		theme.default_font = load(HAND_FONT)
	paper.theme = theme
	center.remove_child(_col)
	# Taller than the screen (photo, order, review, week): the paper scrolls,
	# the action bar below stays put.
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(540, 0)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	# As tall as the receipt, at most the screen above the action bar.
	var fit := func() -> void:
		var vh: float = get_viewport_rect().size.y
		scroll.custom_minimum_size.y = minf(_col.get_combined_minimum_size().y, vh - 200.0)
	_col.minimum_size_changed.connect(fit)
	fit.call_deferred()
	scroll.add_child(_col)
	_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	paper.add_child(scroll)
	center.add_child(paper)
	paper.rotation = deg_to_rad(-1.2)
	paper.resized.connect(func() -> void:
		paper.pivot_offset = paper.size * 0.5
		mat.set_shader_parameter(&"size", paper.size))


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


## A button: the actions go to the bar at the bottom of the screen (always in
## view, however long the receipt is); `on_receipt` puts it on the paper.
func _button(text: String, on_receipt: bool = false) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 46) if on_receipt else Vector2(170, 52)
	if on_receipt:
		_col.add_child(b)
	else:
		_bar().add_child(b)
	return b


var _action_bar: HBoxContainer


func _bar() -> HBoxContainer:
	if _action_bar == null:
		var panel := PanelContainer.new()
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.06, 0.07, 0.12, 0.92)
		sb.set_corner_radius_all(14)
		sb.set_content_margin_all(12)
		panel.add_theme_stylebox_override(&"panel", sb)
		panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
		panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
		panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
		panel.offset_bottom = -18
		_action_bar = HBoxContainer.new()
		_action_bar.add_theme_constant_override(&"separation", 12)
		panel.add_child(_action_bar)
		add_child(panel)
	return _action_bar
