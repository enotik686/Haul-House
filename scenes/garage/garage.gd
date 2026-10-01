extends Node3D
## The garage: the company hub between shifts, as a place. The crew walks
## around a cut-open toy garage (the same walk as on a shift: CarrySim over
## GarageLayout.surfaces) and works its zones with E: the exit, the mirror
## (WardrobeScreen), the job board (house, night, client order), the phone
## (reviews, the crew online), the trophy shelf (journal, medals, challenges,
## bestiary), the workbench (tools) and the van (upgrades, "На смену").
## A zone opens a glass panel at the side; walking away or E / Esc closes it.
## Online everyone walks the same garage (unreliable "gpos" messages) and
## talks in the hub voice; only the host picks the job and the gear.
## Everything goes through Company.

const COL_INK := Color(0.93, 0.95, 0.97)
const COL_MUTE := Color(0.58, 0.63, 0.75)
const COL_LAMP := Color(1.0, 0.71, 0.27)
const COL_OK := Color(0.36, 0.84, 0.63)
const S: float = View3D.S
## Room size in metres: the back wall and the ceiling.
const BACK_Z: float = -2.75
const HEIGHT_M: float = 3.2
## Online position updates per second.
const SEND_RATE: float = 15.0
## Bob's lines when you walk past him (solo).
const BOB_LINES: PackedStringArray = ["Шеф, фургон заправлен!", "Я готов. Почти.", "Только не пианино…",
	"Говорят, там опять кто-то бродит.", "Перчатки взял? Я — нет.", "Дай пять!"]

var _company: Company
## Online status line (lobby errors).
var _status: String = ""
var _sim: CarrySim
## Local players: {mover, prefix, view}.
var _locals: Array[Dictionary] = []
## Online: peer id -> {mover, view, x, d}.
var _remotes: Dictionary = {}
var _bob: Character3D
var _bob_mover: MoverState
var _bob_cd: float = 0.0
var _cam: Camera3D
var _cam_x: float = 3.5
var _signs: Dictionary = {}
## Props that show the save (notes on the board, medals, tools): rebuilt.
var _dyn: Node3D
var _hud: Control
var _info: Label
var _cash: Label
var _prompt: Label
var _panel: PanelContainer
var _col: BoxContainer
var _open: StringName = &""
var _send_t: float = 0.0


func _ready() -> void:
	_company = SaveManager.company()
	_build_world()
	_build_ui()
	_sim = CarrySim.new(GameManager.balance, GarageLayout.surfaces())
	var couch: bool = GameManager.mode == GameManager.Mode.LOCAL
	var prefixes: PackedStringArray = PackedStringArray(["p1_", "p2_"]) if couch else PackedStringArray([""])
	var my_seat: int = maxi(0, Array(NetService.peer_ids()).find(NetService.my_id())) if NetService.is_online() else 0
	for i: int in prefixes.size():
		var m: MoverState = _sim.add_mover(GarageLayout.spawn(my_seat + i))
		m.grounded = true
		var outfit: Dictionary[StringName, StringName] = SaveManager.data.outfit_p2 if i == 1 else SaveManager.data.outfit
		var v: Character3D = _figure(m, House.PLAYER_COLORS[(my_seat + i) % House.PLAYER_COLORS.size()],
				tr("Игрок %d") % (i + 1) if couch else "", outfit)
		_locals.append({"mover": m, "prefix": prefixes[i], "view": v})
	if GameManager.mode == GameManager.Mode.SOLO and GameManager.balance.bot != null:
		_bob_mover = MoverState.new()
		_bob_mover.pos = Vector2(1400.0, 0.0)
		_bob_mover.depth = 0.2
		_bob_mover.simulated = false
		_bob = _figure(_bob_mover, GameManager.balance.bot.color, tr(GameManager.balance.bot.display_name),
				Outfit.decode(GameManager.balance.bot.outfit))
	_cam_x = View3D.m(_locals[0]["mover"].pos.x)
	_refresh()
	if GameManager.mode == GameManager.Mode.ONLINE:
		VoiceService.enter_hub()
		for s: Signal in [EventBus.net_peer_joined, EventBus.net_peer_left, EventBus.steam_lobby_members_changed, EventBus.steam_lobby_created]:
			s.connect(func(_a: Variant = null) -> void: _refresh.call_deferred())
		EventBus.net_connected.connect(_refresh.call_deferred)
		EventBus.steam_lobby_failed.connect(func() -> void: _status = tr("Steam: не удалось создать или открыть лобби"); _refresh.call_deferred())
		NetService.received.connect(_on_net)


func _exit_tree() -> void:
	VoiceService.leave_hub()


func _figure(m: MoverState, color: Color, label: String, outfit: Dictionary[StringName, StringName]) -> Character3D:
	var v := Character3D.new()
	add_child(v)
	v.setup(m, color, label)
	v.set_outfit(outfit)
	return v


# --- the walk and the zones ---------------------------------------------------

