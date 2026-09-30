extends TestCase
## Content 2 items: a chandelier is unhooked by staying close, a cursed doll
## makes its holder louder, a cat runs away and is only a bonus.

const DT: float = 1.0 / 60.0

var balance: GameBalance = load("res://resources/balance.tres") as GameBalance
var chandelier: ItemData = load("res://resources/items/chandelier.tres") as ItemData
var doll: ItemData = load("res://resources/items/cursed_doll.tres") as ItemData
var cat: ItemData = load("res://resources/items/cat.tres") as ItemData
var box: ItemData = load("res://resources/items/box.tres") as ItemData


func _sim() -> CarrySim:
	var s := WalkSurfaces.new()
	s.add_floor(Vector2(-1000, 0), Vector2(1000, 0))
	return CarrySim.new(balance, s)


func _run(sim: CarrySim, seconds: float) -> void:
	for i: int in roundi(seconds / DT):
		sim.step(DT)


func test_chandelier_comes_off_after_staying_close() -> void:
	var sim := _sim()
	var m: MoverState = sim.add_mover(Vector2(0, 0))
	var it: ItemState = sim.add_item(chandelier, Vector2(0, 0))
	assert_near(it.attached, chandelier.unhook_time, 0.001, "it starts fixed")
	assert_true(not sim.try_grab(m), "the first grab starts unhooking")
	assert_eq(it.unhooker, m.id)
	_run(sim, chandelier.unhook_time * 0.5)
	assert_true(m.item == null, "not yet")
	_run(sim, chandelier.unhook_time * 0.6)
	assert_eq(m.item, it, "off the ceiling and in the hands")
	assert_near(it.attached, 0.0, 0.001)


func test_walking_off_stops_unhooking() -> void:
	var sim := _sim()
	var m: MoverState = sim.add_mover(Vector2(0, 0))
	var it: ItemState = sim.add_item(chandelier, Vector2(0, 0))
	sim.try_grab(m)
	_run(sim, 0.5)
	m.pos.x = 400.0
	_run(sim, 3.0)
	assert_true(m.item == null, "never came off")
	assert_eq(it.unhooker, -1, "the mover walked off")
	assert_true(it.attached > 0.0 and it.attached < chandelier.unhook_time, "the work done so far stays")


func test_cursed_doll_makes_its_holder_louder() -> void:
	var sim := _sim()
	var m: MoverState = sim.add_mover(Vector2(0, 0))
	var d: ItemState = sim.add_item(doll, Vector2(0, 0))
	d.chime_timer = 999.0
	sim.try_grab(m)
	var before: float = m.noise_made
	sim._noise(10.0, m.pos, true, &"impact", m)
	assert_near(m.noise_made - before, 10.0 * doll.carried_noise_mul, 0.001, "every sound x the doll's curse")


func test_cat_runs_away_and_is_a_bonus() -> void:
	var sim := _sim()
	var m: MoverState = sim.add_mover(Vector2(0, 0))
	var c: ItemState = sim.add_item(cat, Vector2(100, 0))
	c.chime_timer = 999.0
	var start: float = c.center.x
	_run(sim, 1.0)
	assert_true(c.center.x > start + 40.0, "it walked away from the mover (%.0f -> %.0f)" % [start, c.center.x])
	sim.add_item(box, Vector2(-500, 0)).delivered = true
	assert_true(sim.all_delivered(), "the cat does not count for 'everything delivered'")
	var h := HouseData.new()
	h.items = [box, cat]
	assert_eq(h.max_money(), box.price, "nor for the stars")
