class_name MonsterSim
extends RefCounted
## Pure model of the monster (numbers from MonsterData). Asleep until the
## house wakes it; then it appears at the spawn point farthest from the movers,
## walks the floors and stairs (NavGraph) towards the nearest mover at a speed
## that grows with noise, catches movers it touches (stun, drop, fine) and
## leaves once the house stays quiet long enough. Uses CarrySim's movers,
## surfaces and walking rules; writes `events` for the scene layer:
##   woke: position     left: position
##   caught: mover, position, fine
##   noise: amount, position, loud

var data: MonsterData
var sim: CarrySim
var nav: NavGraph
## The monster's body; not in sim.movers, so it never grabs items.
var body := MoverState.new()
var active: bool = false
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


func _init(p_data: MonsterData, p_sim: CarrySim, p_nav: NavGraph) -> void:
	data = p_data
	sim = p_sim
	nav = p_nav
	body.id = -1


func can_wake(noise: float) -> bool:
	return not active and cooldown <= 0.0 and noise >= data.wake_noise


## Appears at the spawn point farthest (by walking distance) from the nearest mover.
func wake(spawns: PackedVector2Array) -> void:
	var best: Vector2 = spawns[0] if not spawns.is_empty() else sim.respawn_point
	var best_d: float = -1.0
	for spot: Vector2 in spawns:
		var nearest: float = INF
		for m: MoverState in sim.movers:
			var d: float = nav.distance(spot, false, m.pos, m.on_stairs)
			if d == INF:
				d = spot.distance_to(m.pos)
			nearest = minf(nearest, d)
		if nearest > best_d:
			best_d = nearest
			best = spot
	body.pos = best
	body.prev_x = best.x
	body.vel = Vector2.ZERO
	body.grounded = true
	body.on_stairs = false
	active = true
	quiet = 0.0
	recoil = 0.0
	wakes += 1
	events.append({"type": &"woke", "position": best})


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
		events.append({"type": &"left", "position": body.pos})
		return

	var dir: int = 0
	var climb: bool = false
	var speed: float = data.chase_speed(noise)
	if recoil > 0.0:
		recoil -= dt
		dir = dir_away
	else:
		var target: MoverState = _nearest_mover()
		if target != null:
			var step_info: Dictionary = nav.next_step(body.pos, body.on_stairs, target.pos, target.on_stairs)
			dir = step_info["dir"]
			climb = step_info["climb"]
			# Some monsters are drawn to a flashlight.
			if target.tool != null and target.tool.light_radius_mul > 1.0:
				speed *= data.light_attraction

	# Louder house, faster monster.
	body.climb = climb
	body.prev_x = body.pos.x
	body.vel.x = dir * speed
	if dir != 0:
		body.face = dir
	body.pos.x += body.vel.x * dt
	body.pos.x = sim.surfaces.clamp_x(body.prev_x, body.pos.x, body.pos.y, sim.balance.body_margin)
	sim.walk_body(body, dt)

	if cooldown <= 0.0:
		for m: MoverState in sim.movers:
			if m.stun > 0.0 or not m.present:
				continue
			var d: Vector2 = (m.pos - body.pos).abs()
			if d.x < data.catch_reach.x and d.y < data.catch_reach.y:
				_catch(m)
				break


func _nearest_mover() -> MoverState:
	var best: MoverState = null
	var best_d: float = INF
	for m: MoverState in sim.movers:
		if not m.present:
			continue
		var d: float = nav.distance(body.pos, body.on_stairs, m.pos, m.on_stairs)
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
	events.append({"type": &"caught", "mover": m.id, "position": m.pos, "fine": fine})
	events.append({"type": &"noise", "amount": data.catch_noise, "position": m.pos, "loud": true, "kind": &"catch"})