func _physics_process(dt: float) -> void:
	var busy: bool = _open != &"" or _overlay_open()
	for l: Dictionary in _locals:
		var m: MoverState = l["mover"]
		var p: String = l["prefix"]
		if busy:
			m.move = 0.0
			m.climb = false
			m.back = false
			m.jump = false
		else:
			m.move = Input.get_axis(StringName(p + "move_left"), StringName(p + "move_right"))
			m.climb = Input.is_action_pressed(StringName(p + "climb"))
			m.back = Input.is_action_pressed(StringName(p + "back"))
			m.jump = Input.is_action_pressed(StringName(p + "jump"))
		m.grab = false
	_sim.step(dt)
	# Remote crew: glide to their last reported spot.
	for id: int in _remotes:
		var r: Dictionary = _remotes[id]
		var rm: MoverState = r["mover"]
		var to := Vector2(float(r["x"]), float(r["y"]))
		rm.vel = (to - rm.pos) / maxf(dt, 0.001) * 0.25
		rm.pos = rm.pos.lerp(to, minf(1.0, dt * 12.0))
		rm.depth = lerpf(rm.depth, float(r["d"]), minf(1.0, dt * 12.0))
		rm.grounded = rm.pos.y > -2.0
	# Bob turns to whoever comes close and says something.
	if _bob != null:
		_bob_cd = maxf(0.0, _bob_cd - dt)
		var me: MoverState = _locals[0]["mover"]
		if _bob_cd <= 0.0 and absf(me.pos.x - _bob_mover.pos.x) < 110.0:
			_bob_cd = 14.0
			_bob.say(tr(BOB_LINES[randi() % BOB_LINES.size()]), 2.4)
	# E at a zone opens its panel, E again (or walking away) closes it.
	if not _overlay_open():
		for l: Dictionary in _locals:
			if Input.is_action_just_pressed(StringName(String(l["prefix"]) + "grab")):
				var gm: MoverState = l["mover"]
				var z: StringName = GarageLayout.zone_at(gm.pos, gm.depth)
				if _open != &"":
					_close_panel()
				elif z != &"":
					_open_zone(z)
				break
	_send_pos(dt)
	_update_prompt()


func _unhandled_input(event: InputEvent) -> void:
	if _overlay_open():
		return
	if event.is_action_pressed(&"ui_cancel") and _open != &"":
		_close_panel()
		get_viewport().set_input_as_handled()
		return


## A full-screen overlay (the wardrobe, friends) has the input.
func _overlay_open() -> bool:
	for c: Node in _hud.get_children():
		if c is WardrobeScreen or c is FriendsWindow:
			return true
	return false


func _update_prompt() -> void:
	var near: StringName = &""
	for l: Dictionary in _locals:
		var m: MoverState = l["mover"]
		var z: StringName = GarageLayout.zone_at(m.pos, m.depth)
		if z != &"":
			near = z
	# Walked away from an open panel: it closes.
	if _open != &"" and near != _open:
		_close_panel()
	for id: StringName in _signs:
		var lbl: Label3D = _signs[id]
		lbl.modulate = UiTheme.BUTTER if id == near else Color(0.75, 0.78, 0.9, 0.75)
		lbl.outline_modulate = Color(0.05, 0.06, 0.12)
	if near == &"" or _open != &"":
		_prompt.text = tr("Подойди к стене (W) — там дела гаража") if near == &"" and _open == &"" else ""
		_prompt.modulate.a = 0.55
	else:
		var z: Dictionary = GarageLayout.zone(near)
		_prompt.text = tr("E — %s: %s") % [tr(z["title"]), tr(z["hint"])]
		_prompt.modulate.a = 1.0


func _process(delta: float) -> void:
	# The camera follows the local crew along the room.
	var sum: float = 0.0
	for l: Dictionary in _locals:
		sum += View3D.m((l["mover"] as MoverState).pos.x)
	var want: float = clampf(sum / _locals.size() + (1.2 if _open != &"" else 0.0), 3.0, View3D.m(GarageLayout.WIDTH) - 3.0)
	_cam_x = lerpf(_cam_x, want, minf(1.0, delta * 3.0))
	_cam.position = Vector3(_cam_x, 2.5, 5.6)
	_cam.look_at(Vector3(_cam_x, 0.85, -1.5), Vector3.UP)
	# Bodies go into the room by their depth (no diorama here).
	for l: Dictionary in _locals:
		var v: Character3D = l["view"]
		v.nudge_z = -(l["mover"] as MoverState).depth * HouseLayout.DEPTH_UNIT_M
	for id: int in _remotes:
		var r: Dictionary = _remotes[id]
		(r["view"] as Character3D).nudge_z = -(r["mover"] as MoverState).depth * HouseLayout.DEPTH_UNIT_M
	if _bob != null:
		_bob.nudge_z = -_bob_mover.depth * HouseLayout.DEPTH_UNIT_M


# --- online: everyone walks the same garage -------------------------------------

func _send_pos(dt: float) -> void:
	if not NetService.is_online():
		return
	_send_t -= dt
	if _send_t > 0.0:
		return
	_send_t = 1.0 / SEND_RATE
	var m: MoverState = _locals[0]["mover"]
	NetService.send(0, &"gpos", {"x": m.pos.x, "y": m.pos.y, "d": m.depth, "o": Outfit.encode(SaveManager.data.outfit)}, false)


