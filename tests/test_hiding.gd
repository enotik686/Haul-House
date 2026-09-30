extends TestCase
## Phase 15A.3a: hiding spots. Wardrobes and bushes from the layout; E with
## empty hands gets in, a load blocks it; hiding is heard (more at a run and
## in a spot used lately), never forever, and monsters do not see you.

const DT: float = 1.0 / 60.0


func _house() -> Array:
	GameManager.balance = load(GameManager.BALANCE_PATH) as GameBalance
	var house: HouseData = load("res://resources/houses/family_house.tres")
	var sim := CarrySim.new(GameManager.balance, house.layout.build_surfaces())
	sim.hides = house.layout.hide_spots().duplicate(true)
	return [house, sim]


func _at_spot(sim: CarrySim, i: int) -> MoverState:
	var h: Dictionary = sim.hides[i]
	var m: MoverState = sim.add_mover(Vector2(float(h["x"]) + 10.0, float(h["y"])))
	m.lane = int(h["lane"])
	m.grounded = true
	return m


func _press(sim: CarrySim, m: MoverState) -> void:
	m.grab = true
	sim.step(DT)
	m.grab = false
	sim.step(DT)


func test_every_catalog_house_has_wardrobes_and_a_bush() -> void:
	for h: HouseData in (load("res://resources/catalog.tres") as Catalog).houses:
		var kinds: Dictionary = {}
		for s: Dictionary in h.layout.hide_spots():
			kinds[s["kind"]] = int(kinds.get(s["kind"], 0)) + 1
		assert_true(int(kinds.get(&"wardrobe", 0)) >= 2, "%s: wardrobes indoors" % h.id)
		assert_true(int(kinds.get(&"bush", 0)) >= 1, "%s: a bush in the yard" % h.id)
		# The wardrobes can be walked to.
		var nav := NavGraph.new(h.layout.build_surfaces())
		for s: Dictionary in h.layout.hide_spots():
			var d: float = nav.distance(h.layout.spawn_point(), false, Vector2(s["x"], s["y"]), false, 0, int(s["lane"]))
			assert_true(d < INF, "%s: spot at %s reachable" % [h.id, s["x"]])


func test_e_hides_and_e_gets_out() -> void:
	var w: Array = _house()
	var sim: CarrySim = w[1]
	var m: MoverState = _at_spot(sim, 0)
	_press(sim, m)
	assert_true(m.hidden, "in")
	m.move = 1.0
	var x: float = m.pos.x
	for i: int in 30:
		sim.step(DT)
	assert_near(m.pos.x, x, 0.01, "a hidden mover keeps still")
	m.move = 0.0
	_press(sim, m)
	assert_true(not m.hidden, "out")


func test_a_load_blocks_the_way_in() -> void:
	var w: Array = _house()
	var sim: CarrySim = w[1]
	var m: MoverState = _at_spot(sim, 0)
	m.item = ItemState.new()
	assert_true(not sim.enter_hide(m, 0), "carrying: no")
	m.item = null
	assert_true(sim.enter_hide(m, 0), "hands free: yes")
	var other: MoverState = _at_spot(sim, 0)
	assert_true(not sim.enter_hide(other, 0), "one per spot")


func _entry_noise(sim: CarrySim) -> float:
	for e: Dictionary in sim.events:
		if e["type"] == &"noise" and e["kind"] == &"hide":
			return e["amount"]
	return 0.0


func test_running_in_and_reuse_are_louder() -> void:
	var w: Array = _house()
	var sim: CarrySim = w[1]
	var m: MoverState = _at_spot(sim, 0)
	sim.events.clear()
	sim.enter_hide(m, 0)
	var calm: float = _entry_noise(sim)
	sim.leave_hide(m)
	sim.events.clear()
	sim.enter_hide(m, 0)
	var again: float = _entry_noise(sim)
	sim.leave_hide(m)
	sim.events.clear()
	m.vel.x = GameManager.balance.base_walk_speed
	sim.enter_hide(m, 0)
	var run: float = _entry_noise(sim)
	assert_true(calm > 0.0, "getting in is heard")
	assert_true(again > calm, "a spot used lately is louder")
	assert_true(run > again, "running in is louder still")


