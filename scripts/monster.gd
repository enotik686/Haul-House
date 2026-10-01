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
##   mimic         waits disguised as furniture (disguised); poke() from a
##                 grab that found no item bites the grabber; leaving, it
##                 turns back into furniture where it stands.
##   tidy          never catches: carries things left lying away from home
##                 back there (carrying), humming (event hum).
##   thief         goes for a mover alone with a tool and puts one of their
##                 tools back on the van rack (event stole); runs from light.

## LURK: inside the walls (unseen, harmless) until it comes out somewhere.
enum Mood { HUNT, DASH, SEARCH, TUNE, LURK }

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
## Mimic: asleep in disguise (furniture) at body.pos.
var disguised: bool = false
## Tidy: the item being carried home (null = none) and the hum timer.
var carrying: ItemState = null
var _hum: float = 0.0
## Hunt (MonsterData.hunts): the mover it hunts (-1 = none), seconds since
## it last heard or sensed them, and where that was.
var hunt_target: int = -1
var _contact: float = 0.0
var last_seen: Vector2 = Vector2.INF
var last_lane: int = 0
var _stomp: float = 0.0
var _creep: float = 0.0
## Thunder (a stormy night): seconds left it hears nothing.
var deaf: float = 0.0
var _mutter: float = 3.0
## The night gets worse: the house multiplies the chase speed by this (every
## wake so far adds GameBalance.rage_per_wake; the final rush more).
var rage: float = 1.0
## Ambush: seconds left inside the walls, where it will come out, and the
## room centres it can use (the spawn points of its wake).
var _lurk: float = 0.0
var emerge_at: Vector2 = Vector2.INF
var emerge_lane: int = 0
var _spawns: PackedVector2Array = PackedVector2Array()
var _spawn_lanes: PackedInt32Array = PackedInt32Array()
## Suspicion of a hiding spot (index into sim.hides, -1 = none), 0..1.5,
## and the seconds left sniffing at it (0 = not sniffing yet).
var suspect: int = -1
var suspicion: float = 0.0
var _sniff: float = 0.0


func _init(p_data: MonsterData, p_sim: CarrySim, p_nav: NavGraph, p_index: int = 0) -> void:
	data = p_data
	sim = p_sim
	nav = p_nav
	index = p_index
	body.id = -1 - p_index
	disguised = data.disguise


## `drop`: how much jumpier the house got (House: every wake lowers the
## threshold for the next one).
func can_wake(noise: float, drop: float = 0.0) -> bool:
	return not active and cooldown <= 0.0 and noise >= data.wake_noise - drop


## Appears at the spawn point farthest (by walking distance) from the nearest mover.
## `lanes` gives each spawn point's depth lane (missing = the front lane).
func wake(spawns: PackedVector2Array, lanes: PackedInt32Array = PackedInt32Array()) -> void:
	if not disguised:
		_spawns = spawns
		_spawn_lanes = lanes
	_lurk = 0.0
	if disguised:
		# A mimic comes to life where it stood as furniture.
		spawns = PackedVector2Array([body.pos])
		lanes = PackedInt32Array([body.lane])
		disguised = false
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
	hunt_target = -1
	_tune_timer = data.charm_rest_time
	wakes += 1
	events.append({"type": &"woke", "position": best, "monster": index})


