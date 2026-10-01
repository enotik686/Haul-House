class_name StairRubble
extends HouseEvent
## A wardrobe crashes down across a flight of stairs (HouseEventData kind
## &"rubble"): movers cannot use that flight (WalkSurfaces.closed_stairs;
## monsters still climb over it) until two of them hold E at its foot
## together (fix_holders 2), or it gives way after active_seconds. Picks the
## flight whose foot is nearest the crew. `target` = the flight index.

var layout: HouseLayout
var _surf: WalkSurfaces


func _init(p_data: HouseEventData, p_index: int, p_layout: HouseLayout) -> void:
	super(p_data, p_index)
	layout = p_layout
	_surf = layout.build_surfaces() if layout != null else null


func _choose_spot(sim: CarrySim) -> bool:
	var flights: Array[PackedVector2Array] = sim.surfaces.stairs()
	var lanes: PackedInt32Array = sim.surfaces.stairs_lanes()
	var best: int = -1
	var best_d: float = INF
	for i: int in flights.size():
		var foot: Vector2 = _foot(flights[i])
		for m: MoverState in sim.movers:
			if not m.present or m.down:
				continue
			var d: float = m.pos.distance_to(foot) + (0.0 if m.lane == lanes[i] else 300.0)
			if d < best_d:
				best_d = d
				best = i
	if best < 0:
		return false
	_choose_target(best)
	return true


func _choose_target(t: int) -> void:
	target = t
	if _surf == null or t >= _surf.stairs().size():
		return
	var seg: PackedVector2Array = _surf.stairs()[t]
	var foot: Vector2 = _foot(seg)
	var top: Vector2 = seg[0] if seg[0].y < seg[1].y else seg[1]
	# The heap lies on the first steps; you work at it from the foot.
	spot = foot + Vector2(signf(top.x - foot.x) * 20.0, 0.0)
	lane = _surf.stairs_lanes()[t]


static func _foot(seg: PackedVector2Array) -> Vector2:
	var foot: Vector2 = seg[0]
	for p: Vector2 in seg:
		if p.y > foot.y:
			foot = p
	return foot


func _begin(sim: CarrySim) -> void:
	if target >= 0:
		sim.surfaces.closed_stairs[target] = true


func _end(sim: CarrySim) -> void:
	if target >= 0:
		sim.surfaces.closed_stairs.erase(target)
