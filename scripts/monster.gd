class_name MonsterSim
extends RefCounted
## Pure model of one monster (numbers and its trick from MonsterData). Asleep
## until the house wakes it; then it appears at the spawn point farthest from
## the movers, walks the floors and stairs (NavGraph) at a speed that grows
## with noise, catches movers it touches (stun, drop, fine) and leaves once
## the house stays quiet long enough. Uses CarrySim's movers, surfaces and
## walking rules; writes `events` for the scene layer:
##   woke: position, monster     left: position, monster
##   caught: mover, position, fine, monster
##   noise: amount, position, loud, kind
##   dash: position, monster     tune: position, monster, on
##
## Tricks (each monster has one, see MonsterData):
##   blind hunter  hunts sounds, not players: walks to the last sound it heard
##                 (hear()), dashes to a loud one; quiet players are invisible.
##   charm         stops and plays a tune; nearby movers walk to it against
##                 their will (charm_dir(), applied by the scene before the
##                 carry step, on every machine for its own movers).
##   statue        frozen while someone faces it, fast when nobody does; dims
##                 light circles around it (light_scale()).

enum Mood { HUNT, DASH, SEARCH, TUNE }

var data: MonsterData
var sim: CarrySim
var nav: NavGraph
## Index among the house's monsters (events carry it).
var index: int = 0
## The monster's body; not in sim.movers, so it never grabs items.
var body := MoverState.new()
var active: bool = false
var mood: Mood = Mood.HUNT
## Statue: someone is looking at it right now (it cannot move).
var seen: bool = false
## Seconds until the monster may attack (and wake) again.
var cooldown: float = 0.0
## Seconds left walking away after a catch.
var recoil: float = 0.0
var dir_away: int = 1
## How long the noise has been below data.leave_noise.
var quiet: float = 0.0
var wakes: int = 0
var catches: int = 0
var events: Array[Dictionary] = []

## Blind hunter: where the last heard sound came from (INF = nothing yet).
var sound_at: Vector2 = Vector2.INF
var sound_lane: int = 0
var _search: float = 0.0
## Charm: time left in the current tune / rest.
var _tune_timer: float = 0.0


func _init(p_data: MonsterData, p_sim: CarrySim, p_nav: NavGraph, p_index: int = 0) -> void:
	data = p_data
	sim = p_sim
	nav = p_nav
	index = p_index
	body.id = -1 - p_index


func can_wake(noise: float) -> bool:
	return not active and cooldown <= 0.0 and noise >= data.wake_noise


## Appears at the spawn point farthest (by walking distance) from the nearest mover.
## `lanes` gives each spawn point's depth lane (missing = the front lane).
func wake(spawns: PackedVector2Array, lanes: PackedInt32Array = PackedInt32Array()) -> void:
	var best: Vector2 = spawns[0] if not spawns.is_empty() else sim.respawn_point
	var best_lane: int = lanes[0] if not lanes.is_empty() else 0
	var best_d: float = -1.0
	for si: int in spawns.size():
		var spot: Vector2 = spawns[si]
		var spot_lane: int = lanes[si] if si < lanes.size() else 0
		var nearest: float = INF
		for m: MoverState in sim.movers:
			if not m.present:
				continue
			var d: float = nav.distance(spot, false, m.pos, m.on_stairs, spot_lane, m.lane)
			if d == INF:
				d = spot.distance_to(m.pos)
			nearest = minf(nearest, d)
		if nearest > best_d:
			best_d = nearest
			best = spot
			best_lane = spot_lane
	body.pos = best
	body.lane = best_lane
	body.prev_x = best.x
	body.vel = Vector2.ZERO
	body.grounded = true
	body.on_stairs = false
	active = true
	quiet = 0.0
	recoil = 0.0
	mood = Mood.HUNT
	sound_at = Vector2.INF
	_tune_timer = data.charm_rest_time
	wakes += 1
	events.append({"type": &"woke", "position": best, "monster": index})