## A sound somewhere in the house (after this monster's hearing multiplier).
## Only the blind hunter cares where sounds come from.
## `who` = the mover who made it (-1 = the house, an item): a hunter locks on.
func hear(amount: float, at: Vector2, lane: int = 0, who: int = -1) -> void:
	if deaf > 0.0:
		return
	if mood == Mood.LURK:
		return
	if active and data.hunts:
		_suspect_sound(amount, at, lane, who)
	if active and data.hunts and who >= 0 and amount >= data.hunt_hear_min and at.distance_to(body.pos) <= data.hunt_hear_radius:
		_hunt_contact(who, at, lane)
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
	deaf = maxf(0.0, deaf - dt)
	if cooldown > 0.0:
		cooldown -= dt
	if not active:
		return
	# Silence makes it lose interest.
	quiet = quiet + dt if noise < data.leave_noise else 0.0
	if quiet >= data.leave_time:
		active = false
		disguised = data.disguise
		hunt_target = -1
		_drop_carried()
		if mood == Mood.TUNE:
			events.append({"type": &"tune", "position": body.pos, "monster": index, "on": false})
		mood = Mood.HUNT
		events.append({"type": &"left", "position": body.pos, "monster": index})
		return

	if mood == Mood.LURK:
		_step_lurk(dt)
		return
	_step_hunt(dt)
	_step_tune(dt)
	var dir: int = 0
	var climb: bool = false
	var depth: int = 0
	var speed: float = data.chase_speed(noise) * rage
	if recoil > 0.0:
		recoil -= dt
		dir = dir_away
	elif mood == Mood.TUNE:
		dir = 0
	elif data.blind:
		var go: Dictionary = _suspect_goal(dt) if suspect >= 0 and hunt_target < 0 and suspicion >= 0.25 else _blind_goal(dt)
		dir = go["dir"]
		climb = go["climb"]
		depth = go.get("depth", 0)
		if mood == Mood.DASH:
			speed = data.dash_speed
		elif hunt_target >= 0:
			speed *= data.hunt_speed_mul
	elif data.tidy:
		var go: Dictionary = _tidy_goal(dt)
		dir = go["dir"]
		climb = go["climb"]
		depth = go.get("depth", 0)
	elif data.steals_tools:
		var go: Dictionary = _thief_goal()
		dir = go["dir"]
		climb = go["climb"]
		depth = go.get("depth", 0)
	else:
		# A hunter that has nobody yet prowls towards the nearest mover, slower;
		# it only catches once it has noticed them ("!", a growl).
		var target: MoverState = _nearest_mover() if (not data.hunts or hunt_target < 0) else null
		# (The statue keeps its unseen rush: that is its whole trick.)
		if data.hunts and hunt_target < 0 and not data.freeze_when_seen:
			speed *= data.prowl_speed_mul
		if data.hunts and hunt_target >= 0 and last_seen != Vector2.INF:
			speed *= data.hunt_speed_mul
			var hs: Dictionary = nav.next_step(body.pos, body.on_stairs, last_seen, false, body.lane, last_lane)
			dir = hs["dir"]
			climb = hs["climb"]
			depth = hs["depth"]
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

	_carry_along()
	# Searching or sniffing: it mutters (a whisper by it, scary and a tell).
	if not data.mutters.is_empty() and (mood == Mood.SEARCH or suspect >= 0):
		_mutter -= dt
		if _mutter <= 0.0:
			_mutter = data.mutter_interval * sim.rng.randf_range(0.8, 1.4)
			events.append({"type": &"mutter", "position": body.pos, "monster": index, "line": sim.rng.randi() % data.mutters.size()})
	# Creaking floorboards under a monster that is still looking (the hunt
	# stomps instead): the house tells you it moves.
	if hunt_target < 0 and dir != 0 and data.creep_interval > 0.0:
		_creep -= dt
		if _creep <= 0.0:
			_creep = data.creep_interval * sim.rng.randf_range(0.7, 1.3)
			events.append({"type": &"creep", "position": body.pos, "monster": index})
	if cooldown <= 0.0 and not data.tidy:
		for m: MoverState in sim.movers:
			if m.stun > 0.0 or not m.present or m.hidden or m.down or m.lane != body.lane:
				continue
			# A hunter only catches the one it noticed (never an unseen instant attack).
			if data.hunts and m.id != hunt_target:
				continue
			var d: Vector2 = (m.pos - body.pos).abs()
			if d.x < data.catch_reach.x and d.y < data.catch_reach.y:
				if data.steals_tools:
					if _steal(m):
						break
				else:
					_catch(m)
					break


## Mimic: puts it (asleep, disguised) at a spot in the house.
func disguise_at(at: Vector2, lane: int) -> void:
	body.pos = at
	body.lane = lane
	body.prev_x = at.x
	disguised = true


## A grab that found no item (CarrySim event grab_miss): if that was a
## disguised mimic, it wakes and bites the grabber at once.
func poke(m: MoverState, at: Vector2) -> void:
	if not disguised or active or m.lane != body.lane:
		return
	if absf(at.x - body.pos.x) > data.catch_reach.x + 20.0 or absf(at.y - body.pos.y) > data.catch_reach.y + 40.0:
		return
	wake(PackedVector2Array(), PackedInt32Array())
	events.append({"type": &"bite", "position": body.pos, "monster": index, "mover": m.id})
	_catch(m)


