class_name BotBrain
extends RefCounted
## Solo helper "Bob" (numbers in BotData). Pure: every step it reads CarrySim
## and writes input into its own MoverState, like a player would.
##   - Player picks up a 2-grip item: Bob runs to the free end and grabs it.
##   - Carrying together: he keeps his feet one bar length (x hold_spacing)
##     from the partner, measured along the real floor and stairs, so the item
##     tilts but does not tear on the stairs.
##   - Player lets go: Bob releases his end release_delay seconds later.
##   - Every trip_interval he trips: freezes, makes a loud thud.
##   - "Bob, come here" (summon()) or player far away: he walks over.
##   - He never picks items up on his own.
## Events: noise (amount, position, loud), trip (position), say (text).

## Step used when walking the floor to find the holding spot.
const SAMPLE_STEP: float = 4.0

var data: BotData
var sim: CarrySim
var nav: NavGraph
var body: MoverState
## The mover Bob helps (the player).
var partner: MoverState
var stumbles: int = 0
## Speech bubble for the view.
var bubble: String = ""
var bubble_time: float = 0.0
var events: Array[Dictionary] = []
## The house's monsters (House sets them): Bob distracts one sniffing at the
## player's hiding spot and hides when one hunts him.
var monsters: Array[MonsterSim] = []
var _shout_cd: float = 0.0
## The shift's house events (House sets them): Bob lends a hand with a job
## for two (a rubble the player is holding E at).
var house_events: HouseEvents
var _safe: float = 0.0

## -1 / 1: which side of the partner Bob holds the item on.
var _side: int = -1
var _lonely: float = 0.0
var _trip_timer: float = 0.0
var _freeze: float = 0.0
var _call: float = 0.0
var _grab_cooldown: bool = false
var _door_press: bool = false
var _rng := RandomNumberGenerator.new()


func _init(p_data: BotData, p_sim: CarrySim, p_nav: NavGraph, p_body: MoverState, p_partner: MoverState, rng_seed: int = 0) -> void:
	data = p_data
	sim = p_sim
	nav = p_nav
	body = p_body
	partner = p_partner
	_rng.seed = rng_seed if rng_seed != 0 else randi()
	_trip_timer = _next_trip()


## "Bob, come here!"
func summon() -> void:
	_call = data.call_time
	_say("Бегу!", 1.0)


func think(dt: float) -> void:
	events.clear()
	body.move = 0.0
	body.pace = data.call_pace if _call > 0.0 and body.item == null else data.pace
	body.climb = false
	body.back = false
	body.jump = false
	# Grab is edge-triggered: never hold it two steps in a row.
	body.grab = false
	if bubble_time > 0.0:
		bubble_time -= dt
		if bubble_time <= 0.0:
			bubble = ""
	if _call > 0.0:
		_call -= dt
	if body.stun > 0.0:
		return
	if body.down:
		return
	_shout_cd = maxf(0.0, _shout_cd - dt)
	if _react_to_monsters(dt):
		return
	if _help_with_job():
		return
	# The player is out cold: drop everything and drag them to the van.
	if partner.down or body.dragging >= 0:
		_rescue()
		return
	if _freeze > 0.0:
		_freeze -= dt
		return

	if body.item != null:
		_think_carrying(dt)
		return
	_lonely = 0.0

	# Partner holds one end of a 2-grip item: go take the other.
	var pi: ItemState = partner.item
	if pi != null and pi.data.grips == 2 and pi.holders[1 - partner.grip] < 0:
		_go_take(pi, 1 - partner.grip)
		return

	var far: float = nav.distance(body.pos, body.on_stairs, partner.pos, partner.on_stairs, body.lane, partner.lane)
	if _call > 0.0 or far > data.follow_far:
		# Near but behind a wall (another row of rooms) is not near.
		if far > data.follow_near or body.lane != partner.lane:
			_walk_to(partner.pos, partner.on_stairs, partner.lane)


func _think_carrying(dt: float) -> void:
	var it: ItemState = body.item
	if it.data.grips != 2:
		return
	var other: int = it.holders[1 - body.grip]
	if other < 0:
		# Partner let go: hold on a moment, then drop it too.
		_lonely += dt
		if _lonely > data.release_delay:
			body.grab = true
			_lonely = 0.0
		return
	_lonely = 0.0

	# Panic: a monster right there and Bob lets go of his end.
	if body.fear >= data.panic_fear and _rng.randf() < data.panic_chance * dt:
		_say("А-а-а, бросаю!", 1.4)
		body.grab = true
		_lonely = 0.0
		return
	_trip_timer -= dt
	if _trip_timer <= 0.0:
		_trip_timer = _next_trip()
		_freeze = data.trip_pause
		stumbles += 1
		body.noise_made += data.trip_noise
		var at: Vector2 = body.pos + Vector2(0.0, -30.0)
		_say("Ой!", 1.2)
		events.append({"type": &"trip", "position": at})
		events.append({"type": &"noise", "amount": data.trip_noise, "position": at, "loud": true, "kind": &"bump", "lane": body.lane})
		return

	var mate: MoverState = sim.movers[other]
	var spot: Dictionary = hold_spot(mate, _side, it.data.ideal_grip_spacing(sim.balance) * data.hold_spacing)
	var target: Vector2 = spot["pos"]
	if absf(target.x - body.pos.x) > 5.0 or (spot["stairs"] as bool) != body.on_stairs:
		_walk_to(target, spot["stairs"], mate.lane)


