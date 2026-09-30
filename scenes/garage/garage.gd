extends Control
## The garage: the company hub between shifts. Cash, the week and its rent,
## which house to take, the shop (tools, a bigger van for more tool slots,
## wardrobe) and the way out to a shift. Everything goes through Company.

const COL_INK := Color(0.93, 0.95, 0.97)
const COL_MUTE := Color(0.58, 0.63, 0.75)
const COL_LAMP := Color(1.0, 0.71, 0.27)
const COL_OK := Color(0.36, 0.84, 0.63)

@onready var _col: VBoxContainer = %Column

var _company: Company
## Online status line (lobby errors).
var _status: String = ""
## Two on one screen: the wardrobe dresses the second player.
var _dress_second: bool = false


func _ready() -> void:
	_company = SaveManager.company()
	_rebuild()
	if GameManager.mode == GameManager.Mode.ONLINE:
		VoiceService.enter_hub()
		for s: Signal in [EventBus.net_peer_joined, EventBus.net_peer_left, EventBus.steam_lobby_members_changed, EventBus.steam_lobby_created]:
			s.connect(func(_a: Variant = null) -> void: _rebuild.call_deferred())
		EventBus.net_connected.connect(_rebuild.call_deferred)
		EventBus.steam_lobby_failed.connect(func() -> void: _status = tr("Steam: не удалось создать или открыть лобби"); _rebuild.call_deferred())


func _exit_tree() -> void:
	VoiceService.leave_hub()