## Tidy: head for the carried item's home, or for the nearest thing lying far
## from its own home; pick it up there. Hums now and then.
func _tidy_goal(dt: float) -> Dictionary:
	var none: Dictionary = {"dir": 0, "climb": false}
	_hum -= dt
	if _hum <= 0.0:
		_hum = data.hum_interval
		events.append({"type": &"hum", "position": body.pos, "monster": index})
	if carrying != null and (carrying.is_held() or carrying.delivered):
		carrying = null
	var goal: Vector2
	var goal_lane: int
	if carrying != null:
		goal = carrying.home
		goal_lane = carrying.home_lane
		if absf(goal.x - body.pos.x) < 14.0 and absf(goal.y - body.pos.y) < 30.0 and body.lane == goal_lane:
			_drop_carried()
			return none
	else:
		var best: ItemState = _untidy()
		if best == null:
			return none
		if absf(best.base.x - body.pos.x) < 24.0 and absf(best.base.y - body.pos.y) < 30.0 and body.lane == best.lane:
			carrying = best
			events.append({"type": &"tidy", "position": body.pos, "monster": index, "item": best.id})
			return none
		goal = best.base
		goal_lane = best.lane
	var step_info: Dictionary = nav.next_step(body.pos, body.on_stairs, goal, false, body.lane, goal_lane)
	return {"dir": step_info["dir"], "climb": step_info["climb"], "depth": step_info["depth"]}


## The nearest thing lying far from its home (not in the van zone).
func _untidy() -> ItemState:
	var best: ItemState = null
	var best_d: float = INF
	for it: ItemState in sim.items:
		if it.delivered or it.decoy or it.is_held() or not it.grounded or it.attached > 0.0 or it.data.flee_speed > 0.0:
			continue
		if it.center.distance_to(it.home) < data.tidy_distance and it.lane == it.home_lane:
			continue
		if sim.delivery_zone.has_point(it.center):
			continue
		var d: float = nav.distance(body.pos, body.on_stairs, it.base, false, body.lane, it.lane)
		if d < best_d:
			best_d = d
			best = it
	return best


## The carried item rides above her hands.
func _carry_along() -> void:
	if carrying == null:
		return
	carrying.base = body.pos + Vector2(0.0, -30.0)
	carrying.lane = body.lane
	carrying.vel = Vector2.ZERO
	carrying.grounded = true
	carrying.angle = 0.0
	sim._layout_free(carrying)


func _drop_carried() -> void:
	if carrying == null:
		return
	carrying.base = body.pos
	carrying.grounded = false
	carrying = null


## Thief: go for a lonely mover with a tool; run from a flashlight.
func _thief_goal() -> Dictionary:
	var none: Dictionary = {"dir": 0, "climb": false}
	if sim.rack == null:
		return none
	var best: MoverState = null
	var best_d: float = INF
	for m: MoverState in sim.movers:
		if not m.present or m.hidden or m.down or m.stun > 0.0:
			continue
		var lit: bool = m.tool != null and m.tool.light_radius_mul > 1.0
		if data.fears_light and lit and m.lane == body.lane and absf(m.pos.x - body.pos.x) < data.light_fear_radius:
			# A flashlight near: away from it.
			return {"dir": -1 if m.pos.x > body.pos.x else 1, "climb": false}
		if sim.rack.count_of(m.id) == 0 or not _alone(m):
			continue
		var d: float = nav.distance(body.pos, body.on_stairs, m.pos, m.on_stairs, body.lane, m.lane)
		if d < best_d:
			best_d = d
			best = m
	if best == null:
		return _wander_goal()
	var step_info: Dictionary = nav.next_step(body.pos, body.on_stairs, best.pos, best.on_stairs, body.lane, best.lane)
	return {"dir": step_info["dir"], "climb": step_info["climb"], "depth": step_info["depth"]}


## Nothing to steal: wander from room to room (the wake spots) and play
## pranks now and then (MonsterData.prank_interval): a lying thing close by
## gets a shove, it giggles, and the house hears the clatter.
var _wander: Vector2 = Vector2.INF
var _wander_lane: int = 0
var _prank: float = 0.0