## Where Bob's feet should be: walk the floor/stairs from the partner's feet
## towards `side` until the straight distance reaches `spacing`. Stairs are
## followed only if one of the two already uses them (see WalkSurfaces).
## Returns {"pos": Vector2, "stairs": bool}.
func hold_spot(mate: MoverState, side: int, spacing: float) -> Dictionary:
	var stairs_ok: bool = mate.on_stairs or body.on_stairs
	var p: Vector2 = mate.pos
	var on: bool = mate.on_stairs
	var dx: float = SAMPLE_STEP
	while dx <= spacing * 1.8:
		var x: float = mate.pos.x + side * dx
		var probe: float = p.y - sim.balance.step_up * 0.5
		var s: WalkSurfaces.Hit = sim.surfaces.surface_at(x, probe, -INF if stairs_ok else INF, mate.lane)
		if s == null or s.y - p.y > sim.balance.snap_down:
			break
		p = Vector2(x, s.y)
		on = s.stairs
		if p.distance_to(mate.pos) >= spacing:
			break
		dx += SAMPLE_STEP
	return {"pos": p, "stairs": on}


func _go_take(it: ItemState, grip: int) -> void:
	var g: Vector2 = sim.grip_pos(it, grip)
	var reach: Vector2 = body.pos + Vector2(0.0, -sim.balance.reach_height)
	_say("Иду!", 0.4)
	if reach.distance_to(g) < data.grab_reach and body.lane == it.lane:
		if not _grab_cooldown:
			body.grab = true
			_side = 1 if g.x >= partner.pos.x else -1
		_grab_cooldown = not _grab_cooldown
		return
	# The floor (or stairs) right under the free grip.
	var under: WalkSurfaces.Hit = sim.surfaces.surface_at(g.x, g.y, -INF, it.lane)
	if under == null:
		return
	_walk_to(Vector2(g.x, under.y), under.stairs, it.lane)


func _walk_to(target: Vector2, target_stairs: bool, target_lane: int = 0) -> void:
	var step: Dictionary = nav.next_step(body.pos, body.on_stairs, target, target_stairs, body.lane, target_lane)
	body.move = step["dir"]
	body.climb = step["climb"] or (target_stairs and not body.on_stairs)
	# The stairs are at the back of the room: at the foot, walk in to them
	# first; on the way to the foot stay on the walking line (under the flight).
	if body.climb and not body.on_stairs and body.depth < HouseLayout.STAIR_BAND - 0.1:
		if sim.surfaces.stairs_foot_near(body.pos, 12.0, body.lane) != null:
			body.move = 0.0
		else:
			body.climb = false
	if step["depth"] != 0:
		# Hold W / S: walk into the doorway and through it.
		body.climb = step["depth"] > 0
		body.back = step["depth"] < 0
	# Otherwise walk on the walking line (clear of furniture).
	if step["depth"] == 0 and not body.on_stairs and not body.climb:
		body.back = body.depth > 0.05
	# Somebody in the way on the walking line (bodies are solid): step round
	# them, in front (S) or behind (W) whichever side is freer.
	var in_way: MoverState = _body_ahead()
	if in_way != null and step["depth"] == 0 and not body.on_stairs:
		# They stand back in the room: pass in front of them; else go behind.
		var pass_front: bool = in_way.depth >= 0.15 or body.depth <= in_way.depth
		body.back = pass_front
		body.climb = not pass_front and sim.surfaces.stairs_foot_near(body.pos, 40.0, body.lane) == null
	if step["dir"] == 0 and step["depth"] == 0 and absf(target.x - body.pos.x) > 1.0:
		# Same segment but inside the arrive margin: creep the last pixels.
		body.move = signf(target.x - body.pos.x) * 0.5


## A job for two the player is working at (holding E): Bob comes and holds
## E there too. True = the step is taken care of.
func _help_with_job() -> bool:
	if house_events == null or partner.down:
		return false
	for r: HouseEvent in house_events.runners:
		if not r.is_active() or r.data.fix_holders < 2 or not r.can_fix(partner):
			continue
		if body.item != null:
			body.grab = not _grab_cooldown
			_grab_cooldown = not _grab_cooldown
			return true
		if r.can_fix(body):
			_say("Взяли! Раз-два!", 0.5)
			body.grab = true
			return true
		_say("Иду помогать!", 0.5)
		body.pace = 1.0
		_walk_to(r.spot + Vector2(30.0 * signf(body.pos.x - r.spot.x if body.pos.x != r.spot.x else 1.0), 0.0), false, r.lane)
		return true
	return false


