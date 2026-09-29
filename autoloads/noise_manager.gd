extends Node
## Scene-side owner of the shared noise level. Drives a pure NoiseModel:
## every EventBus.noise_emitted adds to it, decay and house creaks tick while
## a shift is running. Republishes the level via EventBus.noise_changed.

var model := NoiseModel.new()
var level: float:
	get:
		return model.level

var _active: bool = false
var _shift_time: float = 0.0
var _creak_points: PackedVector2Array = PackedVector2Array()
## The current house's monster decides how loud each kind of sound is to it.
var _monster: MonsterData


func _ready() -> void:
	model.configure(GameManager.balance, null)
	EventBus.noise_emitted.connect(_on_noise_emitted)
	EventBus.shift_ended.connect(func(_r: ShiftResult) -> void: _active = false)


## Called by the house scene when a shift starts. Creaks sound at one of
## `creak_points` (house coordinates).
func begin_shift(house: HouseData, creak_points: PackedVector2Array, rng_seed: int = 0) -> void:
	model.configure(GameManager.balance, house, rng_seed)
	_monster = house.monster if house != null else null
	_creak_points = creak_points
	_shift_time = 0.0
	_active = true
	EventBus.noise_changed.emit(model.level)


func end_shift() -> void:
	_active = false


func reset() -> void:
	model.set_level(0.0)
	EventBus.noise_changed.emit(model.level)


func set_level(value: float) -> void:
	model.set_level(value)
	EventBus.noise_changed.emit(model.level)


func _physics_process(delta: float) -> void:
	if not _active:
		return
	_shift_time += delta
	var before: float = model.level
	var creak: float = model.tick(delta, _shift_time)
	if creak > 0.0:
		var i: int = model.pick(_creak_points.size())
		var at: Vector2 = _creak_points[i] if i >= 0 else Vector2.ZERO
		EventBus.house_creaked.emit(at)
		EventBus.noise_emitted.emit(creak, at, true, &"creak")
	elif model.level != before:
		EventBus.noise_changed.emit(model.level)


func _on_noise_emitted(amount: float, _position: Vector2, loud: bool, kind: StringName) -> void:
	if amount <= 0.0:
		return
	model.add(amount * (_monster.hearing(kind) if _monster != null else 1.0), loud)
	EventBus.noise_changed.emit(model.level)
