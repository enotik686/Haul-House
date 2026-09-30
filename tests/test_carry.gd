extends TestCase
## Headless checks of the carry simulation on a small two-floor house:
## ground y=0, stairs from (300, 0) up to (650, -280), upper floor to the right,
## van zone on the left.

const DT: float = 1.0 / 60.0

var balance: GameBalance = load("res://resources/balance.tres") as GameBalance
var box: ItemData = load("res://resources/items/box.tres") as ItemData
var sofa: ItemData = load("res://resources/items/sofa.tres") as ItemData


func _make() -> CarrySim:
	var s := WalkSurfaces.new()
	s.add_floor(Vector2(-700, 0), Vector2(1600, 0))
	s.add_stairs(Vector2(300, 0), Vector2(650, -280))
	s.add_floor(Vector2(650, -280), Vector2(1600, -280))
	s.add_wall(-700, -2000, 2000)
	s.add_wall(1600, -2000, 2000)
	s.add_wall(0, -560, -170)
	var sim := CarrySim.new(balance, s)
	sim.delivery_zone = Rect2(-680, -170, 260, 200)
	sim.respawn_point = Vector2(-200, 0)
	sim.fall_limit_y = 600.0
	return sim


func _run(sim: CarrySim, seconds: float) -> Array[Dictionary]:
	var all: Array[Dictionary] = []
	for i: int in roundi(seconds / DT):
		sim.step(DT)
		all.append_array(sim.events)
	return all


func _noise_sum(events: Array[Dictionary], loud_only: bool = false) -> float:
	var total: float = 0.0
	for e: Dictionary in events:
		if e["type"] == &"noise" and (not loud_only or e["loud"]):
			total += e["amount"]
	return total


func _has(events: Array[Dictionary], type: StringName) -> bool:
	for e: Dictionary in events:
		if e["type"] == type:
			return true
	return false


## Puts a mover right under grip `idx` of `it` and grabs it.
func _grab(sim: CarrySim, m: MoverState, it: ItemState, idx: int) -> bool:
	var g: Vector2 = sim.grip_pos(it, idx)
	m.pos = Vector2(g.x, it.base.y)
	m.prev_x = m.pos.x
	return sim.try_grab(m)


func test_surface_queries() -> void:
	var sim := _make()
	var s: WalkSurfaces = sim.surfaces
	var hit: WalkSurfaces.Hit = s.surface_at(400, -12)
	assert_near(hit.y, 0.0, 0.001, "floors only: ground under the stairs")
	hit = s.surface_at(400, -100, -INF)
	assert_true(hit.stairs, "stairs allowed: stairs above the ground")
	assert_near(hit.y, -80.0, 0.001)
	hit = s.surface_at(300, -12, -INF)
	assert_true(not hit.stairs, "stair foot tie resolves to the floor")
	assert_true(s.stairs_foot_near(Vector2(290, 0), 28.0) != null, "foot found")
	assert_true(s.stairs_foot_near(Vector2(200, 0), 28.0) == null, "foot too far")


func test_walk_speed() -> void:
	var sim := _make()
	var m: MoverState = sim.add_mover(Vector2(-300, 0))
	m.move = 1.0
	_run(sim, 1.0)
	assert_near(m.vel.x, balance.base_walk_speed, 0.01)
	assert_near(m.pos.y, 0.0, 0.001, "stays on the floor")


func test_walks_past_stairs_without_climbing() -> void:
	var sim := _make()
	var m: MoverState = sim.add_mover(Vector2(100, 0))
	m.move = 1.0
	_run(sim, 5.0)
	assert_true(m.pos.x > 800.0, "passed in front of the stairs, x=%f" % m.pos.x)
	assert_near(m.pos.y, 0.0, 0.001, "still on the ground floor")