## The player is down: let go of any load, get to them, take them by the
## collar (E) and walk them into the van's drop zone, where they come to.
func _rescue() -> void:
	body.pace = 1.0
	if body.dragging >= 0:
		_say("Держись, несу к фургону!", 0.5)
		var zone: Rect2 = sim.delivery_zone
		_walk_to(Vector2(zone.get_center().x, sim.respawn_point.y), false, sim.delivery_lane)
		return
	if body.item != null:
		body.grab = not _grab_cooldown
		_grab_cooldown = not _grab_cooldown
		return
	if body.lane == partner.lane and absf(partner.pos.x - body.pos.x) < sim.balance.drag_reach * 0.8 and absf(partner.pos.y - body.pos.y) < 40.0:
		body.grab = not _grab_cooldown
		_grab_cooldown = not _grab_cooldown
		return
	_say("Иду на помощь!", 0.5)
	_walk_to(partner.pos, partner.on_stairs, partner.lane)


## Monsters: a shout to draw one sniffing at the player's hiding spot (it
## turns to Bob), then Bob hides himself while one hunts him, and comes out
## once nothing has hunted or sniffed at him for a few seconds. True = the
## step is taken care of.
func _react_to_monsters(dt: float) -> bool:
	var hunted: bool = false
	var sniffed: bool = false
	for ms: MonsterSim in monsters:
		if not ms.active:
			continue
		hunted = hunted or ms.hunt_target == body.id
		sniffed = sniffed or (body.hidden and ms.suspect == body.hide)
		if partner.hidden and ms.suspect == partner.hide and ms.hunt_target < 0 and _shout_cd <= 0.0 and not body.hidden:
			_shout_cd = sim.balance.bob_shout_cooldown
			_say("Эй! Я здесь!", 1.6)
			body.noise_made += sim.balance.shout_noise
			events.append({"type": &"noise", "amount": sim.balance.shout_noise, "position": body.pos, "loud": true, "kind": &"voice", "lane": body.lane, "mover": body.id})
	if body.hidden:
		_safe = 0.0 if hunted or sniffed else _safe + dt
		if _safe > 4.0:
			_safe = 0.0
			body.grab = true
		return true
	if not hunted and body.item == null and not partner.down:
		# An awake monster close by in this row: freeze and keep quiet.
		for ms: MonsterSim in monsters:
			if ms.active and ms.mood != MonsterSim.Mood.LURK and ms.body.lane == body.lane and absf(ms.body.pos.x - body.pos.x) < 260.0 and absf(ms.body.pos.y - body.pos.y) < 80.0:
				_say("Замираю…", 0.6)
				return true
	if not hunted or body.item != null or partner.down:
		return false
	# Hunted with empty hands: the nearest hiding spot, E there.
	var best: int = -1
	var best_d: float = 900.0
	for i: int in sim.hides.size():
		var h: Dictionary = sim.hides[i]
		if int(h["lane"]) != body.lane or absf(float(h["y"]) - body.pos.y) > 30.0:
			continue
		var d: float = absf(float(h["x"]) - body.pos.x)
		if d < best_d and not sim._hide_taken(i, body):
			best_d = d
			best = i
	if best < 0:
		# Nowhere to hide: run from it (it loses you out of reach).
		_say("Бегу!", 0.6)
		body.pace = 1.0
		for ms: MonsterSim in monsters:
			if ms.active and ms.hunt_target == body.id:
				body.move = 1.0 if body.pos.x >= ms.body.pos.x else -1.0
		return true
	_say("Прячусь!", 0.6)
	body.pace = 1.0
	if sim.hide_near(body) == best:
		body.grab = not _grab_cooldown
		_grab_cooldown = not _grab_cooldown
		return true
	_walk_to(Vector2(float(sim.hides[best]["x"]), float(sim.hides[best]["y"])), false, body.lane)
	return true


## A line said on request (a player's "Тсс!" makes Bob whisper back).
func react(text: String, time: float) -> void:
	_say(text, time)


func _next_trip() -> float:
	return _rng.randf_range(data.trip_interval_min, data.trip_interval_max)


## Bubble texts are Russian message ids; the view translates them.
func _say(text: String, time: float) -> void:
	if bubble != text:
		events.append({"type": &"say", "text": text})
	bubble = text
	bubble_time = time


## A mover standing right ahead of Bob on his walking line (-> step round it).
func _body_ahead() -> MoverState:
	if body.move == 0.0:
		return null
	var r: float = sim.balance.body_radius
	for m: MoverState in sim.movers:
		if m == body or not m.present or m.down or m.hidden or m.lane != body.lane or m.on_stairs:
			continue
		if body.item != null and m.item == body.item:
			continue
		var dx: float = (m.pos.x - body.pos.x) * signf(body.move)
		if dx > 0.0 and dx < r * 2.6 and absf(m.pos.y - body.pos.y) < 30.0 \
				and absf(m.depth - body.depth) * CarrySim.DEPTH_PX < r * 2.0:
			return m
	return null
