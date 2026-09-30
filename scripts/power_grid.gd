class_name PowerGrid
extends RefCounted
## The house's power (Phase 15A.3, the first house event): pure, host side.
##
##   ON -> WARNING (lights flicker, wires crackle for warning_seconds)
##      -> OUT (fuses blown: rooms dark, movers without a flashlight slower,
##         CarrySim.dark_walk_mul) -> any mover holding E at the fuse box for
##         fix_seconds -> RESTORED (stays on for the rest of the shift).
##
## The outage starts after a valuable delivery or at a noise milestone, never
## early in the shift and never near dawn. Clients and replays only get the
## state (set_state); `events` are for the scene layer, like CarrySim.events:
##   outage_warn: position, lane      outage: position, lane (the breaker pops)
##   power_restored: mover, position, lane

enum State { ON, WARNING, OUT, RESTORED }

var data: HouseEventData
var state: State = State.ON
## Seconds left of the warning.
var timer: float = 0.0
## Fuse reset progress 0..1.
var progress: float = 0.0
## The mover resetting the fuse (-1 = nobody right now).
var fixer: int = -1
## The fuse box: feet point and depth lane.
var fuse: Vector2 = Vector2.ZERO
var fuse_lane: int = 0
var events: Array[Dictionary] = []
## Set by the scene when something worth a trigger was delivered.
var _best_delivery: int = 0


func _init(p_data: HouseEventData, p_fuse: Vector2, p_lane: int) -> void:
	data = p_data
	fuse = p_fuse
	fuse_lane = p_lane


func is_out() -> bool:
	return state == State.OUT


## 1 = full light, data.dark_light while out; the warning flickers in the view.
func light() -> float:
	return data.dark_light if state == State.OUT else 1.0


## Walk multiplier for CarrySim while the power is out (1 otherwise).
func walk_mul() -> float:
	return data.dark_walk_mul if state == State.OUT else 1.0


## A delivery worth `value` just landed in the van.
func on_delivered(value: int) -> void:
	_best_delivery = maxi(_best_delivery, value)


## A mover can work the fuse box: here, same row, hands free, on their feet.
func can_fix(m: MoverState) -> bool:
	return state == State.OUT and m.present and m.item == null and m.stun <= 0.0 \
			and not m.on_stairs and m.lane == fuse_lane \
			and absf(m.pos.x - fuse.x) <= data.fix_radius and absf(m.pos.y - fuse.y) < 40.0


## Host step. `elapsed` = shift clock seconds so far, `time_left` = until dawn;
## `holding` says whether a mover holds E (the scene knows local and remote input).
func step(dt: float, elapsed: float, time_left: float, noise: float, movers: Array[MoverState], holding: Callable) -> void:
	events.clear()
	match state:
		State.ON:
			if elapsed >= data.min_time and time_left >= data.min_time_left \
					and (_best_delivery >= data.trigger_value or noise >= data.trigger_noise):
				state = State.WARNING
				timer = data.warning_seconds
				events.append({"type": &"outage_warn", "position": fuse, "lane": fuse_lane})
		State.WARNING:
			timer -= dt
			if timer <= 0.0:
				state = State.OUT
				timer = 0.0
				events.append({"type": &"outage", "position": fuse, "lane": fuse_lane})
				events.append({"type": &"noise", "amount": data.pop_noise, "position": fuse, "loud": true, "kind": &"impact", "lane": fuse_lane})
		State.OUT:
			fixer = -1
			for m: MoverState in movers:
				if can_fix(m) and holding.call(m):
					fixer = m.id
					break
			if fixer >= 0:
				progress = minf(1.0, progress + dt / data.fix_seconds)
			else:
				progress = maxf(0.0, progress - dt * data.fix_decay / data.fix_seconds)
			if progress >= 1.0:
				state = State.RESTORED
				events.append({"type": &"power_restored", "mover": fixer, "position": fuse, "lane": fuse_lane})
				events.append({"type": &"noise", "amount": data.fix_noise, "position": fuse, "loud": true, "kind": &"impact", "lane": fuse_lane})
				fixer = -1


## Network / replay: the host's state as four floats.
func pack() -> PackedFloat32Array:
	return PackedFloat32Array([float(state), timer, progress, float(fixer)])


func set_state(p: PackedFloat32Array) -> void:
	if p.size() < 3:
		return
	state = clampi(int(p[0]), 0, State.RESTORED) as State
	timer = p[1]
	progress = p[2]
	fixer = int(p[3]) if p.size() > 3 else -1
