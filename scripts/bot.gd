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
	if step["dir"] == 0 and step["depth"] == 0 and absf(target.x - body.pos.x) > 1.0:
		# Same segment but inside the arrive margin: creep the last pixels.
		body.move = signf(target.x - body.pos.x) * 0.5


## The player is down: let go of any load, get to them, take them by the
## collar (E) and walk them into the van's drop zone, where they come to.
func _rescue() -> void:
	body.pace = 1.0
	if body.dragging >= 0:
		_say("Держись, тащу к фургону!", 0.5)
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
