extends Node
## Scene-side owner of the shared noise level. Listens to EventBus.noise_emitted
## and republishes the level. Decay, creaks and the wake threshold arrive in
## Phase 3 as a pure NoiseModel that this node will drive.

var level: float = 0.0


func _ready() -> void:
	EventBus.noise_emitted.connect(_on_noise_emitted)


func reset() -> void:
	level = 0.0
	EventBus.noise_changed.emit(level)


func _on_noise_emitted(amount: float, _position: Vector2, _loud: bool) -> void:
	if amount <= 0.0:
		return
	level = minf(level + amount, GameManager.balance.noise_max)
	EventBus.noise_changed.emit(level)
