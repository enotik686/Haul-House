extends TestCase
## Phase 15A.4: spare-mover jobs. A free mate with a flashlight lights the way
## (the stairs go faster, the dark does not slow the carrier); a free mate in
## the van's drop frame packs every delivery for loader_bonus more.

const DT: float = 1.0 / 60.0


func _house() -> Array:
	GameManager.balance = load(GameManager.BALANCE_PATH) as GameBalance
	var house: HouseData = load("res://resources/houses/family_house.tres")
	var sim := CarrySim.new(GameManager.balance, house.layout.build_surfaces())
	sim.delivery_zone = house.layout.delivery_zone()
	return [house, sim]


func test_a_flashlight_mate_lights_the_way() -> void:
	var w: Array = _house()
	var house: HouseData = w[0]
	var sim: CarrySim = w[1]
	var carrier: MoverState = sim.add_mover(Vector2(250.0, 0.0))
	carrier.grounded = true
	var it: ItemState = sim.add_item(house.items[0], Vector2(250.0, 0.0))
	carrier.pos.x = sim.grip_pos(it, 0).x
	assert_true(sim.try_grab(carrier))
	sim.dark_walk_mul = 0.75
	carrier.move = 1.0
	for i: int in 10:
		sim.step(DT)
	var dark: float = carrier.speed_mul
	var mate: MoverState = sim.add_mover(carrier.pos + Vector2(-60.0, 0.0))
	mate.grounded = true
	mate.tool = ToolData.new()
	mate.tool.light_radius_mul = 1.6
	assert_eq(sim.lit_by(carrier), mate.id)
	for i: int in 10:
		sim.step(DT)
	assert_true(carrier.speed_mul > dark, "the dark no longer slows the carrier")


func test_a_loader_at_the_van_packs_for_more() -> void:
	var w: Array = _house()
	var house: HouseData = w[0]
	var sim: CarrySim = w[1]
	var zone: Rect2 = sim.delivery_zone
	var values: Array[int] = []
	for with_loader: bool in [false, true]:
		var s2 := CarrySim.new(GameManager.balance, house.layout.build_surfaces())
		s2.delivery_zone = zone
		var carrier: MoverState = s2.add_mover(Vector2(zone.end.x + 60.0, 0.0))
		carrier.grounded = true
		var it: ItemState = s2.add_item(house.items[0], Vector2(zone.end.x + 60.0, 0.0))
		carrier.pos.x = s2.grip_pos(it, 0).x
		s2.try_grab(carrier)
		if with_loader:
			var loader: MoverState = s2.add_mover(Vector2(zone.get_center().x, 0.0))
			loader.grounded = true
		for i: int in 60 * 6:
			carrier.move = -1.0
			s2.step(DT)
			if it.delivered:
				break
		assert_true(it.delivered)
		values.append(s2.money)
	assert_eq(values[1], values[0] + roundi(values[0] * GameManager.balance.loader_bonus), "packed for more")


## A pass: a box let go at a run flies on; a mate catches it in the air.
func test_a_box_let_go_at_a_run_flies_and_can_be_caught() -> void:
	var w: Array = _house()
	var house: HouseData = w[0]
	var sim: CarrySim = w[1]
	var box: ItemData = load("res://resources/items/box.tres")
	var m: MoverState = sim.add_mover(Vector2(200.0, 0.0))
	m.grounded = true
	var it: ItemState = sim.add_item(box, Vector2(200.0, 0.0))
	m.pos.x = sim.grip_pos(it, 0).x
	assert_true(sim.try_grab(m))
	m.move = 1.0
	for i: int in 40:
		sim.step(DT)
	var from_x: float = it.center.x
	m.move = 0.0
	sim.release(m)
	var tossed: bool = false
	for e: Dictionary in sim.events:
		tossed = tossed or e["type"] == &"tossed"
	assert_true(tossed, "a pass")
	# A mate ahead catches it as it comes down.
	var mate: MoverState = sim.add_mover(Vector2(from_x + 110.0, 0.0))
	mate.grounded = true
	var caught: bool = false
	for i: int in 90:
		sim.step(DT)
		if not caught and sim.nearest_free_grip(mate, GameManager.balance.grab_radius).x == it.id:
			caught = sim.try_grab(mate)
		if caught:
			break
	assert_true(caught, "caught in the air")
	assert_near(it.integrity, 100.0, 0.01, "whole")


## Together it is less scary: a mate close by halves the fear.
func test_together_it_is_less_scary() -> void:
	var w: Array = _house()
	var house: HouseData = w[0]
	var h := House.new()
	h.layout = house.layout
	h.sim = w[1]
	var m: MoverState = h.sim.add_mover(Vector2(300.0, 0.0))
	assert_true(not h._has_mate_near(m), "alone")
	h.sim.add_mover(Vector2(380.0, 0.0))
	assert_true(h._has_mate_near(m), "a mate close by")
	h.free()


func test_a_tool_goes_hand_to_hand() -> void:
	var w: Array = _house()
	var sim: CarrySim = w[1]
	var a: MoverState = sim.add_mover(Vector2(300.0, 0.0))
	var b: MoverState = sim.add_mover(Vector2(340.0, 0.0))
	var lamp := ToolData.new()
	lamp.light_radius_mul = 1.6
	sim.rack = ToolRack.new()
	sim.rack.setup([lamp] as Array[ToolData], 100.0, 200.0, 0.0, 1)
	sim.request_gear(a, 0, true)
	assert_true(a.tool != null and a.tool.light_radius_mul > 1.0, "took the flashlight")
	assert_eq(sim.give_target(a), b.id)
	assert_true(sim.give_tool(a, b))
	assert_true(b.tool != null and b.tool.light_radius_mul > 1.0, "the mate has it now")
	assert_true(a.tool == null or a.tool.light_radius_mul <= 1.0, "and not me")
	assert_eq(sim.give_target(a), -1, "nothing left to give")
	b.pos.x = 900.0
	assert_true(not sim.give_tool(b, a), "too far apart")


func test_a_boost_from_a_mate_goes_higher() -> void:
	var w: Array = _house()
	var sim: CarrySim = w[1]
	var a: MoverState = sim.add_mover(Vector2(300.0, 0.0))
	var b: MoverState = sim.add_mover(Vector2(320.0, 0.0))
	a.grounded = true
	b.grounded = true
	var peak := func() -> float:
		var top: float = a.pos.y
		a.jump = true
		for i: int in 80:
			sim.step(DT)
			a.jump = false
			top = minf(top, a.pos.y)
		for i: int in 60:
			sim.step(DT)
		return -top
	var plain: float = peak.call()
	b.emote = MoverState.BOOST_EMOTE
	assert_eq(sim.boost_helper(a), b.id)
	var boosted: float = peak.call()
	assert_true(boosted > plain * 1.6, "much higher off the hands: %.0f vs %.0f" % [boosted, plain])
	assert_true(boosted < HouseLayout.WALL_H, "still below a wall")
