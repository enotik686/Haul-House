extends TestCase
## Phase 15A.3: house events. The warned power outage with the fuse box reset
## (PowerGrid), the jammed door (DoorJam) and the seeded deck (HouseEvents).

const NEVER := 0


func _balance() -> GameBalance:
	GameManager.balance = load(GameManager.BALANCE_PATH) as GameBalance
	return GameManager.balance


func _sim(movers: Array[MoverState] = []) -> CarrySim:
	var sim := CarrySim.new(_balance(), WalkSurfaces.new())
	for m: MoverState in movers:
		m.id = sim.movers.size()
		sim.movers.append(m)
	return sim


func _grid() -> PowerGrid:
	var g := PowerGrid.new(HouseEventData.new(), 0, Vector2(1000.0, 0.0), 1)
	g.armed = true
	return g


func _mover(at: Vector2, lane: int) -> MoverState:
	var m := MoverState.new()
	m.pos = at
	m.lane = lane
	m.grounded = true
	return m


func _hold(m: MoverState) -> bool:
	return m.grab


func test_outage_needs_a_trigger_and_is_warned() -> void:
	var g := _grid()
	var sim := _sim()
	g.step(0.1, 5.0, 150.0, 90.0, sim, _hold)
	assert_eq(g.state, HouseEvent.State.IDLE, "not in the first seconds")
	g.step(0.1, 60.0, 150.0, 20.0, sim, _hold)
	assert_eq(g.state, HouseEvent.State.IDLE, "quiet and nothing valuable delivered")
	g.on_delivered(80)
	g.step(0.1, 60.0, 150.0, 20.0, sim, _hold)
	assert_eq(g.state, HouseEvent.State.IDLE, "a cheap box is no trigger")
	g.on_delivered(300)
	g.armed = false
	g.step(0.1, 60.0, 150.0, 20.0, sim, _hold)
	assert_eq(g.state, HouseEvent.State.IDLE, "waits for its turn in the deck")
	g.armed = true
	g.step(0.1, 60.0, 150.0, 20.0, sim, _hold)
	assert_eq(g.state, HouseEvent.State.WARNING, "a valuable delivery starts the warning")
	assert_eq(g.events[0]["phase"], &"warn")
	assert_near(g.light(), 1.0, 0.001, "lights still on while warned")
	for i: int in 50:
		g.step(0.1, 60.0 + i * 0.1, 150.0, 20.0, sim, _hold)
		if g.is_out():
			break
	assert_true(g.is_out(), "the fuses blow after the warning")
	assert_true(g.walk_mul() < 1.0, "walking is slower in the dark")


func test_noise_milestone_triggers_but_not_near_dawn() -> void:
	var g := _grid()
	var sim := _sim()
	g.step(0.1, 100.0, 20.0, 95.0, sim, _hold)
	assert_eq(g.state, HouseEvent.State.IDLE, "too close to dawn")
	g.step(0.1, 100.0, 90.0, 75.0, sim, _hold)
	assert_eq(g.state, HouseEvent.State.WARNING, "loud enough")


func test_fuse_reset_needs_a_free_mover_holding_at_the_box() -> void:
	var g := _grid()
	g.state = HouseEvent.State.ACTIVE
	var m := _mover(Vector2(1000.0, 0.0), 1)
	var sim := _sim([m])
	m.lane = 0
	assert_true(not g.can_fix(m), "wrong row")
	m.lane = 1
	m.item = ItemState.new()
	assert_true(not g.can_fix(m), "hands full")
	m.item = null
	assert_true(g.can_fix(m))
	m.grab = true
	for i: int in 10:
		g.step(0.1, 80.0, 100.0, 0.0, sim, _hold)
	assert_true(g.progress > 0.3 and g.is_out(), "half way there")
	m.grab = false
	var before: float = g.progress
	g.step(0.5, 81.0, 99.0, 0.0, sim, _hold)
	assert_true(g.progress < before and g.progress > 0.0, "letting go loses a little")
	m.grab = true
	var restored: bool = false
	for i: int in 40:
		g.step(0.1, 82.0, 98.0, 0.0, sim, _hold)
		for e: Dictionary in g.events:
			if e["type"] == &"house_event" and e["phase"] == &"end":
				restored = true
				assert_eq(e["mover"], m.id)
	assert_true(restored and g.state == HouseEvent.State.DONE, "power back")
	assert_near(g.walk_mul(), 1.0, 0.001)
	g.on_delivered(900)
	g.step(0.1, 90.0, 90.0, 100.0, sim, _hold)
	assert_eq(g.state, HouseEvent.State.DONE, "once per shift")