func _wander_goal() -> Dictionary:
	var none: Dictionary = {"dir": 0, "climb": false}
	if _spawns.is_empty():
		return none
	if _wander == Vector2.INF or (absf(_wander.x - body.pos.x) < 20.0 and absf(_wander.y - body.pos.y) < 40.0 and body.lane == _wander_lane):
		var k: int = sim.rng.randi() % _spawns.size()
		_wander = _spawns[k]
		_wander_lane = _spawn_lanes[k] if k < _spawn_lanes.size() else 0
	if data.prank_interval > 0.0:
		_prank -= 1.0 / 60.0
		if _prank <= 0.0:
			_prank = data.prank_interval * sim.rng.randf_range(0.7, 1.3)
			_prank_nearby()
	var step_info: Dictionary = nav.next_step(body.pos, body.on_stairs, _wander, false, body.lane, _wander_lane)
	if step_info["distance"] == INF:
		_wander = Vector2.INF
		return none
	return {"dir": step_info["dir"], "climb": step_info["climb"], "depth": step_info["depth"]}


func _prank_nearby() -> void:
	for it: ItemState in sim.items:
		if it.delivered or it.is_held() or it.lane != body.lane or it.attached > 0.0 or it.decoy:
			continue
		if absf(it.base.x - body.pos.x) > 160.0 or absf(it.base.y - body.pos.y) > 40.0:
			continue
		it.vel = Vector2(signf(it.base.x - body.pos.x) * 160.0, -140.0)
		it.grounded = false
		events.append({"type": &"prank", "position": it.center, "monster": index, "item": it.id})
		events.append({"type": &"noise", "amount": data.prank_noise, "position": it.center, "loud": true, "kind": &"impact", "lane": it.lane})
		return
	# Nothing to push: just the giggle.
	events.append({"type": &"prank", "position": body.pos, "monster": index, "item": -1})


func _alone(m: MoverState) -> bool:
	for o: MoverState in sim.movers:
		if o != m and o.present and o.lane == m.lane and o.pos.distance_to(m.pos) < data.lonely_radius:
			return false
	return true


## Thief: one of the mover's tools goes back on the van rack; then it vanishes
## for a while (like leaving). False when they had nothing to take.
func _steal(m: MoverState) -> bool:
	var hook: int = sim.rack.holders.find(m.id)
	if hook < 0:
		return false
	sim.rack.holders[hook] = -1
	sim.apply_gear(m)
	events.append({"type": &"stole", "position": body.pos, "monster": index, "mover": m.id, "tool": String(sim.rack.tools[hook].id)})
	active = false
	cooldown = data.attack_cooldown
	events.append({"type": &"left", "position": body.pos, "monster": index})
	return true


## Charm: the direction (-1, 0, 1) mover `m` is pulled while the tune plays.
## Pure function of the monster's state, so clients compute it for their own
## mover from snapshots.
func charm_dir(m: MoverState) -> int:
	if not active or mood != Mood.TUNE or data.charm_radius <= 0.0 or m.stun > 0.0 or not m.present or m.hidden or m.down:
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
			# Nothing here: now and then it slips into the walls (an ambush).
			if data.lurks and hunt_target < 0 and sim.rng.randf() < data.lurk_chance:
				_start_lurk()
		return none
	var step_info: Dictionary = nav.next_step(body.pos, body.on_stairs, goal, goal_stairs, body.lane, sound_lane)
	return {"dir": step_info["dir"], "climb": step_info["climb"], "depth": step_info["depth"]}


## Statue: a present, awake mover within look_range, roughly on its level,
## facing it.
func _is_seen() -> bool:
	for m: MoverState in sim.movers:
		if not m.present or m.hidden or m.down or m.stun > 0.0 or m.lane != body.lane:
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
		if not m.present or m.hidden or m.down:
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
	hunt_target = -1
	events.append({"type": &"caught", "mover": m.id, "position": m.pos, "fine": fine, "monster": index})
	events.append({"type": &"noise", "amount": data.catch_noise, "position": m.pos, "loud": true, "kind": &"catch", "lane": m.lane})
	# It hurts: at no health left the mover is down (CarrySim._knock_down).
	sim.hurt(m, data.hp_damage)


