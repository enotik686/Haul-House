extends Control
## The garage: the company hub between shifts. Cash, the week and its rent,
## which house to take, the shop (tools, a bigger van for more tool slots,
## the way out to a shift; "Персонаж" opens the WardrobeScreen overlay.
## Laid out as cards (UiTheme): the job on the left, the van on the right, the
## crew under it online, a bottom bar. Everything goes through Company.

const COL_INK := Color(0.93, 0.95, 0.97)
const COL_MUTE := Color(0.58, 0.63, 0.75)
const COL_LAMP := Color(1.0, 0.71, 0.27)
const COL_OK := Color(0.36, 0.84, 0.63)

@onready var _root: VBoxContainer = %Column
## The card the sections are added to right now.
var _col: BoxContainer

var _company: Company
## Online status line (lobby errors).
var _status: String = ""


func _ready() -> void:
	var bg: ColorRect = $Background
	var m := ShaderMaterial.new()
	m.shader = load("res://assets/shaders/menu_background.gdshader")
	bg.material = m
	bg.resized.connect(func() -> void: m.set_shader_parameter("aspect", bg.size.x / maxf(bg.size.y, 1.0)))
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
	for c: Node in _root.get_children():
		c.queue_free()
	_col = _root
	var save: SaveData = _company.save
	var catalog: Catalog = GameManager.catalog

	var head := HBoxContainer.new()
	_root.add_child(head)
	var title := UiTheme.title(tr("Гараж"), 48)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	if not _is_guest():
		head.add_child(UiTheme.title(tr("Касса: $%d") % save.money, 28, UiTheme.MINT))
	if _is_guest():
		_col = UiTheme.card(_root)
	if _is_guest():
		_build_guest()
		return
	_root.add_child(_label(tr("Неделя %d, смена %d из %d   ·   Аренда $%d после последней смены") % [
		save.week, save.shift_in_week + 1, catalog.economy.shifts_per_week, _company.rent_due()], 15, COL_INK, true))
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override(&"separation", 18)
	_root.add_child(cols)
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override(&"separation", 18)
	cols.add_child(left)
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override(&"separation", 18)
	cols.add_child(right)

	# House: locked ones show when they open up.
	_col = UiTheme.card(left, tr("Дом"))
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
	_col = UiTheme.card(left, tr("Заказ клиента"))
	_job_board(save)
	_col = UiTheme.card(left, tr("Журнал бригады"))
	_journal_card(save)
	_col = UiTheme.card(left, tr("Отзывы клиентов"))
	_review_wall(save)
	if save.reviews.is_empty():
		_col.get_parent().queue_free()

	_col = UiTheme.card(right, tr("Фургон"))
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

	var online: bool = GameManager.mode == GameManager.Mode.ONLINE
	if online:
		_col = UiTheme.card(right, tr("Команда (до 4)"))
		_build_crew()

	# Bottom bar.
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override(&"separation", 14)
	_root.add_child(bar)
	_col = bar
	var menu := _button(tr("Покинуть сессию") if online else tr("В меню"))
	menu.pressed.connect(GameManager.leave_online if online else GameManager.go_to_menu)
	_dress_button()
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(spacer)
	var go := _button(tr("На смену"))
	UiTheme.menu_button(go, true, 26)
	go.custom_minimum_size = Vector2(260, 60)
	if online:
		go.disabled = not NetService.is_host()
		go.pressed.connect(func() -> void: GameManager.start_net_shift(GameManager.selected_house))
	else:
		go.pressed.connect(func() -> void: GameManager.start_shift(GameManager.selected_house))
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
	# The kind of night this shift falls on.
	var night: NightData = GameManager.night_for(house)
	if night != null:
		var nl := _label(tr("Ночь: %s — %s") % [tr(night.display_name), tr(night.description)], 14, night.color, false)
		nl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_col.add_child(nl)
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
	b.custom_minimum_size = Vector2(200, 52)
	_col.add_child(b)
	return b


## Online and not the lobby owner: the host's crew runs the garage.
func _is_guest() -> bool:
	return GameManager.mode == GameManager.Mode.ONLINE and NetService.is_online() and not NetService.is_host()