func _rebuild() -> void:
	for c: Node in _col.get_children():
		c.queue_free()
	var save: SaveData = _company.save
	var catalog: Catalog = GameManager.catalog

	_col.add_child(_label(tr("Гараж"), 36, COL_LAMP, true))
	if _is_guest():
		_build_guest()
		return
	_col.add_child(_label(tr("Касса $%d   ·   Неделя %d, смена %d из %d   ·   Аренда $%d после последней смены") % [
		save.money, save.week, save.shift_in_week + 1, catalog.economy.shifts_per_week, _company.rent_due()], 15, COL_INK, true))
	_review_wall(save)

	# House: locked ones show when they open up.
	_col.add_child(_label(tr("Дом"), 13, COL_MUTE, false))
	var pick := OptionButton.new()
	for i: int in catalog.houses.size():
		var h: HouseData = catalog.houses[i]
		var text: String = tr(h.display_name)
		var best: int = save.best_scores.get(h.id, 0)
		if best > 0:
			text += "   " + tr("рекорд $%d") % best
		if not GameManager.in_build(h):
			text += "   " + tr("(в полной версии)")
		elif not _company.house_unlocked(h):
			text += "   " + tr("(с недели %d)") % h.min_week
		pick.add_item(text)
		pick.set_item_disabled(i, not _company.house_unlocked(h) or not GameManager.in_build(h))
	# The last line: a random address (HouseGenerator, a new seed each pick).
	var random_i: int = catalog.houses.size()
	pick.add_item(tr("Случайный адрес"))
	# And the house of the day: one seed for everyone today (UTC).
	var daily_i: int = random_i + 1
	pick.add_item(tr("Дом дня"))
	if GameManager.demo:
		pick.set_item_disabled(random_i, true)
		pick.set_item_disabled(daily_i, true)
	var is_daily: bool = GameManager.selected_house.daily_day >= 0
	var generated: bool = GameManager.selected_house.generated_seed >= 0 and not is_daily
	if not generated and not is_daily and not _company.house_unlocked(GameManager.selected_house) or not GameManager.in_build(GameManager.selected_house):
		GameManager.selected_house = catalog.houses[0]
	pick.select(daily_i if is_daily else random_i if generated else catalog.houses.find(GameManager.selected_house))
	pick.item_selected.connect(func(i: int) -> void:
		if i == daily_i:
			GameManager.selected_house = HouseGenerator.daily(HouseGenerator.day_number(Time.get_unix_time_from_system()), load(HouseGenerator.DEFAULT_THEME) as ThemeData)
		else:
			GameManager.selected_house = _random_house() if i == random_i else catalog.houses[i]
		_rebuild())
	_col.add_child(pick)
	if generated:
		var row := HBoxContainer.new()
		row.add_child(_label(tr(GameManager.selected_house.display_name), 13, COL_INK, false))
		var again := Button.new()
		again.text = tr("Другой адрес")
		again.pressed.connect(func() -> void:
			GameManager.selected_house = _random_house()
			_rebuild())
		row.add_child(again)
		_col.add_child(row)
	if is_daily:
		_daily_board(save)
	if not GameManager.selected_house.rule_text.is_empty():
		_col.add_child(_label(tr(GameManager.selected_house.rule_text), 13, COL_MUTE, false))
	_job_board(save)

	# Tools: each has an upside and a price in noise or speed. Every copy is
	# one physical tool; loaded ones hang on the van rack for the whole crew.
	_col.add_child(_label(tr("Снаряжение в фургоне: %d из %d мест. На смене каждый берёт у фургона до %d.") % [
		save.equipped_tools.size(), _company.van_slots(), GameManager.balance.max_tools_per_mover], 13, COL_MUTE, false))
	for t: ToolData in catalog.tools:
		var row := HBoxContainer.new()
		var owned: int = _company.owned_count(t.id)
		var text: String = tr(t.display_name) + " — " + tr(t.description)
		if owned > 0:
			text += "   " + tr("(в фургоне %d из %d)") % [_company.loaded_count(t.id), owned]
		var info := _label(text, 14, COL_INK, false)
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		row.add_child(info)
		var buy := Button.new()
		buy.custom_minimum_size = Vector2(130, 34)
		buy.text = tr("Купить $%d") % t.shop_price if owned == 0 else tr("Ещё $%d") % t.shop_price
		buy.disabled = save.money < t.shop_price or owned >= catalog.economy.max_tool_copies
		buy.pressed.connect(func() -> void: _do(_company.buy_tool(t)))
		row.add_child(buy)
		var put := Button.new()
		put.custom_minimum_size = Vector2(44, 34)
		put.text = "+"
		put.tooltip_text = tr("Погрузить в фургон")
		put.disabled = _company.loaded_count(t.id) >= owned or save.equipped_tools.size() >= _company.van_slots()
		put.pressed.connect(func() -> void: _do(_company.load_tool(t.id)))
		row.add_child(put)
		var unload := Button.new()
		unload.custom_minimum_size = Vector2(44, 34)
		unload.text = "−"
		unload.tooltip_text = tr("Выгрузить")
		unload.disabled = _company.loaded_count(t.id) == 0
		unload.pressed.connect(func() -> void: _do(_company.unload_tool(t.id)))
		row.add_child(unload)
		_col.add_child(row)

	# Van: more room for gear.
	var van_row := HBoxContainer.new()
	var van_info := _label(tr("Фура, уровень %d") % save.van_level, 14, COL_INK, false)
	van_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	van_row.add_child(van_info)
	var van := Button.new()
	van.custom_minimum_size = Vector2(150, 34)
	var price: int = _company.van_upgrade_price()
	if price < 0:
		van.text = tr("Максимум")
		van.disabled = true
	else:
		van.text = tr("+%d места $%d") % [catalog.economy.van_slots_per_level, price]
		van.disabled = save.money < price
		van.pressed.connect(func() -> void: _do(_company.buy_van_upgrade()))
	van_row.add_child(van)
	_col.add_child(van_row)

	_build_wardrobe()

	var online: bool = GameManager.mode == GameManager.Mode.ONLINE
	if online:
		_build_crew()
	var go := _button(tr("На смену"))
	if online:
		go.disabled = not NetService.is_host()
		go.pressed.connect(func() -> void: GameManager.start_net_shift(GameManager.selected_house))
	else:
		go.pressed.connect(func() -> void: GameManager.start_shift(GameManager.selected_house))
	var menu := _button(tr("Покинуть сессию") if online else tr("В меню"))
	menu.pressed.connect(GameManager.leave_online if online else GameManager.go_to_menu)
	go.grab_focus.call_deferred()


## Saves after a successful purchase or change and redraws.
func _do(ok: bool) -> void:
	if ok:
		SaveManager.save_game()
	_rebuild()


