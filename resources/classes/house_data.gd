class_name HouseData
extends Resource
## One house: shift rules, item list, monster. Geometry lives in the house scene.

@export var id: StringName = &""
@export var display_name: String = ""
## Scene with floors, stairs, rooms and the van (Phase 2).
@export var scene: PackedScene
@export var monster: MonsterData

@export_group("Shift")
@export var shift_duration: float = 200.0
## Russian message id shown at the start of the shift: this house's rule.
@export_multiline var rule_text: String = ""
## Noise decays this much faster (or slower) here.
@export var noise_decay_mul: float = 1.0
## The company takes this house's contracts from this week on.
@export var min_week: int = 1

@export_group("Items")
## Items placed in the house; item_positions[i] is the floor point of items[i].
@export var items: Array[ItemData] = []
@export var item_positions: PackedVector2Array = PackedVector2Array()

@export_group("Creaks")
@export var creak_interval_min: float = 20.0
@export var creak_interval_max: float = 32.0
## Creak noise grows from start to end over the shift.
@export var creak_noise_start: float = 18.0
@export var creak_noise_end: float = 40.0
@export var first_creak_time: float = 22.0


func max_money() -> int:
	var total: int = 0
	for item: ItemData in items:
		total += item.price
	return total


func creak_noise(shift_time: float) -> float:
	var t: float = clampf(shift_time / shift_duration, 0.0, 1.0)
	return lerpf(creak_noise_start, creak_noise_end, t)
