extends Node
## Top-level game flow: which screen is active, which house is being played,
## the last shift result. Holds the global GameBalance resource.

enum State { MENU, SHIFT, RESULTS }
## How the crew plays: solo with Bob, two players on one screen, or online
## through Steam (1-4, friends only).
enum Mode { SOLO, LOCAL, ONLINE }

const BALANCE_PATH: String = "res://resources/balance.tres"
const CATALOG_PATH: String = "res://resources/catalog.tres"
const MAIN_MENU_SCENE: String = "res://scenes/main_menu/main_menu.tscn"
const RESULTS_SCENE: String = "res://scenes/results/results.tscn"
const CREDITS_SCENE: String = "res://scenes/credits/credits.tscn"
const GARAGE_SCENE: String = "res://scenes/garage/garage.tscn"
const REPLAY_SCENE: String = "res://scenes/replay/replay.tscn"

var balance: GameBalance
## Houses and tools on offer.
var catalog: Catalog
## Tool ids hanging on the van's gear rack this shift (from the company, or
## the host's van in an online shift). Every player takes gear there.
var van_tool_ids: PackedStringArray = PackedStringArray()
## House picked in the menu (solo Play and the host's network start).
var selected_house: HouseData
## The client order taken on the job board for the next shift (null = none).
const PLAYTEST_LOG: String = "user://playtest.jsonl"
## The demo build (export feature "demo", or --demo on the command line):
## only these houses, no random or daily addresses; progress carries over.
const DEMO_HOUSES: Array[StringName] = [&"family_house"]
var demo: bool = false
var selected_order: OrderData = null
## The kind of night this shift falls on (NightData; the host decides, "start"
## carries it).
var night: NightData = null
## The rarity in the house this shift (rarity_for; the host's, sent in "start").
var rarity: ItemData = null
## The host's company rating multiplier on the order bonus (sent in "start").
var order_mul: float = 1.0
var state: State = State.MENU
var mode: Mode = Mode.SOLO
var current_house: HouseData
var last_result: ShiftResult
## Clip of the last shift's highlight (see Replay), empty if none.
var last_replay: Dictionary = {}
## Network shift: peer ids in mover order (seat 0 = host). Set by the host when
## it starts a shift and sent to clients with "start"; drop-ins append.
var seats: PackedInt32Array = PackedInt32Array()
## Monsters living in the house this shift (the host decides by crew size).
var shift_monsters: int = 1
## True when a client joins a running shift: no intro for it (House reads it once).
var skip_intro: bool = false
## The last clip saved with the clip key (a JSON path), for the results screen.
var last_clip_path: String = ""
## The crew photo of the last shift (null when not taken, e.g. headless).
var last_photo: Image = null


func _ready() -> void:
	demo = OS.has_feature("demo") or OS.get_cmdline_user_args().has("--demo") or OS.get_cmdline_args().has("--demo")
	balance = load(BALANCE_PATH) as GameBalance
	assert(balance != null, "GameBalance missing at " + BALANCE_PATH)
	catalog = load(CATALOG_PATH) as Catalog
	assert(catalog != null, "Catalog missing at " + CATALOG_PATH)
	selected_house = catalog.houses[0]
	EventBus.shift_ended.connect(_on_shift_ended)
	NetService.received.connect(_on_net_received)
	EventBus.net_closed.connect(_on_net_closed)
	# Steam lobby owner hosts; members connect to the owner (also mid-shift).
	EventBus.steam_lobby_created.connect(func(id: int) -> void: NetService.host_steam(id))
	EventBus.steam_lobby_joined.connect(_on_lobby_joined)
	add_child(InvitePopup.new())
	# One UI theme for every screen (scripts/ui/ui_theme.gd).
	get_tree().root.theme = UiTheme.build()


## The night a shift in `house` falls on this week and shift (seeded: the
## garage shows the same one the shift then gets).
func night_for(house: HouseData) -> NightData:
	var save: SaveData = SaveManager.data
	return NightData.pick(catalog.nights, save.week * 1000 + save.shift_in_week * 37 + absi(hash(String(house.id))) % 97)


## The rarity lying in `house` this shift (null = none): seeded like the
## night; ones the crew has not collected yet come first. The host decides.
func rarity_for(house: HouseData) -> ItemData:
	if catalog.rarities.is_empty() or house == null:
		return null
	var save: SaveData = SaveManager.data
	var rng := RandomNumberGenerator.new()
	rng.seed = save.week * 1000 + save.shift_in_week * 37 + absi(hash(String(house.id))) % 97 + 5
	if rng.randf() >= balance.rarity_chance:
		return null
	var missing: Array[ItemData] = []
	for r: ItemData in catalog.rarities:
		if not save.collection.has(String(r.id)):
			missing.append(r)
	var pool: Array[ItemData] = missing if not missing.is_empty() else catalog.rarities
	return pool[rng.randi() % pool.size()]


func night_by_id(id: StringName) -> NightData:
	for n: NightData in catalog.nights:
		if n.id == id:
			return n
	return null


func start_shift(house: HouseData) -> void:
	get_tree().paused = false
	if not NetService.is_online() or NetService.is_host():
		night = night_for(house)
		rarity = rarity_for(house)
	if not NetService.is_online() or NetService.is_host():
		van_tool_ids = PackedStringArray()
		for t: ToolData in SaveManager.company().van_tools():
			van_tool_ids.append(String(t.id))
	current_house = house
	state = State.SHIFT
	SteamService.set_rich_presence("status", tr("В смене: %s") % tr(house.display_name))
	EventBus.shift_started.emit(house)
	if house.scene != null:
		get_tree().change_scene_to_packed(house.scene)