## A sound somewhere in the house (after this monster's hearing multiplier).
## Only the blind hunter cares where sounds come from.
func hear(amount: float, at: Vector2, lane: int = 0) -> void:
	if not active or not data.blind or amount < data.hear_min:
		return
	sound_at = at
	sound_lane = lane
	_search = data.search_time
	if amount >= data.dash_trigger and recoil <= 0.0:
		if mood != Mood.DASH:
			events.append({"type": &"dash", "position": body.pos, "monster": index})
		mood = Mood.DASH
	elif mood != Mood.DASH:
		mood = Mood.HUNT


func step(dt: float, noise: float) -> void:
	events.clear()
	if cooldown > 0.0:
		cooldown -= dt
	if not active:
		return
	# Silence makes it lose interest.
	quiet = quiet + dt if noise < data.leave_noise else 0.0
	if quiet >= data.leave_time:
		active = false
		if mood == Mood.TUNE:
			events.append({"type": &"tune", "position": body.pos, "monster": index, "on": false})
		mood = Mood.HUNT
		events.append({"type": &"left", "position": body.pos, "monster": index})
		return

	_step_tune(dt)
	var dir: int = 0
	var climb: bool = false
	var depth: int = 0
	var speed: float = data.chase_speed(noise)
	if recoil > 0.0:
		recoil -= dt
		dir = dir_away
	elif mood == Mood.TUNE:
		dir = 0
	elif data.blind:
		var go: Dictionary = _blind_goal(dt)
		dir = go["dir"]
		climb = go["climb"]
		depth = go.get("depth", 0)
		if mood == Mood.DASH:
			speed = data.dash_speed
	else:
		var target: MoverState = _nearest_mover()
		if target != null:
			var step_info: Dictionary = nav.next_step(body.pos, body.on_stairs, target.pos, target.on_stairs, body.lane, target.lane)
			dir = step_info["dir"]
			climb = step_info["climb"]
			depth = step_info["depth"]
			# Some monsters are drawn to a flashlight.
			if target.tool != null and target.tool.light_radius_mul > 1.0:
				speed *= data.light_attraction

	if data.freeze_when_seen:
		seen = _is_seen()
		if seen:
			dir = 0
			depth = 0
		else:
			speed *= data.unseen_speed_mul

	body.climb = climb
	body.prev_x = body.pos.x
	body.vel.x = dir * speed
	if dir != 0:
		body.face = dir
	body.pos.x += body.vel.x * dt
	body.pos.x = sim.surfaces.clamp_x(body.prev_x, body.pos.x, body.pos.y, sim.balance.body_margin, body.lane)
	sim.walk_body(body, dt)
	# Doorways: monsters step through without a key.
	if depth != 0 and body.grounded and not body.on_stairs:
		var door: int = sim.surfaces.door_at(body.pos, body.lane)
		if door >= 0:
			body.lane = sim.surfaces.through(door, body.lane)

	if cooldown <= 0.0:
		for m: MoverState in sim.movers:
			if m.stun > 0.0 or not m.present or m.lane != body.lane:
				continue
			var d: Vector2 = (m.pos - body.pos).abs()
			if d.x < data.catch_reach.x and d.y < data.catch_reach.y:
				_catch(m)
				break


## Charm: the direction (-1, 0, 1) mover `m` is pulled while the tune plays.
## Pure function of the monster's state, so clients compute it for their own
## mover from snapshots.
func charm_dir(m: MoverState) -> int:
	if not active or mood != Mood.TUNE or data.charm_radius <= 0.0 or m.stun > 0.0 or not m.present:
		return 0
	var d: float = nav.distance(m.pos, m.on_stairs, body.pos, body.on_stairs, m.lane, body.lane)
	if d > data.charm_radius:
		return 0
	var step_info: Dictionary = nav.next_step(m.pos, m.on_stairs, body.pos, body.on_stairs, m.lane, body.lane)
	m.climb = m.climb or step_info["climb"] or step_info["depth"] > 0
	m.back = m.back or step_info["depth"] < 0
	return step_info["dir"]