## A hunter noticed mover `who` at `at` (a sound or its senses): lock on (a
## growl the first time) and remember where.
func _hunt_contact(who: int, at: Vector2, lane: int) -> void:
	if who < 0 or who >= sim.movers.size():
		return
	var m: MoverState = sim.movers[who]
	if not m.present or m.hidden or m.down or m.stun > 0.0:
		return
	if hunt_target != who:
		hunt_target = who
		m.times_hunted += 1
		# A new target (a shout, a noise) pulls it off a spot it was sniffing.
		suspect = -1
		_sniff = 0.0
		_stomp = 0.0
		events.append({"type": &"hunt", "position": body.pos, "monster": index, "mover": who})
	_contact = 0.0
	last_seen = at
	last_lane = lane


## Can it sense this mover without a sound (close, same row, not hidden)?
func senses(m: MoverState) -> bool:
	return m.present and not m.hidden and not m.down and m.stun <= 0.0 and m.lane == body.lane \
			and absf(m.pos.x - body.pos.x) <= data.sense_radius and absf(m.pos.y - body.pos.y) < 90.0


## The hunt, every step: keep contact while it senses the target, lose them
## after lose_time without it (then search where it last had them), lock on
## to anyone it senses meanwhile; stomp as it comes (heard before it is seen).
func _step_hunt(dt: float) -> void:
	if not data.hunts or recoil > 0.0:
		return
	if suspect < 0:
		suspicion = maxf(0.0, suspicion - data.suspicion_decay * dt)
	if hunt_target < 0:
		for m: MoverState in sim.movers:
			if senses(m):
				_hunt_contact(m.id, m.pos, m.lane)
				break
		return
	var t: MoverState = sim.movers[hunt_target] if hunt_target < sim.movers.size() else null
	if t != null and senses(t):
		_contact = 0.0
		last_seen = t.pos
		last_lane = t.lane
	else:
		_contact += dt
	if t == null or not t.present or _contact >= data.lose_time:
		events.append({"type": &"lost", "position": body.pos, "monster": index, "mover": hunt_target})
		hunt_target = -1
		# Lost them right by a hiding spot: it smells a rat.
		if t != null and t.hidden and t.hide < sim.hides.size() and last_seen != Vector2.INF \
				and absf(float(sim.hides[t.hide]["x"]) - last_seen.x) < 150.0 and int(sim.hides[t.hide]["lane"]) == last_lane:
			_suspect_spot(t.hide, data.lost_suspicion)
		elif data.blind and last_seen != Vector2.INF:
			# Sniff around where it last had them.
			sound_at = last_seen
			sound_lane = last_lane
			_search = data.search_time * 2.0
			mood = Mood.HUNT
		return
	if data.blind:
		# The blind hunter follows its last contact, not a stale sound.
		sound_at = last_seen
		sound_lane = last_lane
		_search = data.search_time
	_stomp -= dt
	if _stomp <= 0.0:
		_stomp = data.stomp_interval
		events.append({"type": &"stomp", "position": body.pos, "monster": index})


## A sound while it hunts: from a hidden mover (their spot gets suspicious),
## or near an occupied spot (a crash beside a wardrobe: half as much).
func _suspect_sound(amount: float, at: Vector2, lane: int, who: int) -> void:
	if who >= 0 and who < sim.movers.size() and sim.movers[who].hidden:
		_suspect_spot(sim.movers[who].hide, amount * data.suspicion_per_noise)
		return
	for i: int in sim.hides.size():
		var h: Dictionary = sim.hides[i]
		if int(h["lane"]) != lane or absf(float(h["x"]) - at.x) > 150.0 or absf(float(h["y"]) - at.y) > 60.0:
			continue
		for m: MoverState in sim.movers:
			if m.hide == i:
				_suspect_spot(i, amount * data.suspicion_per_noise * 0.5)


func _suspect_spot(i: int, add: float) -> void:
	if i < 0 or i >= sim.hides.size() or hunt_target >= 0:
		return
	if suspect != i:
		# A new spot starts from what it adds (the old one is forgotten).
		suspect = i
		suspicion = 0.0
		_sniff = 0.0
	suspicion = minf(1.5, suspicion + add)


