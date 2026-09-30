extends TestCase
## Phase 15A.3: the warned power outage and the fuse box reset (PowerGrid).


func _grid() -> PowerGrid:
	var ev := HouseEventData.new()
	return PowerGrid.new(ev, Vector2(1000.0, 0.0), 1)


func _mover(at: Vector2, lane: int) -> MoverState:
	var m := MoverState.new()
	m.pos = at
	m.lane = lane
	m.grounded = true
	return m


func test_outage_needs_a_trigger_and_is_warned() -> void:
	var g := _grid()
	var movers: Array[MoverState] = []
	var never := func(_m: MoverState) -> bool: return false
	g.step(0.1, 5.0, 150.0, 90.0, movers, never)
	assert_eq(g.state, PowerGrid.State.ON, "not in the first seconds")
	g.step(0.1, 60.0, 150.0, 20.0, movers, never)
	assert_eq(g.state, PowerGrid.State.ON, "quiet and nothing valuable delivered")
	g.on_delivered(80)
	g.step(0.1, 60.0, 150.0, 20.0, movers, never)
	assert_eq(g.state, PowerGrid.State.ON, "a cheap box is no trigger")
	g.on_delivered(300)
	g.step(0.1, 60.0, 150.0, 20.0, movers, never)
	assert_eq(g.state, PowerGrid.State.WARNING, "a valuable delivery starts the warning")
	assert_eq(g.events[0]["type"], &"outage_warn")
	assert_near(g.light(), 1.0, 0.001, "lights still on while warned")
	for i: int in 50:
		g.step(0.1, 60.0 + i * 0.1, 150.0, 20.0, movers, never)
		if g.is_out():
			break
	assert_true(g.is_out(), "the fuses blow after the warning")
	assert_true(g.walk_mul() < 1.0, "walking is slower in the dark")


func test_noise_milestone_triggers_but_not_near_dawn() -> void:
	var g := _grid()
	var movers: Array[MoverState] = []
	var never := func(_m: MoverState) -> bool: return false
	g.step(0.1, 100.0, 20.0, 95.0, movers, never)
	assert_eq(g.state, PowerGrid.State.ON, "too close to dawn")
	g.step(0.1, 100.0, 90.0, 75.0, movers, never)
	assert_eq(g.state, PowerGrid.State.WARNING, "loud enough")


func test_fuse_reset_needs_a_free_mover_holding_at_the_box() -> void:
	var g := _grid()
	g.state = PowerGrid.State.OUT
	var m := _mover(Vector2(1000.0, 0.0), 1)
	var movers: Array[MoverState] = [m]
	var hold := func(x: MoverState) -> bool: return x.grab
	m.lane = 0
	assert_true(not g.can_fix(m), "wrong row")
	m.lane = 1
	m.item = ItemState.new()
	assert_true(not g.can_fix(m), "hands full")
	m.item = null
	assert_true(g.can_fix(m))
	m.grab = true
	for i: int in 10:
		g.step(0.1, 80.0, 100.0, 0.0, movers, hold)
	assert_true(g.progress > 0.3 and g.is_out(), "half way there")
	m.grab = false
	var before: float = g.progress
	g.step(0.5, 81.0, 99.0, 0.0, movers, hold)
	assert_true(g.progress < before and g.progress > 0.0, "letting go loses a little")
	m.grab = true
	var restored: bool = false
	for i: int in 40:
		g.step(0.1, 82.0, 98.0, 0.0, movers, hold)
		for e: Dictionary in g.events:
			if e["type"] == &"power_restored":
				restored = true
				assert_eq(e["mover"], m.id)
	assert_true(restored and g.state == PowerGrid.State.RESTORED, "power back")
	assert_near(g.walk_mul(), 1.0, 0.001)
	g.on_delivered(900)
	g.step(0.1, 90.0, 90.0, 100.0, movers, hold)
	assert_eq(g.state, PowerGrid.State.RESTORED, "once per shift")


func test_state_round_trip_for_net_and_replay() -> void:
	var g := _grid()
	g.state = PowerGrid.State.OUT
	g.progress = 0.4
	g.fixer = 2
	var h := _grid()
	h.set_state(g.pack())
	assert_eq(h.state, PowerGrid.State.OUT)
	assert_near(h.progress, 0.4, 0.001)
	assert_eq(h.fixer, 2)
	h.set_state(PackedFloat32Array())
	assert_eq(h.state, PowerGrid.State.OUT, "an empty state (old clip) changes nothing")


func test_dark_slows_only_movers_without_a_flashlight() -> void:
	GameManager.balance = load(GameManager.BALANCE_PATH) as GameBalance
	var layout: HouseLayout = (load("res://resources/houses/family_house.tres") as HouseData).layout
	var speeds: Array[float] = []
	for torch: bool in [false, true]:
		for dark: bool in [false, true]:
			var sim := CarrySim.new(GameManager.balance, layout.build_surfaces())
			var m: MoverState = sim.add_mover(Vector2(layout.house_x0() + 120.0, layout.floor_y[0]))
			m.grounded = true
			if torch:
				m.tool = ToolData.new()
				m.tool.light_radius_mul = 1.6
			sim.dark_walk_mul = 0.75 if dark else 1.0
			m.move = 1.0
			for i: int in 30:
				sim.step(1.0 / 60.0)
			speeds.append(m.speed_mul)
	assert_true(speeds[1] < speeds[0], "dark is slower")
	assert_near(speeds[3], speeds[2], 0.001, "a flashlight walks as fast in the dark")


func test_every_catalog_house_has_a_reachable_fuse_box() -> void:
	for h: HouseData in (load("res://resources/catalog.tres") as Catalog).houses:
		var has: bool = false
		for ev: HouseEventData in h.events:
			has = has or ev.kind == &"outage"
		assert_true(has, "%s has the outage" % h.id)
		var l: HouseLayout = h.layout
		var nav := NavGraph.new(l.build_surfaces())
		var d: float = nav.distance(l.spawn_point(), false, l.fuse_point(), false, 0, l.fuse_lane())
		assert_true(d < INF, "%s: the fuse box can be walked to" % h.id)
		assert_true(l.room_at(l.fuse_point(), l.fuse_lane()) == l.fuse_room_index(), "%s: the point is in its room" % h.id)
	var gen: HouseData = HouseGenerator.house(7, load("res://resources/themes/suburb.tres") as ThemeData)
	assert_true(not gen.events.is_empty(), "generated houses get the theme's events")