func _on_net(from: int, kind: StringName, data: Variant) -> void:
	if kind != &"gpos" or not (data is Dictionary) or not is_inside_tree():
		return
	var d: Dictionary = data
	if not _remotes.has(from):
		var m := MoverState.new()
		m.simulated = false
		m.pos = Vector2(float(d.get("x", 400.0)), float(d.get("y", 0.0)))
		var seat: int = maxi(0, Array(NetService.peer_ids()).find(from))
		var v: Character3D = _figure(m, House.PLAYER_COLORS[seat % House.PLAYER_COLORS.size()], _peer_name(from), Outfit.decode(str(d.get("o", ""))))
		_remotes[from] = {"mover": m, "view": v, "x": m.pos.x, "y": m.pos.y, "d": 0.0, "o": str(d.get("o", ""))}
	var r: Dictionary = _remotes[from]
	r["x"] = float(d.get("x", r["x"]))
	r["y"] = float(d.get("y", r["y"]))
	r["d"] = float(d.get("d", r["d"]))
	var o: String = str(d.get("o", ""))
	if o != r["o"]:
		r["o"] = o
		(r["view"] as Character3D).set_outfit(Outfit.decode(o))


func _peer_name(peer: int) -> String:
	var seat: int = Array(NetService.peer_ids()).find(peer)
	var members: Array = SteamService.lobby_members()
	if seat >= 0 and seat < members.size():
		return str(members[seat].get("name", ""))
	return tr("Игрок %d") % (seat + 1)


## Drops the figures of peers that left.
func _prune_remotes() -> void:
	var ids: PackedInt32Array = NetService.peer_ids()
	for id: int in _remotes.keys():
		if not ids.has(id):
			(_remotes[id]["view"] as Node).queue_free()
			_remotes.erase(id)


# --- panels -----------------------------------------------------------------------

func _open_zone(z: StringName) -> void:
	if z == &"mirror":
		var w := WardrobeScreen.new()
		w.closed.connect(func() -> void:
			for l: Dictionary in _locals:
				(l["view"] as Character3D).set_outfit(SaveManager.data.outfit_p2 if l["prefix"] == "p2_" else SaveManager.data.outfit)
			_refresh())
		_hud.add_child(w)
		return
	_open = z
	_refresh()


func _close_panel() -> void:
	_open = &""
	_panel.visible = false


## Redraws the top bar, the open panel and the props that show the save.
func _refresh() -> void:
	if not is_inside_tree():
		return
	_prune_remotes()
	var save: SaveData = _company.save
	var catalog: Catalog = GameManager.catalog
	_info.text = tr("Неделя %d, смена %d из %d   ·   Аренда $%d после последней смены") % [
		save.week, save.shift_in_week + 1, catalog.economy.shifts_per_week, _company.rent_due()]
	_cash.text = "" if _is_guest() else tr("Касса: $%d") % save.money
	_cash.text += ("   " if not _cash.text.is_empty() else "") + tr(Journal.RANKS[Journal.rank_of(save.xp)])
	_build_dynamic(save)
	if _open == &"":
		_panel.visible = false
		return
	_panel.visible = true
	var col: VBoxContainer = _panel.get_node("Scroll/Col")
	for c: Node in col.get_children():
		c.queue_free()
	_col = col
	var z: Dictionary = GarageLayout.zone(_open)
	_col.add_child(UiTheme.title(tr(z["title"]), 30))
	match _open:
		&"exit":
			_exit_panel()
		&"board":
			if _is_guest():
				_col.add_child(_label(tr("Дом и заказ выбирает хост бригады."), 15, COL_INK, false))
			else:
				_house_panel(save, catalog)
				_col.add_child(UiTheme.heading(tr("Заказ клиента")))
				_job_board(save)
		&"phone":
			_col.add_child(UiTheme.heading(tr("Отзывы клиентов")))
			if save.reviews.is_empty():
				_col.add_child(_label(tr("Телефон молчит: отзывов пока нет."), 14, COL_MUTE, false))
			_review_wall(save)
			if GameManager.mode == GameManager.Mode.ONLINE:
				_col.add_child(UiTheme.heading(tr("Команда (до 4)")))
				_build_crew()
		&"trophies":
			_journal_card(save)
		&"bench":
			if _is_guest():
				_col.add_child(_label(tr("Ты в команде друга. Снаряжение — в фургоне на смене."), 15, COL_INK, false))
			else:
				_tools_panel(save, catalog)
		&"van":
			_van_panel(save, catalog)


func _exit_panel() -> void:
	var online: bool = GameManager.mode == GameManager.Mode.ONLINE
	_col.add_child(_label(tr("Уйти из гаража?"), 15, COL_INK, false))
	var b := _button(tr("Покинуть сессию") if online else tr("В меню"))
	UiTheme.menu_button(b, false, 20)
	b.pressed.connect(GameManager.leave_online if online else GameManager.go_to_menu)
	b.grab_focus.call_deferred()


## The house to take: locked ones show when they open up, plus a random
## address and the house of the day.
func _house_panel(save: SaveData, catalog: Catalog) -> void:
	_col.add_child(UiTheme.heading(tr("Дом")))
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
		_refresh())
	_col.add_child(pick)
	pick.grab_focus.call_deferred()
	if generated:
		var row := HBoxContainer.new()
		row.add_child(_label(tr(GameManager.selected_house.display_name), 13, COL_INK, false))
		var again := Button.new()
		again.text = tr("Другой адрес")
		again.pressed.connect(func() -> void:
			GameManager.selected_house = _random_house()
			_refresh())
		row.add_child(again)
		_col.add_child(row)
	if is_daily:
		_daily_board(save)
	if not GameManager.selected_house.rule_text.is_empty():
		var rl := _label(tr(GameManager.selected_house.rule_text), 13, COL_MUTE, false)
		rl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_col.add_child(rl)