func test_state_round_trip_for_net_and_replay() -> void:
	var g := _grid()
	g.state = HouseEvent.State.ACTIVE
	g.progress = 0.4
	g.fixer = 2
	var h := _grid()
	var sim := _sim()
	h.set_state(g.pack(), sim)
	assert_eq(h.state, HouseEvent.State.ACTIVE)
	assert_near(h.progress, 0.4, 0.001)
	assert_eq(h.fixer, 2)
	h.set_state(PackedFloat32Array(), sim)
	assert_eq(h.state, HouseEvent.State.ACTIVE, "an empty state (old clip) changes nothing")


func test_dark_slows_only_movers_without_a_flashlight() -> void:
	var layout: HouseLayout = (load("res://resources/houses/family_house.tres") as HouseData).layout
	var speeds: Array[float] = []
	for torch: bool in [false, true]:
		for dark: bool in [false, true]:
			var sim := CarrySim.new(_balance(), layout.build_surfaces())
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


func test_every_catalog_house_has_events_and_a_reachable_fuse_box() -> void:
	for h: HouseData in (load("res://resources/catalog.tres") as Catalog).houses:
		var kinds: Array[StringName] = []
		for ev: HouseEventData in h.events:
			kinds.append(ev.kind)
		assert_true(kinds.has(&"outage") and kinds.has(&"jam"), "%s has the outage and the jam" % h.id)
		var l: HouseLayout = h.layout
		var nav := NavGraph.new(l.build_surfaces())
		var d: float = nav.distance(l.spawn_point(), false, l.fuse_point(), false, 0, l.fuse_lane())
		assert_true(d < INF, "%s: the fuse box can be walked to" % h.id)
		assert_true(l.room_at(l.fuse_point(), l.fuse_lane()) == l.fuse_room_index(), "%s: the point is in its room" % h.id)
	var gen: HouseData = HouseGenerator.house(7, load("res://resources/themes/suburb.tres") as ThemeData)
	assert_true(not gen.events.is_empty(), "generated houses get the theme's events")


## The front-row / back-row doorway nearest the crew jams: nobody walks
## through, forcing it (or waiting) opens it again.
func test_jammed_door_blocks_movers_until_forced() -> void:
	var house: HouseData = load("res://resources/houses/family_house.tres")
	var l: HouseLayout = house.layout
	var sim := CarrySim.new(_balance(), l.build_surfaces())
	var d: Array = sim.surfaces.door(0)
	var m: MoverState = sim.add_mover(Vector2(d[0], d[1]) + Vector2(150.0, 0.0))
	m.lane = mini(d[2], d[3])
	m.grounded = true
	var jam := DoorJam.new(load("res://resources/events/door_jam.tres") as HouseEventData, 0, l)
	jam.armed = true
	jam.on_delivered(900)
	for i: int in 60:
		jam.step(0.1, 100.0, 100.0, 0.0, sim, _hold)
	assert_eq(jam.state, HouseEvent.State.ACTIVE, "warned, then jammed")
	assert_true(sim.surfaces.is_jammed(jam.target), "the surfaces know")
	# Walk into the doorway and press W: the back wall stays a wall.
	var dd: Array = sim.surfaces.door(jam.target)
	m.pos = Vector2(dd[0], dd[1])
	m.lane = jam.lane
	m.depth = 0.9
	for i: int in 90:
		m.climb = true
		sim.step(1.0 / 60.0)
	assert_eq(m.lane, jam.lane, "cannot walk through a jammed door")
	m.climb = false
	m.depth = 0.5
	assert_true(jam.can_fix(m), "can force it from the front")
	m.grab = true
	var forced: bool = false
	for i: int in 40:
		jam.step(0.1, 110.0, 90.0, 0.0, sim, _hold)
		for e: Dictionary in jam.events:
			forced = forced or (e["type"] == &"noise")
	assert_eq(jam.state, HouseEvent.State.DONE, "forced open")
	assert_true(forced, "forcing a door is loud")
	assert_true(not sim.surfaces.is_jammed(jam.target), "passable again")
	# Waiting also works.
	var jam2 := DoorJam.new(load("res://resources/events/door_jam.tres") as HouseEventData, 0, l)
	jam2.armed = true
	jam2.state = HouseEvent.State.ACTIVE
	jam2._choose_target(0)
	jam2.timer = jam2.data.active_seconds
	jam2._begin(sim)
	m.grab = false
	for i: int in 300:
		jam2.step(0.1, 120.0, 80.0, 0.0, sim, _hold)
	assert_eq(jam2.state, HouseEvent.State.DONE, "it gives way by itself")
	assert_true(not sim.surfaces.is_jammed(0))


