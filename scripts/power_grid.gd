class_name PowerGrid
extends HouseEvent
## The power outage (HouseEventData kind &"outage"): the lamps flicker, the
## fuses blow at the fuse box (spot, fixed per house: HouseLayout.fuse_point),
## the rooms go dark (light()) and movers without a flashlight walk slower
## (walk_mul() -> CarrySim.dark_walk_mul) until someone resets the fuse box.


func _init(p_data: HouseEventData, p_index: int, p_fuse: Vector2, p_lane: int) -> void:
	super(p_data, p_index)
	spot = p_fuse
	lane = p_lane


func is_out() -> bool:
	return state == State.ACTIVE


## 1 = full light, data.dark_light while out; the warning flickers in the view.
func light() -> float:
	return data.dark_light if state == State.ACTIVE else 1.0


## Walk multiplier while the power is out (1 otherwise).
func walk_mul() -> float:
	return data.dark_walk_mul if state == State.ACTIVE else 1.0
