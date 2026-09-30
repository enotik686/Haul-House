extends TestCase
## Stamina, trips and stubbed toes: holding a heavy thing tires you out and it
## slips from your hands; empty hands rest; running into a wall hurts a toe.

const DT: float = 1.0 / 60.0

var balance: GameBalance = load("res://resources/balance.tres") as GameBalance
var piano: ItemData = load("res://resources/items/piano.tres") as ItemData
var box: ItemData = load("res://resources/items/box.tres") as ItemData


func _sim() -> CarrySim:
	var s := WalkSurfaces.new()
	s.add_floor(Vector2(-3000, 0), Vector2(3000, 0))
	s.add_wall(3000, -2000, 2000)
	s.add_wall(-3000, -2000, 2000)
	var sim := CarrySim.new(balance, s)
	sim.rng.seed = 7
	return sim


func _run(sim: CarrySim, seconds: float) -> void:
	for i: int in roundi(seconds / DT):
		sim.step(DT)


func test_a_piano_alone_wears_you_out() -> void:
	var sim := _sim()
	var m: MoverState = sim.add_mover(Vector2(0, 0))
	m.pace = 0.5
	var p: ItemState = sim.add_item(piano, Vector2(0, 0))
	m.pos.x = sim.grip_pos(p, 0).x
	sim.try_grab(m)
	assert_true(m.item != null, "holding the piano")
	var events: Array[Dictionary] = []
	for i: int in roundi(40.0 / DT):
		m.move = 1.0 if i % 600 < 300 else -1.0
		sim.step(DT)
		events.append_array(sim.events)
		if m.item == null:
			break
	assert_true(m.item == null, "it slipped out of the hands")
	var tired: bool = false
	for e: Dictionary in events:
		tired = tired or e["type"] == &"exhausted"
	assert_true(tired, "because the mover was exhausted")
	assert_eq(m.mishap, &"exhausted")
	m.move = 0.0
	_run(sim, 6.0)
	assert_near(m.stamina, 1.0, 0.001, "empty hands rest")


func test_a_box_lasts_longer_than_a_piano() -> void:
	var sim := _sim()
	var a: MoverState = sim.add_mover(Vector2(0, 0))
	var b: MoverState = sim.add_mover(Vector2(1000, 0))
	a.pace = 0.5
	b.pace = 0.5
	sim.add_item(box, Vector2(0, 0))
	var p: ItemState = sim.add_item(piano, Vector2(1000, 0))
	b.pos.x = sim.grip_pos(p, 0).x
	sim.try_grab(a)
	sim.try_grab(b)
	a.move = 1.0
	b.move = 1.0
	_run(sim, 3.0)
	assert_true(a.stamina > b.stamina, "box %.2f vs piano %.2f" % [a.stamina, b.stamina])


func test_running_into_a_wall_stubs_a_toe() -> void:
	var sim := _sim()
	var m: MoverState = sim.add_mover(Vector2(2900, 0))
	m.move = 1.0
	var stubbed: bool = false
	for i: int in roundi(3.0 / DT):
		sim.step(DT)
		for e: Dictionary in sim.events:
			stubbed = stubbed or e["type"] == &"stubbed"
	assert_true(stubbed, "ouch")
	assert_true(m.stub_cooldown > 0.0, "not again right away")


func test_rushing_with_a_load_trips_sometimes() -> void:
	var sim := _sim()
	var m: MoverState = sim.add_mover(Vector2(-2800, 0))
	sim.add_item(box, Vector2(-2800, 0))
	sim.try_grab(m)
	m.move = 1.0
	m.pace = 1.0
	m.stamina = 0.5
	var trips: int = 0
	for i: int in roundi(120.0 / DT):
		if m.item == null and m.stun <= 0.0:
			sim.try_grab(m)
		m.stamina = 0.5
		if m.pos.x > 2700.0:
			m.move = -1.0
		elif m.pos.x < -2700.0:
			m.move = 1.0
		sim.step(DT)
		for e: Dictionary in sim.events:
			if e["type"] == &"tripped":
				trips += 1
	assert_true(trips >= 1, "a foot caught at least once in two minutes of rushing (%d)" % trips)


## Tiles: stopping with a load takes a slide.
func test_tiles_make_a_loaded_mover_slide() -> void:
	GameManager.balance = load(GameManager.BALANCE_PATH) as GameBalance
	var box: ItemData = load("res://resources/items/box.tres")
	var slides: Array[float] = []
	for slick: bool in [false, true]:
		var s := WalkSurfaces.new()
		s.add_floor(Vector2(-2000, 0), Vector2(2000, 0))
		if slick:
			s.add_slick(-2000, 2000, 0.0, 0)
		var sim := CarrySim.new(GameManager.balance, s)
		var m: MoverState = sim.add_mover(Vector2(0.0, 0.0))
		m.grounded = true
		m.pace = 0.6
		var it: ItemState = sim.add_item(box, Vector2(0.0, 0.0))
		m.pos.x = sim.grip_pos(it, 0).x
		sim.try_grab(m)
		m.move = 1.0
		for i: int in 60:
			sim.step(1.0 / 60.0)
		m.move = 0.0
		var from: float = m.pos.x
		for i: int in 60:
			sim.step(1.0 / 60.0)
		slides.append(m.pos.x - from)
	assert_true(slides[1] > slides[0] * 2.0, "a slide on tiles (%.0f vs %.0f px)" % [slides[1], slides[0]])
