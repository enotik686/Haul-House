extends TestCase
## The house as a place to move in: the railing upstairs along a stairwell is
## waist high (a jump clears it and you drop down the stairwell), and things
## carried past a stair foot stay off the flight unless a holder is on it.

const DT: float = 1.0 / 60.0


func _family() -> Array:
	GameManager.balance = load(GameManager.BALANCE_PATH) as GameBalance
	var house: HouseData = load("res://resources/houses/family_house.tres")
	var sim := CarrySim.new(GameManager.balance, house.layout.build_surfaces())
	return [house, sim]


func test_jump_over_the_railing_into_the_stairwell() -> void:
	var w: Array = _family()
	var house: HouseData = w[0]
	var sim: CarrySim = w[1]
	var st: StairData = house.layout.stairs[0]
	var b: float = maxf(st.x_bottom, st.x_top)
	var up: float = house.layout.floor_y[st.storey + 1]
	# Upstairs, at the front, just past the stairwell's edge.
	var m: MoverState = sim.add_mover(Vector2(b + 40.0, up))
	m.grounded = true
	m.move = -1.0
	for i: int in 60:
		sim.step(DT)
	assert_true(m.pos.x > b - 1.0 and absf(m.pos.y - up) < 2.0, "walking: the railing holds you")
	m.jump = true
	for i: int in 120:
		sim.step(DT)
		m.jump = false
	assert_true(m.pos.y > up + 100.0, "over the railing and down: y %.0f" % m.pos.y)


func test_a_carried_sofa_past_the_stair_foot_stays_off_the_flight() -> void:
	var w: Array = _family()
	var house: HouseData = w[0]
	var sim: CarrySim = w[1]
	var sofa: ItemData = load("res://resources/items/sofa.tres")
	var st: StairData = house.layout.stairs[0]
	var it: ItemState = sim.add_item(sofa, Vector2(st.x_bottom + 60.0, 0.0))
	var a: MoverState = sim.add_mover(Vector2(sim.grip_pos(it, 0).x, 0.0))
	var b: MoverState = sim.add_mover(Vector2(sim.grip_pos(it, 1).x, 0.0))
	a.grounded = true
	b.grounded = true
	assert_true(sim.try_grab(a))
	assert_true(sim.try_grab(b))
	for i: int in 30:
		sim.step(DT)
	assert_true(not a.on_stairs and not b.on_stairs, "both on the floor")
	assert_true(not it.on_stairs, "so the sofa is not on the flight")
	it.holders = [-1, -1]
	a.item = null
	b.item = null
	sim.step(DT)
	var s: WalkSurfaces.Hit = sim.surfaces.surface_at(it.base.x, it.base.y - 2.0, it.base.y - 2.0, it.lane)
	assert_eq(it.on_stairs, s != null and s.stairs and absf(s.y - it.base.y) < 6.0, "a free one by where it lies")


## A monster going for a sound on a flight climbs it (it used to dither at the
## foot: the last leg to a target on the stairs did not hold "climb").
func test_a_monster_climbs_to_a_sound_on_the_stairs() -> void:
	var w: Array = _family()
	var house: HouseData = w[0]
	var sim: CarrySim = w[1]
	var ms := MonsterSim.new(house.monster, sim, NavGraph.new(sim.surfaces))
	var p: MoverState = sim.add_mover(Vector2(-60, 0))
	p.grounded = true
	ms.wake(PackedVector2Array([Vector2(1100, 0)]))
	var flips: int = 0
	var last: int = ms.body.face
	for i: int in 900:
		if i % 60 == 0:
			ms.hear(30.0, Vector2(300, -140), 0, -1)
		ms.step(DT, 40.0)
		if i > 600 and ms.body.face != last:
			flips += 1
		last = ms.body.face
	assert_true(ms.body.on_stairs, "up on the flight")
	assert_true(flips < 5, "no dithering: %d turns" % flips)


## Movers are solid: two walking into each other stop a body apart (or step
## round each other in depth), they do not overlap.
func test_movers_do_not_walk_through_each_other() -> void:
	GameManager.balance = load(GameManager.BALANCE_PATH) as GameBalance
	var s := WalkSurfaces.new()
	s.add_floor(Vector2(-500, 0), Vector2(500, 0))
	var sim := CarrySim.new(GameManager.balance, s)
	var a: MoverState = sim.add_mover(Vector2(-100, 0))
	var b: MoverState = sim.add_mover(Vector2(100, 0))
	a.grounded = true
	b.grounded = true
	a.move = 1.0
	b.move = -1.0
	var closest: float = INF
	for i: int in 120:
		sim.step(DT)
		closest = minf(closest, Vector2(b.pos.x - a.pos.x, (b.depth - a.depth) * CarrySim.DEPTH_PX).length())
	assert_true(closest > GameManager.balance.body_radius * 1.6, "kept apart: %.1f px" % closest)


## No monster dithers anywhere: in every catalog house each of its monsters
## goes after sounds in every room in turn; turning around every few frames
## (stuck between two steps) fails.
func test_monsters_do_not_dither_in_any_house() -> void:
	GameManager.balance = load(GameManager.BALANCE_PATH) as GameBalance
	var catalog: Catalog = load("res://resources/catalog.tres")
	for house: HouseData in catalog.houses:
		var sim := CarrySim.new(GameManager.balance, house.layout.build_surfaces())
		sim.rack = ToolRack.new()
		var nav := NavGraph.new(sim.surfaces)
		var p: MoverState = sim.add_mover(house.layout.spawn_point())
		p.grounded = true
		var centers: PackedVector2Array = house.layout.room_centers()
		for md: MonsterData in house.monsters_for(2):
			var ms := MonsterSim.new(md, sim, nav)
			ms.wake(centers)
			var flips: int = 0
			var last: int = ms.body.face
			for i: int in 60 * 30:
				if i % 240 == 0:
					var k: int = (i / 240) % centers.size()
					ms.hear(30.0, centers[k], house.layout.rooms[k].lane, -1)
				ms.step(DT, 40.0)
				if ms.body.face != last:
					flips += 1
				last = ms.body.face
			assert_true(flips < 60, "%s / %s turned %d times in 30 s" % [house.id, md.id, flips])
