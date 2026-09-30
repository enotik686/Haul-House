extends TestCase
## Noise model, path finding and the monster, headless, on the same small
## two-floor house as test_carry: ground y=0, stairs (300,0)->(650,-280),
## upper floor to the right.

const DT: float = 1.0 / 60.0

var balance: GameBalance = load("res://resources/balance.tres") as GameBalance
var house: HouseData = load("res://resources/houses/family_house.tres") as HouseData
## A plain chaser (the shadow without her trick): tests the base behavior.
var shadow: MonsterData = _plain(load("res://resources/monsters/shadow.tres") as MonsterData)
var box: ItemData = load("res://resources/items/box.tres") as ItemData


func _surfaces() -> WalkSurfaces:
	var s := WalkSurfaces.new()
	s.add_floor(Vector2(-700, 0), Vector2(1600, 0))
	s.add_stairs(Vector2(300, 0), Vector2(650, -280))
	s.add_floor(Vector2(650, -280), Vector2(1600, -280))
	s.add_wall(-700, -2000, 2000)
	s.add_wall(1600, -2000, 2000)
	return s


func _world() -> Array:
	var s := _surfaces()
	var sim := CarrySim.new(balance, s)
	sim.respawn_point = Vector2(-200, 0)
	sim.fall_limit_y = 600.0
	var nav := NavGraph.new(s)
	var monster := MonsterSim.new(shadow, sim, nav)
	return [sim, nav, monster]


# --- noise ---------------------------------------------------------------


func test_noise_decays_after_delay() -> void:
	var n := NoiseModel.new()
	n.configure(balance, null)
	n.add(50.0, true)
	n.tick(0.5, 0.0)
	assert_near(n.level, 50.0, 0.001, "no decay during the delay")
	for i: int in 60:
		n.tick(DT, 0.0)
	assert_true(n.level < 50.0 and n.level > 44.0, "decays ~5/s after the delay, level=%f" % n.level)


func test_quiet_noise_does_not_hold_decay() -> void:
	var n := NoiseModel.new()
	n.configure(balance, null)
	n.set_level(40.0)
	for i: int in 120:
		n.add(0.8 * DT, false)
		n.tick(DT, 0.0)
	assert_true(n.level < 40.0, "heavy steps alone lose to decay")


func test_noise_capped() -> void:
	var n := NoiseModel.new()
	n.configure(balance, null)
	n.add(250.0, true)
	assert_near(n.level, balance.noise_max)
	assert_true(n.is_max())


func test_creaks_grow_louder() -> void:
	var n := NoiseModel.new()
	n.configure(balance, house, 1234)
	var creaks: Array[float] = []
	var t: float = 0.0
	while t < house.shift_duration:
		var c: float = n.tick(DT, t)
		if c > 0.0:
			creaks.append(c)
		t += DT
	assert_true(creaks.size() >= 5, "creaks every 20-32 s, got %d" % creaks.size())
	assert_true(creaks[0] >= house.creak_noise_start - 0.01 and creaks[0] < 22.0, "first creak is quiet")
	assert_true(creaks[creaks.size() - 1] > creaks[0], "later creaks are louder")


# --- navigation ----------------------------------------------------------


func test_nav_same_floor() -> void:
	var nav := NavGraph.new(_surfaces())
	var s: Dictionary = nav.next_step(Vector2(0, 0), false, Vector2(500, 0), false)
	assert_eq(s["dir"], 1)
	assert_true(not s["climb"])
	assert_near(s["distance"], 500.0, 0.01, "straight along the floor, under the stairs")


func test_nav_goes_up_the_stairs() -> void:
	var nav := NavGraph.new(_surfaces())
	var s: Dictionary = nav.next_step(Vector2(500, 0), false, Vector2(1000, -280), false)
	assert_eq(s["dir"], -1, "walks back to the stair foot first")
	s = nav.next_step(Vector2(300, 0), false, Vector2(1000, -280), false)
	assert_eq(s["dir"], 1)
	assert_true(s["climb"], "climbs at the foot")
	var expected: float = Vector2(300, 0).distance_to(Vector2(650, -280)) + 350.0
	assert_near(nav.distance(Vector2(300, 0), false, Vector2(1000, -280), false), expected, 0.5)


func test_nav_goes_down() -> void:
	var nav := NavGraph.new(_surfaces())
	var s: Dictionary = nav.next_step(Vector2(1000, -280), false, Vector2(-200, 0), false)
	assert_eq(s["dir"], -1)
	s = nav.next_step(Vector2(500, -160), true, Vector2(-200, 0), false)
	assert_eq(s["dir"], -1, "down the stairs")


# --- monster -------------------------------------------------------------