## The job board: three client orders for this shift (the same for the same
## week and shift), take one for its bonus or none. Online only the host picks.
func _job_board(save: SaveData) -> void:
	var house: HouseData = GameManager.selected_house
	var seed: int = save.week * 100 + save.shift_in_week * 10 + absi(hash(house.id)) % 10
	var offers: Array[OrderData] = Orders.board(GameManager.catalog.orders, house, seed, 3, _company.rating_tier())
	if not _is_guest():
		GameManager.order_mul = _company.order_bonus_mul()
	# The company rating: better reviews, better clients and bigger bonuses.
	_col.add_child(_label(tr("Рейтинг компании: %.1f★  ·  бонусы за заказы ×%.2f") % [_company.rating(), GameManager.order_mul], 13, COL_INK, false))
	if GameManager.selected_order != null and not offers.has(GameManager.selected_order):
		GameManager.selected_order = null
	_col.add_child(_label(tr("Заказы клиента (бонус, если выполнить)"), 13, COL_MUTE, false))
	var row := HFlowContainer.new()
	var choices: Array = [null]
	choices.append_array(offers)
	for o: Variant in choices:
		var order: OrderData = o
		var b := Button.new()
		b.text = (tr(order.text) + "  +$%d" % roundi(order.bonus * GameManager.order_mul)) if order != null else tr("Без заказа")
		b.toggle_mode = true
		b.button_pressed = GameManager.selected_order == order
		b.disabled = _is_guest()
		b.pressed.connect(func() -> void:
			GameManager.selected_order = order
			_rebuild())
		row.add_child(b)
	_col.add_child(row)


## The last client reviews on the garage wall (stars out of 5 and the quote).
func _review_wall(save: SaveData) -> void:
	if save.reviews.is_empty():
		return
	_col.add_child(_label(tr("Отзывы клиентов"), 13, COL_MUTE, false))
	for k: int in mini(3, save.reviews.size()):
		var rev: Dictionary = save.reviews[k]
		var stars: int = int(rev.get("stars", 3))
		var line := _label("★".repeat(stars) + "☆".repeat(5 - stars) + "  «" + Reviews.text_of(rev) + "»", 13, COL_INK, false)
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_col.add_child(line)


func _label(text: String, font_size: int, color: Color, centered: bool) -> Label:
	var l := Label.new()
	l.text = text
	if centered:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override(&"font_size", font_size)
	l.add_theme_color_override(&"font_color", color)
	return l


func _button(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 44)
	_col.add_child(b)
	return b


## Online and not the lobby owner: the host's crew runs the garage.
func _is_guest() -> bool:
	return GameManager.mode == GameManager.Mode.ONLINE and NetService.is_online() and not NetService.is_host()


## Who is in the crew and a way to call friends (Steam invites only).
func _build_crew() -> void:
	_col.add_child(_label(tr("Команда (до 4)"), 13, COL_MUTE, false))
	var names: PackedStringArray = []
	for m: Dictionary in SteamService.lobby_members():
		names.append(m["name"])
	if names.is_empty():
		names.append(tr("Открываем лобби Steam…") if SteamService.lobby_id == 0 else SteamService.player_name())
	_col.add_child(_label("   ·   ".join(names), 18, COL_OK, false))
	if not _status.is_empty():
		_col.add_child(_label(_status, 13, COL_LAMP, false))
	var invite := _button(tr("Пригласить друзей"))
	invite.disabled = SteamService.lobby_id == 0
	invite.pressed.connect(func() -> void: add_child(FriendsWindow.new()))
	_col.add_child(_label(tr("Друзья могут зайти и сами: «Присоединиться к игре» в списке друзей Steam."), 13, COL_MUTE, false))


## A guest waits for the host; their own cap still counts.
func _build_guest() -> void:
	_col.add_child(_label(tr("Ты в команде друга. Снаряжение — в фургоне на смене."), 15, COL_INK, true))
	var names: PackedStringArray = []
	for m: Dictionary in SteamService.lobby_members():
		names.append(m["name"])
	if not names.is_empty():
		_col.add_child(_label("   ·   ".join(names), 18, COL_OK, true))
	_col.add_child(_label(tr("Ждём, пока хост начнёт смену…"), 15, COL_LAMP, true))
	_build_wardrobe()
	var leave := _button(tr("Покинуть сессию"))
	leave.pressed.connect(GameManager.leave_online)


