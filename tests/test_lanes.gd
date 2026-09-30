extends TestCase
## Depth lanes: a front row of rooms (lane 0) and rooms deeper in (lane 1),
## linked by a doorway at x=400 on the ground floor y=0.

const DT: float = 1.0 / 60.0

var balance: GameBalance = load("res://resources/balance.tres") as GameBalance
var sofa: ItemData = load("res://resources/items/sofa.tres") as ItemData
var shadow: MonsterData = load("res://resources/monsters/shadow.tres") as MonsterData


func _surfaces() -> WalkSurfaces:
	var s := WalkSurfaces.new()
	s.add_floor(Vector2(-700, 0), Vector2(1600, 0), 0)
	s.add_floor(Vector2(0, 0), Vector2(900, 0), 1)
	# A wall at x=900 in the back row only.
	s.add_wall(900, -300, 10, 1)
	s.add_door(400, 0, 0, 1)
	return s


func _sim() -> CarrySim:
	var sim := CarrySim.new(balance, _surfaces())
	sim.fall_limit_y = 600.0
	return sim


## Holds a key long enough to walk the whole depth of a room (W / S walk).
func _press(sim: CarrySim, m: MoverState, key: StringName) -> void:
	m.set(key, true)
	for i: int in roundi(2.5 / DT):
		sim.step(DT)
	m.set(key, false)
	sim.step(DT)


func test_lanes_are_separate() -> void:
	var s := _surfaces()
	assert_true(s.surface_at(1200, -10, INF, 0) != null, "front floor at 1200")
	assert_true(s.surface_at(1200, -10, INF, 1) == null, "the back row ends at 900")
	assert_near(s.clamp_x(800, 950, 0, 10, 1), 890.0, 0.01, "back wall blocks the back row")
	assert_near(s.clamp_x(800, 950, 0, 10, 0), 950.0, 0.01, "but not the front row")


func test_door_in_and_out() -> void:
	var sim := _sim()
	var m: MoverState = sim.add_mover(Vector2(100, 0))
	_press(sim, m, &"climb")
	assert_eq(m.lane, 0, "no door here")
	assert_near(m.depth, balance.depth_free_max, 0.01, "W walks into the room, up to the furniture")
	m.pos.x = 405
	_press(sim, m, &"climb")
	assert_eq(m.lane, 1, "W in the doorway: deeper in")
	_press(sim, m, &"climb")
	assert_eq(m.lane, 1, "nothing deeper")
	_press(sim, m, &"back")
	assert_eq(m.lane, 0, "S: back out")


func test_items_in_another_lane_are_out_of_reach() -> void:
	var sim := _sim()
	var it: ItemState = sim.add_item(sofa, Vector2(200, 0))
	it.lane = 1
	var m: MoverState = sim.add_mover(Vector2(200 - sofa.length * 0.4, 0))
	assert_true(not sim.try_grab(m), "cannot reach through the wall")
	m.lane = 1
	assert_true(sim.try_grab(m), "same room: grabbed")


func test_carry_through_a_doorway_together() -> void:
	var sim := _sim()
	var it: ItemState = sim.add_item(sofa, Vector2(400, 0))
	var a: MoverState = sim.add_mover(Vector2.ZERO)
	var b: MoverState = sim.add_mover(Vector2.ZERO)
	for pair: Array in [[a, 0], [b, 1]]:
		var m: MoverState = pair[0]
		var g: Vector2 = sim.grip_pos(it, pair[1])
		m.pos = Vector2(g.x, 0)
		m.prev_x = m.pos.x
		assert_true(sim.try_grab(m))
	b.pos.x = 410
	a.pos.x = 410 - sofa.ideal_grip_spacing(balance)
	_press(sim, b, &"climb")
	assert_eq(b.lane, 1)
	assert_eq(a.lane, 1, "the partner comes along")
	assert_eq(it.lane, 1, "and the sofa")
	assert_eq(it.holder_count(), 2, "nobody let go")


func test_remote_partner_lane_is_followed() -> void:
	var sim := _sim()
	var it: ItemState = sim.add_item(sofa, Vector2(400, 0))
	var a: MoverState = sim.add_mover(Vector2.ZERO)
	var b: MoverState = sim.add_mover(Vector2.ZERO)
	for pair: Array in [[a, 0], [b, 1]]:
		var m: MoverState = pair[0]
		m.pos = Vector2(sim.grip_pos(it, pair[1]).x, 0)
		sim.try_grab(m)
	# b is remote: the network moved it through the door.
	b.simulated = false
	sim.step(DT)
	b.lane = 1
	b.lane_stamp = sim.tick + 1
	sim.step(DT)
	assert_eq(a.lane, 1, "the local holder follows")
	assert_eq(it.lane, 1)


