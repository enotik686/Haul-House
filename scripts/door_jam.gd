class_name DoorJam
extends HouseEvent
## A doorway between two rows slams and jams (HouseEventData kind &"jam"):
## movers cannot pass it (WalkSurfaces.jammed; monsters still can) until
## someone forces it open with E (fix_noise: it is loud) or active_seconds
## run out. It picks the doorway nearest to a mover carrying something (else
## to the crew), and prefers a doorway whose back room has another way in, so
## the house never closes every route for good.

var layout: HouseLayout
## The doorways of the layout (door indices match the sim's surfaces).
var _surf: WalkSurfaces
## The row behind the doorway (lane is the front one).
var back_lane: int = 1


func _init(p_data: HouseEventData, p_index: int, p_layout: HouseLayout) -> void:
	super(p_data, p_index)
	layout = p_layout
	_surf = layout.build_surfaces() if layout != null else null


func _choose_spot(sim: CarrySim) -> bool:
	var s: WalkSurfaces = sim.surfaces
	if s.door_count() == 0:
		return false
	var best: int = -1
	var best_score: float = INF
	for i: int in s.door_count():
		var d: Array = s.door(i)
		var p := Vector2(d[0], d[1])
		var near: float = INF
		for m: MoverState in sim.movers:
			if not m.present:
				continue
			# Somebody standing in the doorway: never shut it on them.
			if s.door_at(m.pos, m.lane) == i:
				near = INF
				break
			var w: float = 0.5 if m.item != null else 1.0
			if absf(m.pos.y - p.y) < 60.0:
				near = minf(near, absf(m.pos.x - p.x) * w)
			else:
				near = minf(near, (absf(m.pos.x - p.x) + 600.0) * w)
		if near == INF:
			continue
		# A back room with a single way in counts as farther (it stays forceable
		# from both sides and gives way by itself, so nobody is shut in for good).
		var score: float = near + (0.0 if _other_ways(i, s) else 450.0)
		if score < best_score:
			best_score = score
			best = i
	if best < 0:
		return false
	_choose_target(best)
	return true


func _choose_target(t: int) -> void:
	target = t
	if _surf == null or t >= _surf.door_count():
		return
	var d: Array = _surf.door(t)
	spot = Vector2(d[0], d[1])
	lane = mini(d[2], d[3])
	back_lane = maxi(d[2], d[3])


## Forced from either side: somebody shut in the back room can work it too.
func can_fix(m: MoverState) -> bool:
	return state == State.ACTIVE and data.fix_seconds > 0.0 and m.present and m.item == null \
			and m.stun <= 0.0 and not m.on_stairs and (m.lane == lane or m.lane == back_lane) \
			and absf(m.pos.x - spot.x) <= data.fix_radius and absf(m.pos.y - spot.y) < 40.0


## Another doorway leads into the same back room as door `i`.
func _other_ways(i: int, s: WalkSurfaces) -> bool:
	var d: Array = s.door(i)
	var back: int = maxi(d[2], d[3])
	var room: int = layout.room_at(Vector2(d[0], d[1]), back) if layout != null else -1
	if room < 0:
		return false
	for j: int in s.door_count():
		if j == i:
			continue
		var e: Array = s.door(j)
		if maxi(e[2], e[3]) == back and layout.room_at(Vector2(e[0], e[1]), back) == room:
			return true
	return false


func _begin(sim: CarrySim) -> void:
	if target >= 0:
		sim.surfaces.set_jammed(target, true)


func _end(sim: CarrySim) -> void:
	if target >= 0:
		sim.surfaces.set_jammed(target, false)