## Who is in the crew and a way to call friends (Steam invites only).
func _build_crew() -> void:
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
	_dress_button()
	var leave := _button(tr("Покинуть сессию"))
	leave.pressed.connect(GameManager.leave_online)


## "Персонаж": the wardrobe over the garage (the scene stays, so the online
## hub and its voice keep running).
func _dress_button() -> void:
	var b := _button(tr("Персонаж"))
	UiTheme.menu_button(b, false, 20)
	b.pressed.connect(func() -> void:
		var w := WardrobeScreen.new()
		w.closed.connect(func() -> void: _rebuild())
		add_child(w))


## The house of the day: its address, our best today and the Steam top 5.
func _daily_board(save: SaveData) -> void:
	var h: HouseData = GameManager.selected_house
	var text: String = tr("Дом дня: %s") % tr(h.display_name)
	var best: int = save.best_scores.get(h.id, 0)
	if best > 0:
		text += "   " + tr("рекорд $%d") % best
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
			lines.append("%d. %s  $%d" % [e["rank"], e["name"], e["money"]])
		top.text = tr("Таблица дня") + ":  " + ("   ".join(lines) if not lines.is_empty() else tr("пока никого")), CONNECT_ONE_SHOT)
	SteamService.request_daily(h.daily_day)

## A new random address from the default neighbourhood.
func _random_house() -> HouseData:
	return HouseGenerator.house(randi() % 1000000, load(HouseGenerator.DEFAULT_THEME) as ThemeData)


## The crew journal: rank and experience, medals (earned or still to get) and
## the bestiary (a monster's page opens once it woke on one of your shifts).
func _journal_card(save: SaveData) -> void:
	var rank: int = Journal.rank_of(save.xp)
	var next: int = Journal.xp_to_next(save.xp)
	var head: String = tr("Звание: %s  ·  опыт %d") % [tr(Journal.RANKS[rank]), save.xp]
	if next > 0:
		head += "  ·  " + tr("до следующего %d") % next
	_col.add_child(_label(head, 15, COL_LAMP, false))
	var earned: int = 0
	var medal_row := HFlowContainer.new()
	for id: String in Journal.MEDALS:
		var got: bool = save.medals.has(id)
		earned += int(got)
		var l := _label(("🏅 " if got else "○ ") + tr(Journal.MEDALS[id][0]), 13, COL_INK if got else COL_MUTE, false)
		l.tooltip_text = tr(Journal.MEDALS[id][1])
		l.mouse_filter = Control.MOUSE_FILTER_PASS
		medal_row.add_child(l)
	_col.add_child(_label(tr("Медали: %d из %d (наведите — как получить)") % [earned, Journal.MEDALS.size()], 13, COL_MUTE, false))
	_col.add_child(medal_row)
	# Challenges of the week.
	_col.add_child(_label(tr("Задания недели"), 13, COL_MUTE, false))
	for cid: String in Journal.week_challenges(save.week):
		var ch: Array = Journal.CHALLENGES[cid]
		var done: bool = save.challenge_week == save.week and save.challenges_done.has(cid)
		var n: int = int(save.challenge_progress.get(cid, 0)) if save.challenge_week == save.week else 0
		var txt: String = ("✔ " if done else "• ") + tr(ch[0]) % int(ch[2]) + ("" if done else "  (%d/%d)" % [mini(n, int(ch[2])), int(ch[2])]) + "  +$%d" % int(ch[3])
		_col.add_child(_label(txt, 13, COL_OK if done else COL_INK, false))
	_col.add_child(_label(tr("Бестиарий"), 13, COL_MUTE, false))
	var seen_ids: Dictionary = {}
	for h: HouseData in GameManager.catalog.houses:
		for md: MonsterData in h.monsters_for(99):
			if md == null or seen_ids.has(md.id):
				continue
			seen_ids[md.id] = true
			var entry: Dictionary = save.bestiary.get(String(md.id), {})
			var line: String
			if entry.is_empty():
				line = "???  " + tr("ещё не встречали")
			else:
				line = "%s — %s  (%s)" % [tr(md.display_name), tr(md.trick_text), tr("встреч %d, поймал вас %d") % [int(entry.get("seen", 0)), int(entry.get("caught", 0))]]
			var bl := _label(line, 13, COL_INK if not entry.is_empty() else COL_MUTE, false)
			bl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			_col.add_child(bl)