## Tools: each has an upside and a price in noise or speed. Every copy is
## one physical tool; loaded ones hang on the van rack for the whole crew.
func _tools_panel(save: SaveData, catalog: Catalog) -> void:
	var head := _label(tr("Снаряжение в фургоне: %d из %d мест. На смене каждый берёт у фургона до %d.") % [
		save.equipped_tools.size(), _company.van_slots(), GameManager.balance.max_tools_per_mover], 13, COL_MUTE, false)
	head.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_col.add_child(head)
	var first: bool = true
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
		buy.custom_minimum_size = Vector2(120, 34)
		buy.text = tr("Купить $%d") % t.shop_price if owned == 0 else tr("Ещё $%d") % t.shop_price
		buy.disabled = save.money < t.shop_price or owned >= catalog.economy.max_tool_copies
		buy.pressed.connect(func() -> void: _do(_company.buy_tool(t)))
		row.add_child(buy)
		var put := Button.new()
		put.custom_minimum_size = Vector2(40, 34)
		put.text = "+"
		put.tooltip_text = tr("Погрузить в фургон")
		put.disabled = _company.loaded_count(t.id) >= owned or save.equipped_tools.size() >= _company.van_slots()
		put.pressed.connect(func() -> void: _do(_company.load_tool(t.id)))
		row.add_child(put)
		var unload := Button.new()
		unload.custom_minimum_size = Vector2(40, 34)
		unload.text = "−"
		unload.tooltip_text = tr("Выгрузить")
		unload.disabled = _company.loaded_count(t.id) == 0
		unload.pressed.connect(func() -> void: _do(_company.unload_tool(t.id)))
		row.add_child(unload)
		_col.add_child(row)
		if first:
			buy.grab_focus.call_deferred()
			first = false


## The van: more room for gear, and the way out to a shift.
func _van_panel(save: SaveData, catalog: Catalog) -> void:
	var online: bool = GameManager.mode == GameManager.Mode.ONLINE
	var house: HouseData = GameManager.selected_house
	var night: NightData = GameManager.night_for(house)
	var job: String = tr("Едем: %s") % tr(house.display_name)
	if night != null:
		job += "  ·  " + tr(night.display_name)
	if GameManager.selected_order != null:
		job += "  ·  " + tr(GameManager.selected_order.text)
	var jl := _label(job, 15, COL_LAMP, false)
	jl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_col.add_child(jl)
	var go := _button(tr("На смену"))
	UiTheme.menu_button(go, true, 26)
	go.custom_minimum_size = Vector2(260, 60)
	if online:
		go.disabled = not NetService.is_host()
		if go.disabled:
			go.text = tr("Ждём хоста…")
		go.pressed.connect(func() -> void: GameManager.start_net_shift(GameManager.selected_house))
	else:
		go.pressed.connect(func() -> void: GameManager.start_shift(GameManager.selected_house))
	go.grab_focus.call_deferred()
	if _is_guest():
		return
	_col.add_child(UiTheme.heading(tr("Фургон")))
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


## Saves after a successful purchase or change and redraws.
func _do(ok: bool) -> void:
	if ok:
		SaveManager.save_game()
	_refresh()


## The job board: three client orders for this shift (the same for the same
## week and shift), take one for its bonus or none. Online only the host picks.
func _job_board(save: SaveData) -> void:
	var house: HouseData = GameManager.selected_house
	var board_seed: int = save.week * 100 + save.shift_in_week * 10 + absi(hash(house.id)) % 10
	var offers: Array[OrderData] = Orders.board(GameManager.catalog.orders, house, board_seed, 3, _company.rating_tier(), Journal.rank_of(save.xp))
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
			_refresh())
		row.add_child(b)
	_col.add_child(row)


## The last client reviews (stars out of 5 and the quote).
func _review_wall(save: SaveData) -> void:
	for k: int in mini(5, save.reviews.size()):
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
	if _is_guest():
		_col.add_child(_label(tr("Ждём, пока хост начнёт смену…"), 15, COL_LAMP, false))
		return
	var invite := _button(tr("Пригласить друзей"))
	invite.disabled = SteamService.lobby_id == 0
	invite.pressed.connect(func() -> void: _hud.add_child(FriendsWindow.new()))
	var hint := _label(tr("Друзья могут зайти и сами: «Присоединиться к игре» в списке друзей Steam."), 13, COL_MUTE, false)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_col.add_child(hint)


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