func test_climbs_stairs_from_the_back() -> void:
	var sim := _make()
	var m: MoverState = sim.add_mover(Vector2(280, 0))
	m.move = 1.0
	_run(sim, 0.3)
	assert_true(not m.on_stairs, "at the front of the room you walk past the foot")
	m.pos.x = 280.0
	m.depth = 0.6
	_run(sim, 1.0)
	assert_true(m.on_stairs, "at the back you walk onto the stairs")
	_run(sim, 3.0)
	assert_near(m.pos.y, -280.0, 0.001, "reached the upper floor")
	assert_true(not m.on_stairs)
	assert_true(m.pos.x > 700.0)
	# Walking back left off the upper floor catches the stairs, no fall.
	m.move = -1.0
	var fell: bool = false
	var used_stairs: bool = false
	for i: int in 300:
		sim.step(DT)
		fell = fell or not m.grounded
		used_stairs = used_stairs or m.on_stairs
	assert_true(used_stairs and not fell, "walked down the stairs without falling")
	assert_near(m.pos.y, 0.0, 0.001, "back on the ground")


func test_walls_block() -> void:
	var sim := _make()
	var m: MoverState = sim.add_mover(Vector2(1500, 0))
	m.move = 1.0
	_run(sim, 2.0)
	assert_near(m.pos.x, 1600.0 - balance.body_margin, 0.001)


func test_box_carry_and_delivery() -> void:
	var sim := _make()
	var it: ItemState = sim.add_item(box, Vector2(-100, 0))
	var m: MoverState = sim.add_mover(Vector2(-100, 0))
	assert_true(_grab(sim, m, it, 0), "grabbed the box")
	assert_true(m.item == it)
	m.move = -1.0
	_run(sim, 0.5)
	assert_near(m.vel.x, -balance.base_walk_speed * box.speed_factor, 0.01, "box speed")
	var events: Array[Dictionary] = _run(sim, 3.0)
	assert_true(it.delivered, "box delivered")
	assert_eq(sim.money, 80)
	assert_true(m.item == null, "hands free after delivery")
	assert_true(_has(events, &"delivered"))
	assert_true(_noise_sum(events) > 0.0, "carry steps make noise")


func test_release_drops_item() -> void:
	var sim := _make()
	var it: ItemState = sim.add_item(box, Vector2(200, 0))
	var m: MoverState = sim.add_mover(Vector2(200, 0))
	_grab(sim, m, it, 0)
	sim.step(DT)
	m.grab = true
	sim.step(DT)
	assert_true(m.item == null and not it.is_held(), "E releases")
	m.grab = false
	_run(sim, 1.0)
	assert_true(it.grounded, "item landed")
	assert_near(it.base.y, 0.0, 0.001)
	assert_near(it.integrity, 100.0, 0.001, "a short drop does no damage")


func test_solo_drag_of_two_grip_item() -> void:
	var sim := _make()
	var it: ItemState = sim.add_item(sofa, Vector2(200, 0))
	var m: MoverState = sim.add_mover(Vector2(0, 0))
	assert_true(_grab(sim, m, it, 0), "grabbed the left end")
	m.move = -1.0
	var events: Array[Dictionary] = _run(sim, 1.5)
	var expected: float = balance.base_walk_speed * sofa.speed_factor * balance.drag_speed_mul
	assert_near(m.vel.x, -expected, 0.01, "drag speed")
	assert_true(it.dragging, "free end drags on the floor")
	assert_true(_noise_sum(events, true) > balance.drag_noise_per_sec, "dragging scrapes loudly")
	assert_true(_has(events, &"scrape"))
	var dist: float = sim.hand(m).distance_to(it.free_end)
	assert_true(dist <= sofa.ideal_grip_spacing(balance) + 0.01, "free end on a rope of ideal length")


func test_two_holders_tilt_on_stairs() -> void:
	var sim := _make()
	var it: ItemState = sim.add_item(sofa, Vector2(200, 0))
	var a: MoverState = sim.add_mover(Vector2.ZERO)
	var b: MoverState = sim.add_mover(Vector2.ZERO)
	assert_true(_grab(sim, a, it, 0) and _grab(sim, b, it, 1), "both ends held")
	sim.step(DT)
	assert_near(it.angle, 0.0, 0.01, "level on a flat floor")
	# b stands higher, on the stairs: the bar tilts up to the right.
	b.pos = Vector2(330, -24)
	b.on_stairs = true
	a.pos = Vector2(230, 0)
	sim.step(DT)
	assert_true(it.angle < -0.1, "tilted by the height difference, angle=%f" % it.angle)
	assert_near(sim.movers[0].speed_mul, sofa.speed_factor, 0.0001, "no drag penalty with two holders")