## Wardrobe: hat, glasses, top, bottom, a mirror with the result. Looks only.
## On one screen the second player dresses too (the "who" switch).
func _build_wardrobe() -> void:
	var save: SaveData = _company.save
	var couch: bool = GameManager.mode == GameManager.Mode.LOCAL
	var second: bool = couch and _dress_second
	var wearing: Dictionary[StringName, StringName] = save.outfit_p2 if second else save.outfit
	_col.add_child(_label(tr("Гардероб"), 13, COL_MUTE, false))
	if couch:
		var who := Button.new()
		who.text = tr("Одеваем: игрок 2") if second else tr("Одеваем: игрок 1")
		who.custom_minimum_size = Vector2(0, 34)
		who.pressed.connect(func() -> void:
			_dress_second = not _dress_second
			_rebuild())
		_col.add_child(who)
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 16)
	_col.add_child(row)
	var mirror := OutfitPreview.new()
	mirror.outfit_ids = wearing
	mirror.tint = House.PLAYER_COLORS[1 if second else 0]
	row.add_child(mirror)
	var slots := VBoxContainer.new()
	slots.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(slots)
	var names: Dictionary[StringName, String] = {
		&"hat": tr("Головной убор"), &"glasses": tr("Очки"), &"top": tr("Верх"), &"bottom": tr("Низ"), &"look": tr("Внешность"),
	}
	for slot: StringName in CosmeticData.SLOTS:
		slots.add_child(_label(names[slot], 12, COL_MUTE, false))
		var flow := HFlowContainer.new()
		for c: CosmeticData in _company.cosmetics_for(slot):
			var b := Button.new()
			b.custom_minimum_size = Vector2(0, 30)
			# The piece's color as a thick border: readable for any color, black included.
			var sb := StyleBoxFlat.new()
			sb.bg_color = Color(0.08, 0.1, 0.16)
			sb.border_color = c.color if not c.player_tint else mirror.tint
			sb.set_border_width_all(3)
			sb.set_corner_radius_all(6)
			sb.set_content_margin_all(6)
			for state: StringName in [&"normal", &"hover", &"pressed", &"disabled", &"focus"]:
				b.add_theme_stylebox_override(state, sb)
			if wearing.get(slot, &"") == c.id:
				b.text = "✓ " + tr(c.display_name)
				b.disabled = true
			elif _company.owns_cosmetic(c.id):
				b.text = tr(c.display_name)
			else:
				b.text = tr(c.display_name) + " $%d" % c.price
				b.disabled = save.money < c.price
			b.pressed.connect(func() -> void: _do(_company.buy_or_wear(c, second)))
			flow.add_child(b)
		slots.add_child(flow)


## The house of the day: its address, our best today and the Steam top 5.
func _daily_board(save: SaveData) -> void:
	var h: HouseData = GameManager.selected_house
	var text: String = tr("Дом дня: %s") % tr(h.display_name)
	var best: int = save.best_scores.get(h.id, 0)
	if best > 0:
		text += "   " + tr("рекорд 0d") % best
	_col.add_child(_label(text, 13, COL_INK, false))
	var top := _label(tr("Таблица дня: нужен Steam") if not SteamService.available else tr("Таблица дня: загрузка…"), 13, COL_MUTE, false)
	_col.add_child(top)
	if not SteamService.available:
		return
	SteamService.daily_scores.connect(func(day: int, entries: Array) -> void:
		if not is_instance_valid(top) or day != h.daily_day:
			return
		var lines := PackedStringArray()
		for e: Dictionary in entries:
			lines.append("%d. %s  0d" % [e["rank"], e["name"], e["money"]])
		top.text = tr("Таблица дня") + ":  " + ("   ".join(lines) if not lines.is_empty() else tr("пока никого")), CONNECT_ONE_SHOT)
	SteamService.request_daily(h.daily_day)

## A new random address from the default neighbourhood.
func _random_house() -> HouseData:
	return HouseGenerator.house(randi() % 1000000, load(HouseGenerator.DEFAULT_THEME) as ThemeData)
