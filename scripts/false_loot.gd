class_name FalseLoot
extends HouseEvent
## False loot (HouseEventData kind &"lure"): a too-good copy of the house's
## most valuable item appears in a far room (House adds the hidden decoy
## ItemState at the start of the shift; `target` = its id). Its tells: it
## shimmers violet instead of loot yellow, too bright and too fast, and it
## whispers. Grab it and it shrieks (fix_noise, loud) and is gone; leave it and
## it fades after active_seconds. The countermeasure is noticing.

var layout: HouseLayout
var _whisper: float = 0.0


func _init(p_data: HouseEventData, p_index: int, p_layout: HouseLayout, decoy: int) -> void:
	super(p_data, p_index)
	layout = p_layout
	target = decoy


func can_fix(_m: MoverState) -> bool:
	return false


## The room farthest from the crew (never the one they stand in).
func _choose_spot(sim: CarrySim) -> bool:
	if target < 0 or target >= sim.items.size():
		return false
	var centers: PackedVector2Array = layout.room_centers()
	var lanes: PackedInt32Array = layout.room_lanes()
	var best: int = -1
	var best_d: float = -1.0
	for r: int in centers.size():
		var near: float = INF
		for m: MoverState in sim.movers:
			if m.present:
				near = minf(near, m.pos.distance_to(centers[r]) + (0.0 if m.lane == lanes[r] else 200.0))
		if near > best_d and near < INF:
			best_d = near
			best = r
	if best < 0:
		return false
	# A little off the middle, clear of the room's props on the walking line.
	spot = centers[best] + Vector2(-40.0, 0.0)
	lane = lanes[best]
	return true


func _begin(sim: CarrySim) -> void:
	if not sim.authority or target < 0 or target >= sim.items.size():
		return
	var it: ItemState = sim.items[target]
	it.delivered = false
	it.base = spot
	it.lane = lane
	it.home = spot
	it.home_lane = lane
	it.vel = Vector2.ZERO
	it.grounded = true
	it.angle = 0.0
	sim._layout_free(it)


func _end(sim: CarrySim) -> void:
	if not sim.authority or target < 0 or target >= sim.items.size():
		return
	var it: ItemState = sim.items[target]
	it.delivered = true
	it.holders = [-1, -1]


func _active_step(dt: float, sim: CarrySim) -> int:
	for e: Dictionary in sim.events:
		if e["type"] == &"decoy_grab" and e["item"] == target:
			return e["mover"]
	_whisper -= dt
	if _whisper <= 0.0:
		_whisper = 3.0
		events.append({"type": &"whisper", "position": spot, "lane": lane})
	return KEEP_GOING
