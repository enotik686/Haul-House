extends Node
## Top-level game flow: which screen is active, which house is being played,
## the last shift result. Holds the global GameBalance resource.

enum State { MENU, SHIFT, RESULTS }

const BALANCE_PATH: String = "res://resources/balance.tres"
const MAIN_MENU_SCENE: String = "res://scenes/main_menu/main_menu.tscn"
const RESULTS_SCENE: String = "res://scenes/results/results.tscn"
const LOBBY_SCENE: String = "res://scenes/lobby/lobby.tscn"

var balance: GameBalance
var state: State = State.MENU
var current_house: HouseData
var last_result: ShiftResult


func _ready() -> void:
	balance = load(BALANCE_PATH) as GameBalance
	assert(balance != null, "GameBalance missing at " + BALANCE_PATH)
	EventBus.shift_ended.connect(_on_shift_ended)


func start_shift(house: HouseData) -> void:
	get_tree().paused = false
	current_house = house
	state = State.SHIFT
	EventBus.shift_started.emit(house)
	if house.scene != null:
		get_tree().change_scene_to_packed(house.scene)


## Shows the results of `last_result`. Called by the house after the shift ends.
func show_results() -> void:
	state = State.RESULTS
	get_tree().paused = false
	get_tree().change_scene_to_file(RESULTS_SCENE)


func go_to_lobby() -> void:
	state = State.MENU
	get_tree().change_scene_to_file(LOBBY_SCENE)


func go_to_menu() -> void:
	get_tree().paused = false
	state = State.MENU
	current_house = null
	get_tree().change_scene_to_file(MAIN_MENU_SCENE)


func _on_shift_ended(result: ShiftResult) -> void:
	last_result = result
	state = State.RESULTS
	SaveManager.record_shift(result)