## Host: starts `house` for everyone in the session.
func start_net_shift(house: HouseData) -> void:
	seats = NetService.peer_ids()
	van_tool_ids = PackedStringArray()
	for t: ToolData in SaveManager.company().van_tools():
		van_tool_ids.append(String(t.id))
	NetService.send(0, &"start", {"house": HouseGenerator.ref(house), "seats": seats, "rack": van_tool_ids, "monsters": house.monsters_for(seats.size()).size(), "order": String(selected_order.id) if selected_order != null else "", "order_mul": order_mul, "night": String(night_for(house).id), "rarity": String(rarity_for(house).id) if rarity_for(house) != null else ""}, true)
	start_shift(house)


## Shows the results of `last_result`. Called by the house after the shift ends.
func show_results() -> void:
	state = State.RESULTS
	get_tree().paused = false
	get_tree().change_scene_to_file(RESULTS_SCENE)


func show_replay() -> void:
	get_tree().paused = false
	get_tree().change_scene_to_file(REPLAY_SCENE)


func go_to_garage() -> void:
	get_tree().paused = false
	state = State.MENU
	# The host brings the whole crew back to the hub.
	if NetService.is_host():
		NetService.send(0, &"hub", {}, true)
	get_tree().change_scene_to_file(GARAGE_SCENE)


## Online: open a friends-only Steam lobby and wait in the garage (the hub).
## Friends come by invite or "Join game"; the owner hosts.
func start_online() -> void:
	mode = Mode.ONLINE
	if SteamService.lobby_id == 0:
		SteamService.create_lobby()
	go_to_garage()


## Leaves the online session (host: closes it for everyone).
func leave_online() -> void:
	NetService.close()
	SteamService.leave_lobby()
	mode = Mode.SOLO
	go_to_menu()


func go_to_credits() -> void:
	get_tree().change_scene_to_file(CREDITS_SCENE)


func go_to_menu() -> void:
	get_tree().paused = false
	if SteamService.lobby_id == 0:
		SteamService.clear_rich_presence()
	seats = PackedInt32Array()
	state = State.MENU
	current_house = null
	get_tree().change_scene_to_file(MAIN_MENU_SCENE)


## Clients follow the host into a shift (also when dropping into one).
func _on_net_received(_from: int, kind: StringName, data: Variant) -> void:
	if kind == &"start" and not NetService.is_host():
		seats = data["seats"]
		van_tool_ids = data.get("rack", PackedStringArray())
		shift_monsters = data.get("monsters", 1)
		skip_intro = data.get("dropin", false)
		selected_order = catalog.order_by_id(StringName(data.get("order", "")))
		order_mul = data.get("order_mul", 1.0)
		night = night_by_id(StringName(data.get("night", "")))
		rarity = catalog.rarity_by_id(StringName(data.get("rarity", "")))
		var h: HouseData = HouseGenerator.from_ref(data["house"])
		if h != null:
			start_shift(h)
	elif kind == &"hub" and not NetService.is_host():
		go_to_garage()


func _on_net_closed() -> void:
	SteamService.leave_lobby()
	mode = Mode.SOLO
	if state != State.MENU:
		go_to_menu()


func _on_shift_ended(result: ShiftResult) -> void:
	last_result = result
	# An order is for one shift.
	selected_order = null
	state = State.RESULTS
	SaveManager.record_shift(result)
	_log_playtest(result)
	SteamService.on_shift_result(result)
	if current_house != null and current_house.daily_day >= 0:
		SteamService.submit_daily(current_house.daily_day, result.money)


## Joined a friend's lobby (invite, "Join game" or launch argument): connect
## to the owner and wait in the hub; a running shift takes us in on "start".
func _on_lobby_joined(id: int, is_owner: bool) -> void:
	if is_owner:
		return
	mode = Mode.ONLINE
	NetService.close()
	NetService.join_steam(id)
	if state != State.MENU or get_tree().current_scene == null or get_tree().current_scene.scene_file_path != GARAGE_SCENE:
		go_to_garage()


## Phase 15 play-tests: one JSON line per shift in user://playtest.jsonl
## (summarised by tools/playtest_report.gd).
func _log_playtest(r: ShiftResult) -> void:
	# Tests and headless tools do not play.
	if DisplayServer.get_name() == "headless":
		return
	var line: Dictionary = r.playtest.duplicate()
	line.merge({"house": String(r.house_id), "money": r.money, "max": r.max_money, "stars": r.stars, "time": snappedf(r.time, 0.1),
		"won": r.won, "stuns": r.stuns, "stumbles": r.stumbles, "peak": roundi(r.peak_noise), "delivered": r.delivered_count, "total": r.total_count,
		"order": r.order_text, "order_done": r.order_done, "at": Time.get_datetime_string_from_system(true)})
	var f := FileAccess.open(PLAYTEST_LOG, FileAccess.READ_WRITE if FileAccess.file_exists(PLAYTEST_LOG) else FileAccess.WRITE)
	if f == null:
		return
	f.seek_end()
	f.store_line(JSON.stringify(line))


## False for houses the demo does not have.
func in_build(h: HouseData) -> bool:
	return not demo or DEMO_HOUSES.has(h.id)
