extends TestCase
## The garage as a place: you walk it like a house (CarrySim over
## GarageLayout.surfaces), zones along the back wall open with E when you
## walk up to them, the van is solid.

const DT: float = 1.0 / 60.0


func _sim() -> CarrySim:
	GameManager.balance = load(GameManager.BALANCE_PATH) as GameBalance
	return CarrySim.new(GameManager.balance, GarageLayout.surfaces())


func test_walk_up_to_the_board() -> void:
	var sim := _sim()
	var m: MoverState = sim.add_mover(GarageLayout.spawn(0))
	m.grounded = true
	var board: float = float(GarageLayout.zone(&"board")["x"])
	for i: int in 240:
		m.move = signf(board - m.pos.x) if absf(board - m.pos.x) > 10.0 else 0.0
		sim.step(DT)
	assert_true(absf(m.pos.x - board) < 30.0, "walked along the room")
	assert_eq(GarageLayout.zone_at(m.pos, m.depth), &"", "not at the wall yet")
	m.move = 0.0
	m.climb = true
	for i: int in 60:
		sim.step(DT)
	assert_eq(GarageLayout.zone_at(m.pos, m.depth), &"board", "at the board")


func test_the_van_is_solid_and_its_zone_in_front() -> void:
	var sim := _sim()
	var mid: float = (GarageLayout.VAN_X0 + GarageLayout.VAN_X1) * 0.5
	var m: MoverState = sim.add_mover(Vector2(mid, 0.0))
	m.grounded = true
	assert_eq(GarageLayout.zone_at(m.pos, m.depth), &"van")
	m.climb = true
	for i: int in 120:
		sim.step(DT)
	assert_true(m.depth < GarageLayout.VAN_DEPTH, "stopped by the van")


func test_walls_keep_you_in() -> void:
	var sim := _sim()
	var m: MoverState = sim.add_mover(Vector2(60.0, 0.0))
	m.grounded = true
	m.move = -1.0
	for i: int in 120:
		sim.step(DT)
	assert_true(m.pos.x > 0.0, "the left wall")
	assert_eq(GarageLayout.zone_at(Vector2(90.0, 0.0), 0.6), &"exit")