## The crew journal: rank and experience, medals (earned or still to get),
## the challenges of the week and the bestiary (a monster's page opens once
## it woke on one of your shifts).
func _journal_card(save: SaveData) -> void:
	var rank: int = Journal.rank_of(save.xp)
	var next: int = Journal.xp_to_next(save.xp)
	var head: String = tr("Звание: %s  ·  опыт %d") % [tr(Journal.RANKS[rank]), save.xp]
	if next > 0:
		head += "  ·  " + tr("до следующего %d") % next
	_col.add_child(_label(head, 15, COL_LAMP, false))
	if rank + 1 < Journal.RANKS.size():
		var opens := PackedStringArray()
		for u: String in Journal.unlocks_at(rank + 1, GameManager.catalog):
			opens.append(tr(u))
		if not opens.is_empty():
			var nl := _label(tr("Звание «%s» откроет: %s") % [tr(Journal.RANKS[rank + 1]), ", ".join(opens)], 13, COL_MUTE, false)
			nl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			_col.add_child(nl)
	var earned: int = 0
	var medal_row := HFlowContainer.new()
	for id: String in Journal.MEDALS:
		var got: bool = save.medals.has(id)
		earned += int(got)
		var l := _label(("🏅 " if got else "○ ") + tr(Journal.MEDALS[id][0]), 13, COL_INK if got else COL_MUTE, false)
		l.tooltip_text = tr(Journal.MEDALS[id][1])
		l.mouse_filter = Control.MOUSE_FILTER_PASS
		medal_row.add_child(l)
	_col.add_child(UiTheme.heading(tr("Медали: %d из %d (наведите — как получить)") % [earned, Journal.MEDALS.size()]))
	_col.add_child(medal_row)
	# Challenges of the week.
	_col.add_child(UiTheme.heading(tr("Задания недели")))
	for cid: String in Journal.week_challenges(save.week):
		var ch: Array = Journal.CHALLENGES[cid]
		var done: bool = save.challenge_week == save.week and save.challenges_done.has(cid)
		var n: int = int(save.challenge_progress.get(cid, 0)) if save.challenge_week == save.week else 0
		var txt: String = ("✔ " if done else "• ") + tr(ch[0]) % int(ch[2]) + ("" if done else "  (%d/%d)" % [mini(n, int(ch[2])), int(ch[2])]) + "  +$%d" % int(ch[3])
		_col.add_child(_label(txt, 13, COL_OK if done else COL_INK, false))
	# The trophy shelf: rarities found in houses.
	var rars: Array[ItemData] = GameManager.catalog.rarities
	var have: int = 0
	for rd: ItemData in rars:
		have += int(save.collection.has(String(rd.id)))
	_col.add_child(UiTheme.heading(tr("Коллекция редкостей: %d из %d") % [have, rars.size()]))
	for rd: ItemData in rars:
		var n: int = int(save.collection.get(String(rd.id), 0))
		_col.add_child(_label(("★ " + tr(rd.display_name) + ("  ×%d" % n if n > 1 else "")) if n > 0 else "?  " + tr("ещё не находили"), 13, COL_INK if n > 0 else COL_MUTE, false))
	_col.add_child(UiTheme.heading(tr("Бестиарий")))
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


# --- the place ----------------------------------------------------------------

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	_hud = Control.new()
	_hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_hud)
	var top := HBoxContainer.new()
	top.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top.offset_left = 24
	top.offset_right = -24
	top.offset_top = 14
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(top)
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(left)
	left.add_child(UiTheme.title(tr("Гараж"), 40))
	_info = _label("", 15, COL_INK, false)
	left.add_child(_info)
	_cash = UiTheme.title("", 26, UiTheme.MINT)
	top.add_child(_cash)
	_prompt = UiTheme.title("", 24, UiTheme.CREAM)
	_prompt.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_prompt.offset_top = -64
	_prompt.offset_bottom = -24
	_hud.add_child(_prompt)
	_panel = PanelContainer.new()
	UiTheme.glass(_panel)
	_panel.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	_panel.offset_left = -600
	_panel.offset_right = -24
	_panel.offset_top = 96
	_panel.offset_bottom = -84
	_panel.visible = false
	_hud.add_child(_panel)
	var scroll := ScrollContainer.new()
	scroll.name = "Scroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_panel.add_child(scroll)
	var col := VBoxContainer.new()
	col.name = "Col"
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override(&"separation", 10)
	scroll.add_child(col)