## Writes the charm into movers' input (after players/bots set it, before the
## carry step). Only for movers simulated on this machine.
func apply_charm() -> void:
	if mood != Mood.TUNE:
		return
	for m: MoverState in sim.movers:
		if not m.simulated:
			continue
		var d: int = charm_dir(m)
		if d != 0:
			m.move = clampf(m.move * data.charm_resist + d * data.charm_pull, -1.0, 1.0)


## Statue: light circles near it fade (1 = no effect).
func light_scale(at: Vector2, lane: int = 0) -> float:
	if not active or data.light_kill_radius <= 0.0 or lane != body.lane or at.distance_to(body.pos) > data.light_kill_radius:
		return 1.0
	return data.light_kill_scale


func _step_tune(dt: float) -> void:
	if data.charm_radius <= 0.0 or recoil > 0.0:
		return
	_tune_timer -= dt
	if _tune_timer > 0.0:
		return
	if mood == Mood.TUNE:
		mood = Mood.HUNT
		_tune_timer = data.charm_rest_time
		events.append({"type": &"tune", "position": body.pos, "monster": index, "on": false})
	else:
		mood = Mood.TUNE
		_tune_timer = data.charm_play_time
		events.append({"type": &"tune", "position": body.pos, "monster": index, "on": true})


## Blind hunter: walk (or dash) to the last sound; sniff there; then wait.
func _blind_goal(dt: float) -> Dictionary:
	var none: Dictionary = {"dir": 0, "climb": false}
	if sound_at == Vector2.INF:
		return none
	var under: WalkSurfaces.Hit = sim.surfaces.surface_at(sound_at.x, sound_at.y - sim.balance.step_up, -INF, sound_lane)
	var goal: Vector2 = Vector2(sound_at.x, under.y) if under != null else sound_at
	var goal_stairs: bool = under != null and under.stairs
	if absf(goal.x - body.pos.x) < 12.0 and absf(goal.y - body.pos.y) < 40.0 and body.lane == sound_lane:
		mood = Mood.SEARCH
		_search -= dt
		if _search <= 0.0:
			sound_at = Vector2.INF
			mood = Mood.HUNT
		return none
	var step_info: Dictionary = nav.next_step(body.pos, body.on_stairs, goal, goal_stairs, body.lane, sound_lane)
	return {"dir": step_info["dir"], "climb": step_info["climb"], "depth": step_info["depth"]}


## Statue: a present, awake mover within look_range, roughly on its level,
## facing it.
func _is_seen() -> bool:
	for m: MoverState in sim.movers:
		if not m.present or m.stun > 0.0 or m.lane != body.lane:
			continue
		var d: Vector2 = body.pos - m.pos
		if absf(d.x) > data.look_range or absf(d.y) > 90.0:
			continue
		if d.x == 0.0 or signf(d.x) == float(m.face):
			return true
	return false


func _nearest_mover() -> MoverState:
	var best: MoverState = null
	var best_d: float = INF
	for m: MoverState in sim.movers:
		if not m.present:
			continue
		var d: float = nav.distance(body.pos, body.on_stairs, m.pos, m.on_stairs, body.lane, m.lane)
		if d < best_d:
			best_d = d
			best = m
	return best


func _catch(m: MoverState) -> void:
	var side: int = 1 if m.pos.x >= body.pos.x else -1
	if m.item != null:
		sim.release(m)
	m.stun = data.stun_time
	m.vel = Vector2(side * data.knockback.x, -data.knockback.y)
	m.grounded = false
	m.on_stairs = false
	var fine: int = mini(data.fine, sim.money)
	sim.money -= fine
	cooldown = data.attack_cooldown
	recoil = data.recoil_time
	dir_away = -side
	catches += 1
	m.times_caught += 1
	if mood == Mood.TUNE:
		_tune_timer = data.charm_rest_time
		events.append({"type": &"tune", "position": body.pos, "monster": index, "on": false})
	mood = Mood.HUNT
	sound_at = Vector2.INF
	events.append({"type": &"caught", "mover": m.id, "position": m.pos, "fine": fine, "monster": index})
	events.append({"type": &"noise", "amount": data.catch_noise, "position": m.pos, "loud": true, "kind": &"catch", "lane": m.lane})