func test_nav_goes_through_the_door() -> void:
	var nav := NavGraph.new(_surfaces())
	var step: Dictionary = nav.next_step(Vector2(100, 0), false, Vector2(700, 0), false, 0, 1)
	assert_eq(step["dir"], 1, "walk to the doorway first")
	assert_true(step["distance"] < INF)
	var at_door: Dictionary = nav.next_step(Vector2(400, 0), false, Vector2(700, 0), false, 0, 1)
	assert_eq(at_door["depth"], 1, "then step in")
	var out: Dictionary = nav.next_step(Vector2(400, 0), false, Vector2(1200, 0), false, 1, 0)
	assert_eq(out["depth"], -1, "and back out")


func test_monster_follows_into_the_back_room() -> void:
	var sim := _sim()
	var m: MoverState = sim.add_mover(Vector2(700, 0))
	m.lane = 1
	var plain: MonsterData = shadow.duplicate()
	plain.blind = false
	plain.hunts = false
	var ms := MonsterSim.new(plain, sim, NavGraph.new(sim.surfaces))
	ms.wake(PackedVector2Array([Vector2(1400, 0)]), PackedInt32Array([0]))
	var caught: bool = false
	for i: int in 900:
		ms.step(DT, 60.0)
		for e: Dictionary in ms.events:
			if e["type"] == &"caught":
				caught = true
		if caught:
			break
	assert_eq(ms.body.lane, 1, "went through the door")
	assert_true(caught, "and caught the player in the back room")


func test_bob_follows_through_the_door() -> void:
	var sim := _sim()
	var p: MoverState = sim.add_mover(Vector2(700, 0))
	p.lane = 1
	var body: MoverState = sim.add_mover(Vector2(100, 0))
	var bob := BotBrain.new(balance.bot, sim, NavGraph.new(sim.surfaces), body, p, 3)
	bob.summon()
	for i: int in 900:
		bob.think(DT)
		sim.step(DT)
		if body.lane == 1 and absf(body.pos.x - p.pos.x) < balance.bot.follow_near + 10.0:
			break
	assert_eq(body.lane, 1, "Bob came into the back room")


func test_furniture_and_room_walls_block_in_depth() -> void:
	var s := WalkSurfaces.new()
	s.add_floor(Vector2(-1000, 0), Vector2(1000, 0))
	s.add_block(100, 200, 0.5, 2.0, 0.0)
	var sim := CarrySim.new(balance, s)
	var m: MoverState = sim.add_mover(Vector2(0, 0))
	m.depth = 0.8
	m.move = 1.0
	for i: int in 90:
		sim.step(DT)
	assert_true(m.pos.x < 100.0, "the wardrobe stops you at the back (x %.0f)" % m.pos.x)
	m.move = 0.0
	_press(sim, m, &"back")
	m.move = 1.0
	for i: int in 25:
		sim.step(DT)
	m.move = 0.0
	assert_true(m.pos.x > 110.0 and m.pos.x < 190.0, "in front of it you walk on (x %.0f)" % m.pos.x)
	_press(sim, m, &"climb")
	assert_true(m.depth < 0.5, "and cannot walk into it from the front (%.2f)" % m.depth)


func test_house_furniture_blocks_match_the_rooms() -> void:
	var h: HouseData = load("res://resources/houses/family_house.tres") as HouseData
	var blocks: Array[Array] = h.layout.blocks()
	assert_true(blocks.size() > 10, "furniture, room walls and stairs (%d)" % blocks.size())
	var s: WalkSurfaces = h.layout.build_surfaces()
	for d: DoorData in h.layout.doors:
		var y: float = h.layout.floor_y[d.storey]
		assert_true(not s.blocked(d.x, 0.97, y, d.lane, 6.0), "the doorway at %d is clear to the back wall" % d.x)
		assert_true(not s.blocked(d.x, 0.0, y, d.lane + 1, 6.0), "and clear behind it at %d" % d.x)


## Owner: you could walk out of the house through its left and right walls at
## the back of a room. The outer wall is open only at the front door / windows.
func test_outer_walls_are_solid_beside_the_doors() -> void:
	for path: String in ["res://resources/houses/family_house.tres", "res://resources/houses/collector_attic.tres", "res://resources/houses/mansion.tres"]:
		var h: HouseData = load(path) as HouseData
		var s: WalkSurfaces = h.layout.build_surfaces()
		var x0: float = h.layout.house_x0()
		var y: float = h.layout.floor_y[0]
		assert_true(not s.blocked(x0, 0.0, y, 0), "%s: the front door is open" % path)
		assert_true(s.blocked(x0, 0.6, y, 0), "%s: the wall beside the front door is solid" % path)
		var sim := CarrySim.new(balance, s)
		var m: MoverState = sim.add_mover(Vector2(x0 - 60.0, y))
		m.grounded = true
		# The yard is a narrow path: W does not take you deeper than it.
		for i: int in 90:
			m.climb = true
			sim.step(DT)
		assert_true(m.depth <= HouseLayout.YARD_DEPTH + 0.02, "%s: the yard path is narrow (depth %.2f)" % [path, m.depth])
