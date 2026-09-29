extends Node
## Top-level game flow: which screen is active, which house is being played,
## the last shift result. Holds the global GameBalance resource.

enum State { MENU, SHIFT, RESULTS }

const BALANCE_PATH: String = "res://resources/balance.tres"
const CATALOG_PATH: String = "res://resources/catalog.tres"
const MAIN_MENU_SCENE: String = "res://scenes/main_menu/main_menu.tscn"
const RESULTS_SCENE: String = "res://scenes/results/results.tscn"
const LOBBY_SCENE: String = "res://scenes/lobby/lobby.tscn"
const GARAGE_SCENE: String = "res://scenes/garage/garage.tscn"
const REPLAY_SCENE: String = "res://scenes/replay/replay.tscn"

var balance: GameBalance
## Houses and tools on offer.
var catalog: Catalog
## Tools the local player brings (combined, from the company loadout; null = none).
var selected_tool: ToolData:
	get:
		return SaveManager.company().loadout()
## House picked in the menu (solo Play and the host's network start).
var selected_house: HouseData
var state: State = State.MENU
var current_house: HouseData
var last_result: ShiftResult
## Clip of the last shift's highlight (see Replay), empty if none.
var last_replay: Dictionary = {}
## Network shift: peer ids in mover order (seat 0 = host). Set by the host when
## it starts a shift and sent to clients with "start"; drop-ins append.
var seats: PackedInt32Array = PackedInt32Array()


func _ready() -> void:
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
	EventBus.steam_lobby_joined.connect(func(id: int, is_owner: bool) -> void:
		if not is_owner:
			NetService.join_steam(id))


func start_shift(house: HouseData) -> void:
	get_tree().paused = false
	current_house = house
	state = State.SHIFT
	SteamService.set_rich_presence("status", tr("В смене: %s") % tr(house.display_name))
	EventBus.shift_started.emit(house)
	if house.scene != null:
		get_tree().change_scene_to_packed(house.scene)


## Host: starts `house` for everyone in the session.
func start_net_shift(house: HouseData) -> void:
	seats = NetService.peer_ids()
	NetService.send(0, &"start", {"house": house.resource_path, "seats": seats}, true)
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
	get_tree().change_scene_to_file(GARAGE_SCENE)


func go_to_lobby() -> void:
	state = State.MENU
	get_tree().change_scene_to_file(LOBBY_SCENE)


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
		start_shift(load(data["house"]) as HouseData)


func _on_net_closed() -> void:
	SteamService.leave_lobby()
	if state != State.MENU:
		go_to_menu()


func _on_shift_ended(result: ShiftResult) -> void:
	last_result = result
	state = State.RESULTS
	SaveManager.record_shift(result)
	SteamService.on_shift_result(result)
