class_name FurnitureShove
extends HouseEvent
## Moving furniture (HouseEventData kind &"shove"): the house pushes a lying
## item. It rattles (warning), then crawls, scraping, towards the stairwell of
## its storey, where it tumbles and breaks, or on the ground floor away from
## the crew. Countermeasure: grab it (a normal grab; whoever holds it ends the
## event). `target` = the item id; `spot` follows the item.

## Where the item crawls to (house x) and which way.
var _dest_x: float = 0.0
var _noise_acc: float = 0.0
var _speed: float = 0.0


func can_fix(_m: MoverState) -> bool:
	return false


func _choose_spot(sim: CarrySim) -> bool:
	var best: ItemState = null
	var best_score: float = INF
	for it: ItemState in sim.items:
		if it.delivered or it.is_held() or it.attached > 0.0 or not it.grounded or it.decoy or it.data.bonus or it.data.cushion:
			continue
		var near: float = INF
		for m: MoverState in sim.movers:
			if m.present:
				near = minf(near, m.pos.distance_to(it.base) + (0.0 if m.lane == it.lane else 150.0))
		if near < data.shove_min_distance:
			continue
		var dest: float = _stairwell_x(it, sim)
		# Prefer loot that can really fall (upstairs, near a stairwell), then
		# the most valuable, not too far from the crew.
		var score: float = near * 0.3 - it.data.price - (1000.0 if not is_nan(dest) else 0.0)
		if score < best_score:
			best_score = score
			best = it
	if best == null:
		return false
	target = best.id
	spot = best.base
	lane = best.lane
	_dest_x = _stairwell_x(best, sim)
	if not is_nan(_dest_x):
		# Past the top step: over the edge it goes.
		_dest_x += signf(_dest_x - best.base.x) * (best.data.length * 0.5 + 60.0)
	else:
		# Nowhere to fall: it crawls away from the nearest mover.
		var away: float = 1.0
		var nd: float = INF
		for m: MoverState in sim.movers:
			if m.present and m.pos.distance_to(best.base) < nd:
				nd = m.pos.distance_to(best.base)
				away = signf(best.base.x - m.pos.x) if best.base.x != m.pos.x else 1.0
		_dest_x = best.base.x + away * 400.0
	_speed = maxf(data.shove_speed, absf(_dest_x - best.base.x) / maxf(1.0, data.shove_seconds))
	return true


## The top of a flight on this item's storey and row (x), or NAN.
func _stairwell_x(it: ItemState, sim: CarrySim) -> float:
	var best: float = NAN
	var best_d: float = INF
	var flights: Array[PackedVector2Array] = sim.surfaces.stairs()
	var lanes: PackedInt32Array = sim.surfaces.stairs_lanes()
	for i: int in flights.size():
		var st: PackedVector2Array = flights[i]
		if lanes[i] != it.lane:
			continue
		# The flight's upper end lies on this item's floor.
		var top: Vector2 = st[0]
		for p: Vector2 in st:
			if p.y < top.y:
				top = p
		if absf(top.y - it.base.y) > 8.0:
			continue
		var d: float = absf(top.x - it.base.x)
		if d < best_d:
			best_d = d
			best = top.x
	return best


func _active_step(dt: float, sim: CarrySim) -> int:
	if target < 0 or target >= sim.items.size():
		return -1
	var it: ItemState = sim.items[target]
	spot = it.base
	lane = it.lane
	if it.delivered:
		return -1
	if it.is_held():
		# Caught: whoever holds it stopped it.
		for h: int in it.holders:
			if h >= 0:
				return h
	# It went over the edge (or down the flight): the house is done with it.
	var probe: float = it.base.y - sim.balance.step_up
	var under: WalkSurfaces.Hit = sim.surfaces.surface_at(it.base.x, probe, probe, it.lane)
	if not it.grounded or (under != null and under.stairs) or absf(it.base.x - _dest_x) < 6.0:
		return -1
	if it.grounded:
		it.vel.x = signf(_dest_x - it.base.x) * _speed
	_noise_acc += dt
	if _noise_acc >= 0.5:
		_noise_acc = 0.0
		events.append({"type": &"noise", "amount": data.shove_noise_per_sec * 0.5, "position": it.center, "loud": false, "kind": &"drag", "lane": it.lane})
		events.append({"type": &"scrape", "position": it.base})
	return KEEP_GOING