func test_tension_pulls_then_breaks() -> void:
	var sim := _make()
	var it: ItemState = sim.add_item(sofa, Vector2(200, -0))
	var a: MoverState = sim.add_mover(Vector2.ZERO)
	var b: MoverState = sim.add_mover(Vector2.ZERO)
	_grab(sim, a, it, 0)
	_grab(sim, b, it, 1)
	var ideal: float = sofa.ideal_grip_spacing(balance)
	# Slightly too far: tension pulls them closer.
	a.pos.x = 200 - ideal * 0.65
	b.pos.x = 200 + ideal * 0.65
	var before: float = b.pos.x - a.pos.x
	sim.step(DT)
	assert_true(it.tension > 0.0, "tension rises")
	assert_true(b.pos.x - a.pos.x < before, "holders pulled together")
	# Far too far: the grip breaks and the sofa falls.
	a.pos.x = 200 - ideal * 1.4
	b.pos.x = 200 + ideal * 1.4
	var events: Array[Dictionary] = _run(sim, 0.1)
	assert_true(_has(events, &"grip_broken"), "grip broke")
	assert_true(not it.is_held() and a.item == null and b.item == null)


func test_fall_damages_fragile_item() -> void:
	var sim := _make()
	var it: ItemState = sim.add_item(box, Vector2(1000, -600))
	it.grounded = false
	var events: Array[Dictionary] = _run(sim, 2.0)
	assert_near(it.base.y, -280.0, 0.001, "landed on the upper floor")
	assert_true(it.integrity < 70.0, "fragile box broke, integrity=%f" % it.integrity)
	assert_true(_has(events, &"damage"))
	assert_true(_noise_sum(events, true) >= balance.impact_noise_max - 0.01, "loud impact")


func test_unheld_item_slides_down_stairs() -> void:
	var sim := _make()
	var it: ItemState = sim.add_item(box, Vector2(500, -160))
	_run(sim, 4.0)
	assert_near(it.base.y, 0.0, 0.001, "slid to the ground")
	assert_true(it.base.x < 300.0, "past the stair foot, x=%f" % it.base.x)


func test_item_under_stairs_stays_on_floor() -> void:
	var sim := _make()
	var it: ItemState = sim.add_item(box, Vector2(500, 0))
	_run(sim, 1.0)
	assert_near(it.base.y, 0.0, 0.001)
	assert_near(it.base.x, 500.0, 0.001)


func test_pace_scales_walk_speed() -> void:
	var sim := _make()
	var m: MoverState = sim.add_mover(Vector2(-300, 0))
	m.pace = 0.5
	m.move = 1.0
	_run(sim, 1.0)
	assert_near(m.vel.x, balance.base_walk_speed * 0.5, 0.01)
	m.pace = 0.0
	_run(sim, 1.0)
	assert_near(m.vel.x, balance.base_walk_speed * balance.pace_min, 0.01, "never slower than pace_min")


func _pair_on_sofa(pace_a: float, pace_b: float) -> Dictionary:
	var sim := _make()
	var it: ItemState = sim.add_item(sofa, Vector2(-100, 0))
	var a: MoverState = sim.add_mover(Vector2.ZERO)
	var b: MoverState = sim.add_mover(Vector2.ZERO)
	_grab(sim, a, it, 0)
	_grab(sim, b, it, 1)
	a.pace = pace_a
	b.pace = pace_b
	a.move = 1.0
	b.move = 1.0
	var events: Array[Dictionary] = _run(sim, 3.0)
	return {"sim": sim, "it": it, "a": a, "b": b, "events": events}


func test_same_pace_carries_together() -> void:
	var r: Dictionary = _pair_on_sofa(0.7, 0.7)
	assert_true(not _has(r["events"], &"corner_drop"), "in step: no drop")
	assert_eq((r["it"] as ItemState).holder_count(), 2)