func _build_world() -> void:
	var w: float = View3D.m(GarageLayout.WIDTH)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.07, 0.09, 0.2)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.42, 0.45, 0.62)
	env.ambient_light_energy = 0.7
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_intensity = 0.5
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.25
	we.environment = env
	add_child(we)
	_cam = Camera3D.new()
	_cam.fov = 44.0
	add_child(_cam)
	var moon := DirectionalLight3D.new()
	moon.rotation_degrees = Vector3(-50, -30, 0)
	moon.light_color = View3D.MOON
	moon.light_energy = 0.35
	add_child(moon)
	# Floor, walls (cut open towards the camera), a skirting stripe.
	var concrete := View3D.mat(Color(0.48, 0.5, 0.56), 0.9)
	View3D.box(self, Vector3(-0.15, -0.12, BACK_Z), Vector3(w + 0.15, 0.0, 0.7), concrete)
	View3D.box(self, Vector3(-0.15, -0.6, 0.66), Vector3(w + 0.15, -0.12, 0.7), View3D.mat(Color(0.42, 0.29, 0.2), 0.7))
	var wall := View3D.mat(Color("5d78a8"), 0.85)
	View3D.box(self, Vector3(-0.15, 0.0, BACK_Z - 0.12), Vector3(w + 0.15, HEIGHT_M, BACK_Z), wall)
	View3D.box(self, Vector3(-0.15, 0.0, BACK_Z), Vector3(w + 0.15, 0.45, BACK_Z + 0.03), View3D.mat(Color("3c4f78"), 0.8))
	for x: float in [-0.15, w]:
		View3D.box(self, Vector3(x, 0.0, BACK_Z - 0.12), Vector3(x + 0.15, HEIGHT_M, 0.7), wall)
	# Oil stains and painted parking lines.
	for i: int in 4:
		var stain := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.18 + i * 0.07
		cyl.bottom_radius = cyl.top_radius
		cyl.height = 0.004
		stain.mesh = cyl
		stain.material_override = View3D.mat(Color(0.25, 0.26, 0.3), 0.3)
		stain.position = Vector3(w * (0.2 + i * 0.21), 0.003, -1.0 - (i % 2) * 0.6)
		add_child(stain)
	var paint := View3D.mat(Color(1.0, 0.85, 0.35), 0.7)
	for x: float in [View3D.m(GarageLayout.VAN_X0) - 0.25, View3D.m(GarageLayout.VAN_X1) + 0.2]:
		View3D.box(self, Vector3(x, 0.0, BACK_Z), Vector3(x + 0.08, 0.006, -0.3), paint)
	# Hanging lamps.
	for i: int in 4:
		var lx: float = w * (0.13 + i * 0.25)
		var shade := MeshInstance3D.new()
		var cone := CylinderMesh.new()
		cone.top_radius = 0.06
		cone.bottom_radius = 0.3
		cone.height = 0.22
		shade.mesh = cone
		shade.material_override = View3D.mat(Color("2f8f7a"), 0.5)
		shade.position = Vector3(lx, HEIGHT_M - 0.4, -0.3)
		add_child(shade)
		View3D.box(self, Vector3(lx - 0.01, HEIGHT_M - 0.3, -0.31), Vector3(lx + 0.01, HEIGHT_M, -0.29), View3D.mat(Color(0.1, 0.1, 0.1)))
		var bulb := MeshInstance3D.new()
		var sph := SphereMesh.new()
		sph.radius = 0.07
		sph.height = 0.14
		bulb.mesh = sph
		bulb.material_override = View3D.glow(View3D.LAMP, 3.0)
		bulb.position = Vector3(lx, HEIGHT_M - 0.53, -0.3)
		add_child(bulb)
		var lamp := OmniLight3D.new()
		lamp.light_color = View3D.LAMP
		lamp.light_energy = 1.6
		lamp.omni_range = 4.2
		lamp.shadow_enabled = i % 2 == 0 and SettingsManager.quality != "low"
		lamp.position = Vector3(lx, HEIGHT_M - 0.7, -0.9)
		add_child(lamp)
	_build_props()
	for z: Dictionary in GarageLayout.ZONES:
		var plate := Label3D.new()
		plate.text = tr(z["title"])
		plate.font = UiTheme.font(900)
		plate.font_size = 64
		plate.pixel_size = 0.0028
		plate.outline_size = 16
		plate.position = Vector3(View3D.m(float(z["x"])), 2.55 if z["id"] != &"van" else 2.35, BACK_Z + 0.2)
		add_child(plate)
		_signs[z["id"]] = plate