func test_nobody_hides_forever() -> void:
	var w: Array = _house()
	var sim: CarrySim = w[1]
	var m: MoverState = _at_spot(sim, 0)
	sim.enter_hide(m, 0)
	var burst: bool = false
	for i: int in int((GameManager.balance.hide_max_seconds + 1.0) / DT):
		sim.step(DT)
		for e: Dictionary in sim.events:
			burst = burst or (e["type"] == &"unhide" and e["burst"])
	assert_true(burst and not m.hidden, "bursts out, loudly")


func test_monsters_pass_a_hidden_mover_by() -> void:
	var w: Array = _house()
	var house: HouseData = w[0]
	var sim: CarrySim = w[1]
	var m: MoverState = _at_spot(sim, 0)
	sim.enter_hide(m, 0)
	var ms := MonsterSim.new(house.monster, sim, NavGraph.new(sim.surfaces))
	ms.wake(PackedVector2Array([m.pos + Vector2(20.0, 0.0)]), PackedInt32Array([m.lane]))
	for i: int in 120:
		sim.step(DT)
		ms.step(DT, 60.0)
	assert_true(m.stun <= 0.0 and m.hidden, "not seen, not caught")


## The Shadow loses a mover who hid right where it last had them: it sniffs
## the spot (a warning first) and, sure enough after more noise from inside,
## pulls them out. A quiet hider far from where it lost them is left alone.
func _hunter_at(house: HouseData, sim: CarrySim, at: Vector2, lane: int) -> MonsterSim:
	var ms := MonsterSim.new(house.monster, sim, NavGraph.new(sim.surfaces))
	ms.wake(PackedVector2Array([at]), PackedInt32Array([lane]))
	return ms


func test_noise_from_a_hiding_spot_gets_you_found() -> void:
	var w: Array = _house()
	var house: HouseData = w[0]
	var sim: CarrySim = w[1]
	var m: MoverState = _at_spot(sim, 0)
	var h: Dictionary = sim.hides[0]
	var ms: MonsterSim = _hunter_at(house, sim, Vector2(float(h["x"]) - 300.0, float(h["y"])), int(h["lane"]))
	ms.hear(8.0, m.pos, m.lane, m.id)
	assert_eq(ms.hunt_target, m.id, "it heard them")
	sim.enter_hide(m, 0)
	var sniffed: bool = false
	var found: bool = false
	for i: int in 60 * 12:
		sim.step(DT)
		ms.step(DT, 60.0)
		for e: Dictionary in ms.events:
			sniffed = sniffed or e["type"] == &"sniff"
			found = found or e["type"] == &"found"
		# A whimper from inside while it is there.
		if ms.suspect == 0 and i % 30 == 0:
			ms.hear(4.0, m.pos, m.lane, m.id)
		if found:
			break
	assert_true(sniffed, "a warning first: it sniffs")
	assert_true(found, "then it pulls them out")
	assert_true(not m.hidden and m.stun > 0.0, "out and caught")


func test_a_quiet_hider_far_from_it_is_left_alone() -> void:
	var w: Array = _house()
	var house: HouseData = w[0]
	var sim: CarrySim = w[1]
	var m: MoverState = _at_spot(sim, 0)
	sim.enter_hide(m, 0)
	var h: Dictionary = sim.hides[0]
	var ms: MonsterSim = _hunter_at(house, sim, Vector2(float(h["x"]) - 500.0, float(h["y"])), int(h["lane"]))
	for i: int in 60 * 8:
		sim.step(DT)
		ms.step(DT, 60.0)
	assert_true(m.hidden and m.stun <= 0.0, "safe while quiet")
	assert_eq(ms.suspect, -1, "nothing to suspect")
