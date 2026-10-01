class_name HouseEvents
extends RefCounted
## The shift's deck of house events (Phase 15A.3), pure. One runner per entry
## of HouseData.events (same order, so snapshots and clips line up); a seeded
## draw decides which events_per_shift of them play this shift and in which
## order. Only one is armed at a time, the next one gap_seconds after the
## previous ended. Host steps it; clients and replays mirror pack().

var runners: Array[HouseEvent] = []
## Runner indices in play order this shift (the drawn deck).
var deck: PackedInt32Array = PackedInt32Array()
## Seconds between one event ending and the next being armed.
var gap_seconds: float = 30.0
var events: Array[Dictionary] = []
var _next: int = 0


## Builds the runners for a house; `draw_seed` shuffles the deck.
## `decoy` = the hidden false-loot item id (House adds it; -1 = none).
func setup(house: HouseData, draw_seed: int, decoy: int = -1) -> void:
	for i: int in house.events.size():
		var ev: HouseEventData = house.events[i]
		if ev == null:
			continue
		match ev.kind:
			&"outage":
				runners.append(PowerGrid.new(ev, runners.size(), house.layout.fuse_point(), house.layout.fuse_lane()))
			&"shove":
				runners.append(FurnitureShove.new(ev, runners.size()))
			&"lure":
				runners.append(FalseLoot.new(ev, runners.size(), house.layout, decoy))
			&"rubble":
				runners.append(StairRubble.new(ev, runners.size(), house.layout))
			&"jam":
				runners.append(DoorJam.new(ev, runners.size(), house.layout))
			_:
				push_warning("unknown house event kind %s" % ev.kind)
	var order := PackedInt32Array()
	for i: int in runners.size():
		order.append(i)
	var rng := RandomNumberGenerator.new()
	rng.seed = draw_seed
	for i: int in range(order.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var t: int = order[i]
		order[i] = order[j]
		order[j] = t
	deck = order.slice(0, clampi(house.events_per_shift, 0, order.size()))
	_arm()


func _arm() -> void:
	if _next < deck.size():
		runners[deck[_next]].armed = true


## The outage runner (null if the house has none).
func power() -> PowerGrid:
	for r: HouseEvent in runners:
		if r is PowerGrid:
			return r
	return null


func active() -> Array[HouseEvent]:
	var out: Array[HouseEvent] = []
	for r: HouseEvent in runners:
		if r.state == HouseEvent.State.WARNING or r.state == HouseEvent.State.ACTIVE:
			out.append(r)
	return out


func on_delivered(value: int) -> void:
	for r: HouseEvent in runners:
		r.on_delivered(value)


func step(dt: float, elapsed: float, time_left: float, noise: float, sim: CarrySim, holding: Callable) -> void:
	events.clear()
	for r: HouseEvent in runners:
		r.step(dt, elapsed, time_left, noise, sim, holding)
		events.append_array(r.events)
	# The next card once the current one is over and the house caught its breath.
	if _next < deck.size():
		var cur: HouseEvent = runners[deck[_next]]
		if cur.state == HouseEvent.State.DONE and cur.since_done >= gap_seconds:
			_next += 1
			_arm()


func pack() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for r: HouseEvent in runners:
		out.append_array(r.pack())
	return out


func set_state(p: PackedFloat32Array, sim: CarrySim) -> void:
	for i: int in runners.size():
		runners[i].set_state(p, sim, i * HouseEvent.PACK)
