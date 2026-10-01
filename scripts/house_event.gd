class_name HouseEvent
extends RefCounted
## One house event while a shift runs (Phase 15A.3), pure, host side:
##
##   IDLE -> WARNING (warning_seconds; the scene flickers / rattles, toast)
##        -> ACTIVE (something is in the way at `spot`) -> DONE, when a mover
##           holds E at the spot for fix_seconds or active_seconds run out.
##
## `forced` (a night that starts with it) skips the trigger. Starts when
## `armed` (HouseEvents decides the order of the deck) and a
## trigger fits: a valuable delivery, a noise milestone or enough shift clock;
## never early, never near dawn, once per shift. Kinds override _choose_spot,
## _begin and _end (PowerGrid, DoorJam). Clients and replays only mirror the
## state (pack / set_state). `events` are for the scene layer:
##   house_event: index, phase (&"warn", &"start", &"end"), position, lane,
##                mover (who fixed it, -1 = by itself)   noise: like CarrySim

enum State { IDLE, WARNING, ACTIVE, DONE }
## Floats per event in pack().
const PACK: int = 5
## _active_step: the event goes on (else: -1 = it ended by itself, a mover id
## = that mover countered it).
const KEEP_GOING: int = -2

var data: HouseEventData
## Index in HouseData.events (identifies it in events and snapshots).
var index: int = 0
var state: State = State.IDLE
## May it start? (the deck arms one event at a time)
var armed: bool = false
## Seconds left of the warning or of the active phase.
var timer: float = 0.0
## Fix progress 0..1.
var progress: float = 0.0
## The mover fixing it right now (-1 = nobody).
var fixer: int = -1
## What the event is about: a door index for a jam (-1 = none / fixed spot).
var target: int = -1
## Where it happens: feet point and depth lane (the fuse box, the door).
var spot: Vector2 = Vector2.ZERO
var lane: int = 0
var events: Array[Dictionary] = []
## The best single delivery so far (a trigger).
var best_delivery: int = 0
## Seconds since the event ended (the deck waits before arming the next).
var since_done: float = 0.0


func _init(p_data: HouseEventData, p_index: int = 0) -> void:
	data = p_data
	index = p_index


func is_active() -> bool:
	return state == State.ACTIVE


func on_delivered(value: int) -> void:
	best_delivery = maxi(best_delivery, value)


## Can this mover work the spot: here, same row, hands free, on their feet.
func can_fix(m: MoverState) -> bool:
	return state == State.ACTIVE and data.fix_seconds > 0.0 and m.present and m.item == null \
			and m.stun <= 0.0 and not m.on_stairs and m.lane == lane \
			and absf(m.pos.x - spot.x) <= data.fix_radius and absf(m.pos.y - spot.y) < 40.0


var forced: bool = false

func triggered(elapsed: float, time_left: float, noise: float) -> bool:
	if forced:
		return true
	if elapsed < data.min_time or time_left < data.min_time_left:
		return false
	return best_delivery >= data.trigger_value or noise >= data.trigger_noise \
			or (data.trigger_time > 0.0 and elapsed >= data.trigger_time)


## Host step. `holding` says whether a mover holds E (local or remote input).
func step(dt: float, elapsed: float, time_left: float, noise: float, sim: CarrySim, holding: Callable) -> void:
	events.clear()
	match state:
		State.IDLE:
			if armed and triggered(elapsed, time_left, noise) and _choose_spot(sim):
				state = State.WARNING
				timer = data.warning_seconds
				_emit(&"warn")
		State.WARNING:
			timer -= dt
			if timer <= 0.0:
				state = State.ACTIVE
				timer = data.active_seconds
				_begin(sim)
				_emit(&"start")
				if data.start_noise > 0.0:
					events.append({"type": &"noise", "amount": data.start_noise, "position": spot, "loud": true, "kind": &"impact", "lane": lane})
		State.ACTIVE:
			fixer = -1
			var holders: int = 0
			for m: MoverState in sim.movers:
				if can_fix(m) and holding.call(m):
					holders += 1
					if fixer < 0:
						fixer = m.id
			# A job for two: one alone does not move it.
			if holders < data.fix_holders:
				fixer = -1
			if fixer >= 0:
				progress = minf(1.0, progress + dt / data.fix_seconds)
			elif data.fix_seconds > 0.0:
				progress = maxf(0.0, progress - dt * data.fix_decay / data.fix_seconds)
			if data.active_seconds > 0.0:
				timer -= dt
			var outcome: int = _active_step(dt, sim)
			if outcome != KEEP_GOING or progress >= 1.0 or (data.active_seconds > 0.0 and timer <= 0.0):
				var who: int = fixer if progress >= 1.0 else (outcome if outcome != KEEP_GOING else -1)
				state = State.DONE
				_end(sim)
				_emit(&"end", who)
				if who >= 0 and data.fix_noise > 0.0:
					events.append({"type": &"noise", "amount": data.fix_noise, "position": spot, "loud": true, "kind": &"impact", "lane": lane})
				fixer = -1
		State.DONE:
			since_done += dt


func _emit(phase: StringName, who: int = -1) -> void:
	events.append({"type": &"house_event", "index": index, "phase": phase, "position": spot, "lane": lane, "mover": who})


## Picks where it happens; false = not possible right now (try again later).
func _choose_spot(_sim: CarrySim) -> bool:
	return true


## Every host step while active (kinds that act over time).
func _active_step(_dt: float, _sim: CarrySim) -> int:
	return KEEP_GOING


func _begin(_sim: CarrySim) -> void:
	pass


func _end(_sim: CarrySim) -> void:
	pass


## Network / replay mirror: [state, timer, progress, fixer, target].
func pack() -> PackedFloat32Array:
	return PackedFloat32Array([float(state), timer, progress, float(fixer), float(target)])


## Mirrors the host (clients, replays); applies the world change on the way.
func set_state(p: PackedFloat32Array, sim: CarrySim, at: int = 0) -> void:
	if p.size() < at + PACK:
		return
	var was: State = state
	target = int(p[at + 4])
	if target >= 0:
		_choose_target(target)
	state = clampi(int(p[at]), 0, State.DONE) as State
	timer = p[at + 1]
	progress = p[at + 2]
	fixer = int(p[at + 3])
	if was != State.ACTIVE and state == State.ACTIVE:
		_begin(sim)
	elif was == State.ACTIVE and state != State.ACTIVE:
		_end(sim)


## A mirror learns the target from the host: set spot/lane from it.
func _choose_target(_t: int) -> void:
	pass