## The fixed furniture of every zone.
func _build_props() -> void:
	var zx := func(id: StringName) -> float: return View3D.m(float(GarageLayout.zone(id)["x"]))
	var wood := View3D.mat(Color("8a5a3c"), 0.7)
	var dark := View3D.mat(Color("2a2f45"), 0.6)
	# The exit: a door with a green sign.
	var ex: float = zx.call(&"exit")
	View3D.box(self, Vector3(ex - 0.5, 0.0, BACK_Z + 0.0), Vector3(ex + 0.5, 2.15, BACK_Z + 0.06), wood)
	View3D.box(self, Vector3(ex + 0.3, 1.0, BACK_Z + 0.06), Vector3(ex + 0.38, 1.08, BACK_Z + 0.12), View3D.glow(View3D.LOOT, 1.0))
	View3D.box(self, Vector3(ex - 0.3, 2.22, BACK_Z + 0.02), Vector3(ex + 0.3, 2.42, BACK_Z + 0.08), View3D.glow(Color(0.3, 1.0, 0.5), 1.5))
	# The mirror with a coat rack.
	var mx: float = zx.call(&"mirror")
	View3D.box(self, Vector3(mx - 0.42, 0.25, BACK_Z + 0.02), Vector3(mx + 0.42, 2.05, BACK_Z + 0.1), View3D.mat(Color("c9a05a"), 0.4))
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.75, 0.85, 1.0)
	glass.metallic = 0.3
	glass.emission_enabled = true
	glass.emission = Color(0.35, 0.45, 0.7)
	glass.roughness = 0.15
	View3D.box(self, Vector3(mx - 0.35, 0.32, BACK_Z + 0.1), Vector3(mx + 0.35, 1.98, BACK_Z + 0.12), glass)
	_model("res://assets/models/furniture/coatRackStanding.glb", Vector3(mx + 0.75, 0.0, BACK_Z + 0.35), 1.6, 0.0)
	_model("res://assets/models/furniture/rugRound.glb", Vector3(mx, 0.0, -1.3), 1.4, 0.0)
	# The job board: cork on the wall.
	var bx: float = zx.call(&"board")
	View3D.box(self, Vector3(bx - 0.85, 1.0, BACK_Z), Vector3(bx + 0.85, 2.1, BACK_Z + 0.05), wood)
	View3D.box(self, Vector3(bx - 0.78, 1.06, BACK_Z + 0.05), Vector3(bx + 0.78, 2.04, BACK_Z + 0.07), View3D.mat(Color("c79a62"), 0.95))
	_model("res://assets/models/furniture/desk.glb", Vector3(bx, 0.0, BACK_Z + 0.4), 1.5, 0.0)
	# The phone on the wall over a little table.
	var px: float = zx.call(&"phone")
	View3D.box(self, Vector3(px - 0.14, 1.25, BACK_Z), Vector3(px + 0.14, 1.65, BACK_Z + 0.12), View3D.mat(Color("e0483e"), 0.4))
	View3D.box(self, Vector3(px - 0.18, 1.6, BACK_Z + 0.12), Vector3(px + 0.18, 1.68, BACK_Z + 0.18), View3D.mat(Color("b8322b"), 0.4))
	_model("res://assets/models/furniture/sideTable.glb", Vector3(px, 0.0, BACK_Z + 0.3), 1.4, 0.0)
	_model("res://assets/models/furniture/radio.glb", Vector3(px + 0.1, 0.62, BACK_Z + 0.3), 1.5, 0.0)
	# The trophy shelf.
	var tx: float = zx.call(&"trophies")
	for k: int in 3:
		View3D.box(self, Vector3(tx - 0.9, 0.55 + k * 0.55, BACK_Z), Vector3(tx + 0.9, 0.6 + k * 0.55, BACK_Z + 0.4), wood)
	for s: float in [-0.9, 0.86]:
		View3D.box(self, Vector3(tx + s, 0.0, BACK_Z), Vector3(tx + s + 0.04, 1.75, BACK_Z + 0.4), wood)
	# The workbench with a pegboard.
	var wx: float = zx.call(&"bench")
	View3D.box(self, Vector3(wx - 0.9, 0.75, BACK_Z), Vector3(wx + 0.9, 0.82, BACK_Z + 0.55), wood)
	for s: float in [-0.85, 0.8]:
		View3D.box(self, Vector3(wx + s, 0.0, BACK_Z + 0.05), Vector3(wx + s + 0.06, 0.75, BACK_Z + 0.5), dark)
	View3D.box(self, Vector3(wx - 0.9, 1.0, BACK_Z), Vector3(wx + 0.9, 2.1, BACK_Z + 0.03), View3D.mat(Color("d8c49a"), 0.9))
	# The van inside, its back doors open towards the room.
	var vx: float = (View3D.m(GarageLayout.VAN_X0) + View3D.m(GarageLayout.VAN_X1)) * 0.5
	_model("res://assets/models/vehicles/van.glb", Vector3(vx, 0.0, -0.6 - GarageLayout.VAN_DEPTH * HouseLayout.DEPTH_UNIT_M - 0.95), 0.8, 90.0)
	# The roll-up door behind it, half open on the night.
	View3D.box(self, Vector3(vx - 1.6, 0.0, BACK_Z - 0.02), Vector3(vx + 1.6, 1.1, BACK_Z + 0.01), View3D.glow(View3D.NIGHT, 0.6))
	for k: int in 6:
		View3D.box(self, Vector3(vx - 1.6, 1.1 + k * 0.28, BACK_Z), Vector3(vx + 1.6, 1.36 + k * 0.28, BACK_Z + 0.04), View3D.mat(Color("cfd6e6") if k % 2 == 0 else Color("b9c2d8"), 0.6))
	# Clutter: boxes, a plant, a trash can.
	_model("res://assets/models/furniture/cardboardBoxClosed.glb", Vector3(View3D.m(170.0), 0.0, BACK_Z + 0.3), 1.6, 12.0)
	_model("res://assets/models/furniture/cardboardBoxOpen.glb", Vector3(View3D.m(680.0), 0.0, BACK_Z + 0.35), 1.5, -8.0)
	_model("res://assets/models/furniture/cardboardBoxClosed.glb", Vector3(View3D.m(1160.0), 0.0, BACK_Z + 0.3), 1.4, 30.0)
	_model("res://assets/models/furniture/pottedPlant.glb", Vector3(View3D.m(920.0), 0.0, BACK_Z + 0.3), 1.5, 0.0)
	_model("res://assets/models/furniture/trashcan.glb", Vector3(View3D.m(1420.0), 0.0, BACK_Z + 0.3), 1.5, 0.0)
	_dyn = Node3D.new()
	add_child(_dyn)


func _model(path: String, at: Vector3, scale_mul: float, rot_y: float, parent: Node3D = self) -> Node3D:
	if not ResourceLoader.exists(path):
		return null
	var n: Node3D = (load(path) as PackedScene).instantiate()
	n.position = at
	n.rotation_degrees.y = rot_y
	n.scale = Vector3.ONE * scale_mul
	parent.add_child(n)
	return n