func test_deck_is_seeded_and_plays_one_event_at_a_time() -> void:
	_balance()
	var house: HouseData = load("res://resources/houses/family_house.tres")
	var a := HouseEvents.new()
	a.setup(house, 42)
	var b := HouseEvents.new()
	b.setup(house, 42)
	assert_eq(a.deck, b.deck, "same seed, same deck")
	assert_eq(a.deck.size(), mini(house.events_per_shift, house.events.size()))
	var armed: int = 0
	for r: HouseEvent in a.runners:
		armed += int(r.armed)
	assert_eq(armed, 1, "one card at a time")
	var first: HouseEvent = a.runners[a.deck[0]]
	first.state = HouseEvent.State.DONE
	var sim := CarrySim.new(GameManager.balance, house.layout.build_surfaces())
	a.gap_seconds = 5.0
	a.step(3.0, 100.0, 100.0, 0.0, sim, _hold)
	assert_true(not a.runners[a.deck[1]].armed, "the house catches its breath")
	a.step(3.0, 103.0, 97.0, 0.0, sim, _hold)
	assert_true(a.runners[a.deck[1]].armed, "then the next card")
	var c := HouseEvents.new()
	c.setup(house, 42)
	c.set_state(a.pack(), sim)
	assert_eq(c.runners[a.deck[0]].state, HouseEvent.State.DONE, "mirrors the host")


func _house_sim(house: HouseData) -> CarrySim:
	var sim := CarrySim.new(_balance(), house.layout.build_surfaces())
	for i: int in house.items.size():
		var it: ItemState = sim.add_item(house.items[i], house.item_positions[i])
		it.lane = house.item_lanes[i] if i < house.item_lanes.size() else 0
	return sim


## Moving furniture: an item upstairs crawls to the stairwell and tumbles
## down unless somebody grabs it; grabbing it ends the event.
func test_furniture_crawls_to_the_stairwell_unless_caught() -> void:
	var house: HouseData = load("res://resources/houses/family_house.tres")
	var ev: HouseEventData = load("res://resources/events/furniture_shove.tres")
	for catch_it: bool in [false, true]:
		var sim := _house_sim(house)
		var m: MoverState = sim.add_mover(house.layout.spawn_point())
		m.grounded = true
		var shove := FurnitureShove.new(ev, 0)
		shove.armed = true
		shove.on_delivered(900)
		shove.step(0.05, 100.0, 100.0, 0.0, sim, _hold)
		assert_eq(shove.state, HouseEvent.State.WARNING, "an item is picked and rattles first")
		var it: ItemState = sim.items[shove.target]
		var start: Vector2 = it.base
		assert_true(not is_nan(shove._stairwell_x(it, sim)), "prefers loot next to a stairwell")
		var fell: bool = false
		var caught_by: int = -2
		var moved: float = 0.0
		for i: int in 60 * 30:
			sim.step(1.0 / 60.0)
			shove.step(1.0 / 60.0, 100.0 + i / 60.0, 90.0, 0.0, sim, _hold)
			fell = fell or not it.grounded
			moved = maxf(moved, it.base.distance_to(start))
			if catch_it and shove.state == HouseEvent.State.ACTIVE and it.base.distance_to(start) > 20.0 and not it.is_held():
				# Somebody got there: they hold it now.
				m.pos = it.base
				m.lane = it.lane
				it.holders[0] = m.id
				m.item = it
				m.grip = 0
			for e: Dictionary in shove.events:
				if e["type"] == &"house_event" and e["phase"] == &"end":
					caught_by = e["mover"]
			if shove.state == HouseEvent.State.DONE:
				break
		assert_eq(shove.state, HouseEvent.State.DONE, "it ends")
		assert_true(moved > 20.0, "it really moved")
		# Left alone after the push it goes on down the flight by itself.
		for i: int in 60 * 5:
			sim.step(1.0 / 60.0)
		fell = fell or it.base.y > start.y + 100.0
		if catch_it:
			assert_eq(caught_by, m.id, "the one holding it stopped it")
		elif not is_nan(shove._stairwell_x(it, sim)):
			assert_true(fell, "upstairs it goes over the edge")