func test_wakes_far_from_players() -> void:
	var w: Array = _world()
	var sim: CarrySim = w[0]
	var monster: MonsterSim = w[2]
	sim.add_mover(Vector2(-300, 0))
	assert_true(not monster.can_wake(80.0))
	assert_true(monster.can_wake(100.0))
	monster.wake(PackedVector2Array([Vector2(-100, 0), Vector2(1400, -280), Vector2(900, 0)]))
	assert_true(monster.active)
	assert_eq(monster.body.pos, Vector2(1400, -280), "farthest spawn by walking distance")
	assert_eq(monster.wakes, 1)


func test_chases_across_floors_and_catches() -> void:
	var w: Array = _world()
	var sim: CarrySim = w[0]
	var monster: MonsterSim = w[2]
	var m: MoverState = sim.add_mover(Vector2(100, 0))
	var it: ItemState = sim.add_item(box, Vector2(100, 0))
	var g: Vector2 = sim.grip_pos(it, 0)
	m.pos.x = g.x
	sim.try_grab(m)
	sim.money = 100
	monster.wake(PackedVector2Array([Vector2(1400, -280)]))
	var caught: bool = false
	var t: float = 0.0
	while t < 30.0 and not caught:
		sim.step(DT)
		monster.step(DT, 60.0)
		for e: Dictionary in monster.events:
			caught = caught or e["type"] == &"caught"
		t += DT
	assert_true(caught, "caught the mover downstairs within 30 s")
	assert_true(m.stun > 0.0, "stunned")
	assert_true(m.item == null and not it.is_held(), "dropped the box")
	assert_eq(sim.money, 100 - shadow.fine, "fined")
	assert_true(monster.cooldown > 0.0 and monster.recoil > 0.0, "backs off and cools down")
	# No second catch during the cooldown.
	for i: int in 60:
		sim.step(DT)
		monster.step(DT, 60.0)
		for e: Dictionary in monster.events:
			assert_true(e["type"] != &"caught", "no attack during cooldown")


func test_speed_follows_noise() -> void:
	var w: Array = _world()
	var sim: CarrySim = w[0]
	var monster: MonsterSim = w[2]
	sim.add_mover(Vector2(-600, 0))
	monster.wake(PackedVector2Array([Vector2(1000, 0)]))
	monster.step(DT, 0.0)
	assert_near(absf(monster.body.vel.x), shadow.chase_speed(0.0), 0.01)
	monster.step(DT, 100.0)
	assert_near(absf(monster.body.vel.x), shadow.chase_speed(100.0), 0.01)


func test_leaves_after_quiet() -> void:
	var w: Array = _world()
	var sim: CarrySim = w[0]
	var monster: MonsterSim = w[2]
	sim.add_mover(Vector2(-600, 0))
	monster.wake(PackedVector2Array([Vector2(1000, 0)]))
	var left: bool = false
	var t: float = 0.0
	while t < shadow.leave_time + 0.5 and not left:
		monster.step(DT, 5.0)
		for e: Dictionary in monster.events:
			left = left or e["type"] == &"left"
		t += DT
	assert_true(left, "left after %f s of quiet" % shadow.leave_time)
	assert_true(t >= shadow.leave_time - DT, "not before leave_time")
	assert_true(not monster.active)


func test_peak_survives_decay() -> void:
	var n := NoiseModel.new()
	n.configure(balance, null)
	n.set_level(100.0)
	n.tick(DT, 0.0)
	assert_true(n.level < 100.0, "decay already ticked")
	assert_near(n.take_peak(), 100.0, 0.001, "the peak still reaches the wake check")
	assert_true(n.take_peak() < 100.0, "peak is consumed")


static func _plain(d: MonsterData) -> MonsterData:
	var p: MonsterData = d.duplicate()
	p.blind = false
	p.hunts = false
	return p


## Escalation: a jumpier house wakes the next monster at less noise, and a
## raging monster runs faster.
func test_the_house_gets_jumpier_and_angrier() -> void:
	var w: Array = _world()
	var sim: CarrySim = w[0]
	var monster: MonsterSim = w[2]
	assert_true(not monster.can_wake(85.0), "not at 85 at first")
	assert_true(monster.can_wake(85.0, 20.0), "a jumpier house wakes at 85")
	sim.add_mover(Vector2(-600, 0))
	monster.wake(PackedVector2Array([Vector2(1000, 0)]))
	monster.step(DT, 50.0)
	var calm: float = absf(monster.body.vel.x)
	monster.rage = 1.3
	monster.step(DT, 50.0)
	assert_near(absf(monster.body.vel.x), calm * 1.3, 0.5, "rage makes it faster")