## Going to the suspicious spot, then sniffing at it: the warning (a snuffle,
## "?") and a short chance to react; then it pulls out whoever hides there if
## it is sure enough, or gives up.
func _suspect_goal(dt: float) -> Dictionary:
	var none: Dictionary = {"dir": 0, "climb": false}
	var h: Dictionary = sim.hides[suspect]
	var spot := Vector2(float(h["x"]), float(h["y"]))
	var lane: int = int(h["lane"])
	if absf(spot.x - body.pos.x) > 28.0 or absf(spot.y - body.pos.y) > 40.0 or body.lane != lane:
		var step_info: Dictionary = nav.next_step(body.pos, body.on_stairs, spot, false, body.lane, lane)
		return {"dir": step_info["dir"], "climb": step_info["climb"], "depth": step_info["depth"]}
	mood = Mood.SEARCH
	if _sniff <= 0.0:
		_sniff = data.sniff_time
		events.append({"type": &"sniff", "position": body.pos, "monster": index, "spot": suspect})
		return none
	_sniff -= dt
	if _sniff > 0.0:
		return none
	var inside: MoverState = null
	for m: MoverState in sim.movers:
		if m.hide == suspect:
			inside = m
	var spot_i: int = suspect
	suspect = -1
	_sniff = 0.0
	sound_at = Vector2.INF
	mood = Mood.HUNT
	if inside != null and suspicion >= data.suspicion_found:
		suspicion = 0.0
		sim.leave_hide(inside)
		hunt_target = inside.id
		events.append({"type": &"found", "position": body.pos, "monster": index, "mover": inside.id, "spot": spot_i})
		_catch(inside)
	else:
		suspicion *= 0.3
		events.append({"type": &"gave_up", "position": body.pos, "monster": index, "spot": spot_i})
	return none


## How scared mover `m` is of this monster (0..1): awake, in the row, close
## (fear_radius). The harmless tidy one scares nobody.
func fear_of(m: MoverState) -> float:
	if not active or data.tidy or mood == Mood.LURK or not m.present or m.down or m.lane != body.lane or absf(m.pos.y - body.pos.y) > 120.0:
		return 0.0
	return clampf(1.0 - absf(m.pos.x - body.pos.x) / maxf(1.0, data.fear_radius), 0.0, 1.0)


## Ambush: into the walls. It cannot be seen or catch anyone until it comes
## out (_step_lurk), in a room near the crew.
func _start_lurk() -> void:
	mood = Mood.LURK
	_lurk = data.lurk_time
	emerge_at = Vector2.INF
	sound_at = Vector2.INF
	events.append({"type": &"lurk", "position": body.pos, "monster": index})


## Inside the walls: counts down; emerge_warning seconds before the end it
## picks a room near the nearest mover it could reach (not the one they stand
## in: a room away, 250-800 px) and warns (the lamp there flickers).
func _step_lurk(dt: float) -> void:
	_lurk -= dt
	if emerge_at == Vector2.INF and _lurk <= data.emerge_warning:
		var target: MoverState = null
		for m: MoverState in sim.movers:
			if m.present and not m.down and not m.hidden and (target == null or m.pos.distance_to(body.pos) < target.pos.distance_to(body.pos)):
				target = m
		var best: int = -1
		var best_d: float = INF
		for i: int in _spawns.size():
			var lane: int = _spawn_lanes[i] if i < _spawn_lanes.size() else 0
			if target == null:
				best = i
				break
			var d: float = _spawns[i].distance_to(target.pos) + (0.0 if lane == target.lane else 120.0)
			if d < 250.0 or d > 800.0:
				continue
			if absf(d - 450.0) < best_d:
				best_d = absf(d - 450.0)
				best = i
		if best < 0:
			best = sim.rng.randi() % maxi(1, _spawns.size())
		if _spawns.is_empty():
			emerge_at = body.pos
			emerge_lane = body.lane
		else:
			emerge_at = _spawns[best]
			emerge_lane = _spawn_lanes[best] if best < _spawn_lanes.size() else 0
		events.append({"type": &"emerge_warn", "position": emerge_at, "lane": emerge_lane, "monster": index})
	if _lurk > 0.0:
		return
	body.pos = emerge_at if emerge_at != Vector2.INF else body.pos
	body.prev_x = body.pos.x
	body.lane = emerge_lane
	body.vel = Vector2.ZERO
	body.grounded = true
	body.on_stairs = false
	mood = Mood.HUNT
	emerge_at = Vector2.INF
	events.append({"type": &"emerge", "position": body.pos, "monster": index, "lane": body.lane})