## Props that show the save: notes on the board (house, night, order), the
## rank plaque, medals on the shelf, the tools on the pegboard, reviews by the
## phone. Rebuilt on every refresh.
func _build_dynamic(save: SaveData) -> void:
	for c: Node in _dyn.get_children():
		c.queue_free()
	var zx := func(id: StringName) -> float: return View3D.m(float(GarageLayout.zone(id)["x"]))
	# Board notes.
	var bx: float = zx.call(&"board")
	var house: HouseData = GameManager.selected_house
	var night: NightData = GameManager.night_for(house)
	var notes: Array = [[tr(house.display_name), UiTheme.CREAM, Vector2(-0.45, 1.75)]]
	if night != null:
		notes.append([tr(night.display_name), night.color.lightened(0.4), Vector2(0.38, 1.8)])
	notes.append([tr(GameManager.selected_order.text) if GameManager.selected_order != null else tr("Без заказа"), Color("ffe58a"), Vector2(0.0, 1.32)])
	for n: Array in notes:
		var at: Vector2 = n[2]
		View3D.box(_dyn, Vector3(bx + at.x - 0.33, at.y - 0.17, BACK_Z + 0.07), Vector3(bx + at.x + 0.33, at.y + 0.17, BACK_Z + 0.08), View3D.mat(n[1], 0.95))
		_text3d(str(n[0]), Vector3(bx + at.x, at.y, BACK_Z + 0.085), 0.0016, 0.6, Color(0.1, 0.1, 0.15))
	# Rank plaque over the trophy shelf and the medals on it.
	var tx: float = zx.call(&"trophies")
	_text3d(tr(Journal.RANKS[Journal.rank_of(save.xp)]), Vector3(tx, 1.95, BACK_Z + 0.06), 0.0026, 1.6, UiTheme.BUTTER)
	var k: int = 0
	for id: String in Journal.MEDALS:
		var got: bool = save.medals.has(id)
		var medal := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.09
		cyl.bottom_radius = 0.09
		cyl.height = 0.025
		medal.mesh = cyl
		medal.material_override = View3D.glow(View3D.LOOT, 0.8) if got else View3D.mat(Color(0.3, 0.32, 0.4), 0.8)
		medal.rotation_degrees.x = 90.0
		medal.position = Vector3(tx - 0.72 + (k % 5) * 0.36, 0.72 + floorf(k / 5.0) * 0.55, BACK_Z + 0.2)
		_dyn.add_child(medal)
		k += 1
	# Rarities on the top shelf: the ones brought home, a "?" for the rest.
	var rars: Array[ItemData] = GameManager.catalog.rarities
	for ri: int in rars.size():
		var rd: ItemData = rars[ri]
		var rx: float = tx - 0.75 + ri * (1.5 / maxf(1.0, rars.size() - 1))
		if save.collection.has(String(rd.id)):
			var mdl: Node3D = _model("res://assets/models/furniture/%s.glb" % rd.model, Vector3(rx, 1.7, BACK_Z + 0.2), 1.0, 0.0, _dyn)
			if mdl != null:
				var box: AABB = Diorama.model_box(mdl)
				var fit: float = 0.32 / maxf(0.01, maxf(box.size.x, box.size.y))
				mdl.scale = Vector3.ONE * fit
		else:
			_text3d("?", Vector3(rx, 1.82, BACK_Z + 0.2), 0.004, 0.2, Color(0.45, 0.48, 0.6))
	# Tools on the pegboard: one silhouette per owned copy, loaded ones bright.
	var wx: float = zx.call(&"bench")
	var i: int = 0
	for t: ToolData in GameManager.catalog.tools:
		var owned: int = _company.owned_count(t.id)
		for c: int in owned:
			var loaded: bool = c < _company.loaded_count(t.id)
			var col: Color = View3D.PASTELS[i % View3D.PASTELS.size()]
			var px: float = wx - 0.75 + (i % 8) * 0.2
			var py: float = 1.85 - floorf(i / 8.0) * 0.35
			View3D.box(_dyn, Vector3(px - 0.05, py - 0.14, BACK_Z + 0.03), Vector3(px + 0.05, py + 0.1, BACK_Z + 0.08),
					View3D.mat(col if not loaded else col.lightened(0.3), 0.6))
			i += 1
	if i == 0:
		_text3d(tr("Пусто"), Vector3(wx, 1.55, BACK_Z + 0.05), 0.0025, 1.4, Color(0.35, 0.3, 0.25))
	# Review notes by the phone: one per review, stars on it.
	var px2: float = zx.call(&"phone")
	for r: int in mini(4, save.reviews.size()):
		var stars: int = int((save.reviews[r] as Dictionary).get("stars", 3))
		var at := Vector3(px2 - 0.45 + (r % 2) * 0.9, 1.9 - floorf(r / 2.0) * 0.5, BACK_Z + 0.03)
		View3D.box(_dyn, at - Vector3(0.22, 0.14, 0.0), at + Vector3(0.22, 0.14, 0.01), View3D.mat(UiTheme.CREAM, 0.95))
		_text3d("★".repeat(stars), at + Vector3(0, 0, 0.012), 0.0022, 0.5, Color("d24a3c"))


func _text3d(text: String, at: Vector3, pixel: float, width_m: float, color: Color) -> void:
	var l := Label3D.new()
	l.text = text
	l.font = UiTheme.font(900)
	l.font_size = 48
	l.pixel_size = pixel
	l.modulate = color
	l.outline_size = 0
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.width = width_m / pixel
	l.position = at
	_dyn.add_child(l)