func test_close_pace_still_holds() -> void:
	var r: Dictionary = _pair_on_sofa(0.7, 0.9)
	assert_true(not _has(r["events"], &"corner_drop"), "a small gap is pulled together")


func test_out_of_step_drops_the_laggards_corner() -> void:
	var r: Dictionary = _pair_on_sofa(0.4, 1.0)
	var events: Array[Dictionary] = r["events"]
	assert_true(_has(events, &"corner_drop"), "the corner dropped")
	var a: MoverState = r["a"]
	var b: MoverState = r["b"]
	var it: ItemState = r["it"]
	for e: Dictionary in events:
		if e["type"] == &"corner_drop":
			assert_eq(e["mover"], a.id, "the one behind lost the end")
	assert_true(a.item == null and b.item == it, "the leader drags it on")
	assert_true(it.integrity < 100.0, "the corner hit the floor")
	assert_true(not _has(events, &"grip_broken"))


func test_jumps_make_noise() -> void:
	var sim := _make()
	var m: MoverState = sim.add_mover(Vector2(-300, 0))
	sim.step(DT)
	m.jump = true
	sim.step(DT)
	var take_off: Array[Dictionary] = sim.events.duplicate()
	m.jump = false
	var events: Array[Dictionary] = _run(sim, 1.5)
	var kinds: Array[StringName] = []
	for e: Dictionary in take_off + events:
		if e["type"] == &"noise":
			kinds.append(e["kind"])
	assert_true(kinds.has(&"jump"), "take-off is heard")
	assert_true(kinds.has(&"land"), "landing is heard")
	assert_true(m.noise_made >= balance.jump_noise + balance.land_noise - 0.01)


func test_host_hears_remote_jumps() -> void:
	var sim := _make()
	var m: MoverState = sim.add_mover(Vector2(-300, 0))
	m.simulated = false
	sim.step(DT)
	m.grounded = false
	m.vel.y = -400.0
	sim.step(DT)
	assert_near(_noise_sum(sim.events), balance.jump_noise, 0.001, "remote take-off")
	m.vel.y = 450.0
	sim.step(DT)
	m.grounded = true
	sim.step(DT)
	assert_near(_noise_sum(sim.events), balance.land_noise, 0.001, "remote landing")


func test_jumping_in_front_of_the_stairs_stays_off_them() -> void:
	var sim := _make()
	var m: MoverState = sim.add_mover(Vector2(360, 0))
	m.jump = true
	sim.step(DT)
	m.jump = false
	_run(sim, 1.5)
	assert_true(not m.on_stairs, "at the front of the room a jump lands on the floor")
	assert_near(m.pos.y, 0.0, 0.01)


## Owner: standing deep in the room next to a stair foot, a jump pulled you
## onto the flight. Only a jump where the flight is lands on it.
func test_jumping_beside_a_stair_foot_comes_down_on_the_floor() -> void:
	for depth: float in [0.45, 0.6]:
		var sim := _make()
		var m: MoverState = sim.add_mover(Vector2(330, 0))
		m.depth = depth
		m.jump = true
		sim.step(DT)
		m.jump = false
		_run(sim, 1.5)
		assert_true(not m.on_stairs, "depth %.2f: not pulled onto the stairs" % depth)
		assert_near(m.pos.y, 0.0, 0.01)
		assert_near(m.pos.x, 330.0, 0.5)

func test_jumping_up_a_flight_lands_on_it() -> void:
	var sim := _make()
	var m: MoverState = sim.add_mover(Vector2(280, 0))
	m.depth = 0.6
	m.move = 1.0
	_run(sim, 1.2)
	assert_true(m.on_stairs, "climbing")
	m.jump = true
	sim.step(DT)
	m.jump = false
	var lowest: float = -INF
	for i: int in roundi(1.0 / DT):
		sim.step(DT)
		lowest = maxf(lowest, m.pos.y - (-280.0 * clampf((m.pos.x - 300.0) / 350.0, 0.0, 1.0)))
	assert_true(lowest < 30.0, "never fell under the flight (%.0f px below it)" % lowest)
	assert_true(m.grounded, "landed")