## False loot: a hidden decoy appears far from the crew, whispers, shrieks
## when grabbed and never counts as cargo.
func test_false_loot_shrieks_and_never_counts() -> void:
	var house: HouseData = load("res://resources/houses/family_house.tres")
	var sim := _house_sim(house)
	var cargo: int = sim.cargo_count()
	var fake_data: ItemData = house.items[1].duplicate()
	fake_data.bonus = true
	var fake: ItemState = sim.add_item(fake_data, house.layout.attic_point())
	fake.decoy = true
	fake.delivered = true
	assert_eq(sim.cargo_count(), cargo, "the decoy is not cargo")
	var m: MoverState = sim.add_mover(house.layout.spawn_point())
	m.grounded = true
	var lure := FalseLoot.new(load("res://resources/events/false_loot.tres") as HouseEventData, 0, house.layout, fake.id)
	lure.armed = true
	lure.on_delivered(900)
	for i: int in 50:
		sim.step(0.1)
		lure.step(0.1, 100.0, 100.0, 0.0, sim, _hold)
	assert_eq(lure.state, HouseEvent.State.ACTIVE)
	assert_true(not fake.delivered, "it is out in a room")
	assert_true(fake.base.distance_to(m.pos) > 300.0, "far from the crew")
	# Somebody goes for it.
	m.pos = sim.grip_pos(fake, 0) + Vector2(0.0, GameManager.balance.reach_height)
	m.lane = fake.lane
	m.stun = 0.0
	assert_true(not sim.try_grab(m), "it cannot be held")
	var shriek: bool = false
	lure.step(0.1, 105.0, 95.0, 0.0, sim, _hold)
	for e: Dictionary in lure.events:
		shriek = shriek or (e["type"] == &"noise" and e["amount"] >= 20.0)
	assert_eq(lure.state, HouseEvent.State.DONE, "sprung")
	assert_true(shriek, "it shrieks")
	assert_true(fake.delivered and m.item == null, "and is gone")
	assert_true(not sim.all_delivered() or cargo == 0, "all_delivered ignores it")


## A job for two: the rubble closes a flight for movers until two hold E.
func test_rubble_needs_two() -> void:
	var house: HouseData = load("res://resources/houses/family_house.tres")
	var sim := _house_sim(house)
	var ev: HouseEventData = load("res://resources/events/stair_rubble.tres")
	var a: MoverState = sim.add_mover(house.layout.spawn_point())
	a.grounded = true
	var rb := StairRubble.new(ev, 0, house.layout)
	rb.armed = true
	rb.on_delivered(900)
	for i: int in 60:
		rb.step(0.1, 100.0, 100.0, 0.0, sim, _hold)
	assert_eq(rb.state, HouseEvent.State.ACTIVE)
	assert_true(sim.surfaces.closed_stairs.has(rb.target), "the flight is closed")
	sim.surfaces.mover_query = true
	var seg: PackedVector2Array = sim.surfaces.stairs()[rb.target]
	var mid: Vector2 = (seg[0] + seg[1]) * 0.5
	var hit: WalkSurfaces.Hit = sim.surfaces.surface_at(mid.x, mid.y - 2.0, -INF, rb.lane)
	assert_true(hit == null or not hit.stairs, "no stairs for movers")
	sim.surfaces.mover_query = false
	a.pos = rb.spot
	a.lane = rb.lane
	a.grab = true
	for i: int in 40:
		rb.step(0.1, 110.0, 90.0, 0.0, sim, _hold)
	assert_eq(rb.state, HouseEvent.State.ACTIVE, "one alone cannot")
	var b: MoverState = sim.add_mover(rb.spot + Vector2(20.0, 0.0))
	b.lane = rb.lane
	b.grounded = true
	b.grab = true
	for i: int in 40:
		rb.step(0.1, 115.0, 85.0, 0.0, sim, _hold)
	assert_eq(rb.state, HouseEvent.State.DONE, "two together can")
	assert_true(not sim.surfaces.closed_stairs.has(rb.target), "open again")


func test_bob_lends_a_hand_with_the_rubble() -> void:
	var house: HouseData = load("res://resources/houses/family_house.tres")
	var sim := _house_sim(house)
	var ev: HouseEventData = load("res://resources/events/stair_rubble.tres")
	var rb := StairRubble.new(ev, 0, house.layout)
	var hev := HouseEvents.new()
	hev.runners.append(rb)
	rb._choose_target(0)
	rb.state = HouseEvent.State.ACTIVE
	rb.timer = 60.0
	rb._begin(sim)
	var player: MoverState = sim.add_mover(rb.spot)
	player.lane = rb.lane
	player.grounded = true
	var bob_body: MoverState = sim.add_mover(rb.spot + Vector2(-260.0, 0.0))
	bob_body.lane = rb.lane
	bob_body.grounded = true
	var bob := BotBrain.new(GameManager.balance.bot, sim, NavGraph.new(sim.surfaces), bob_body, player, 9)
	bob.house_events = hev
	for i: int in 60 * 12:
		player.grab = true
		bob.think(1.0 / 60.0)
		sim.step(1.0 / 60.0)
		rb.step(1.0 / 60.0, 120.0, 80.0, 0.0, sim, func(m: MoverState) -> bool: return m.grab)
		if rb.state == HouseEvent.State.DONE:
			break
	assert_eq(rb.state, HouseEvent.State.DONE, "Bob came and they cleared it")
	assert_true(rb.progress >= 1.0, "cleared, not given way by itself")
