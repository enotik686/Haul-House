extends TestCase
## Phase 8 content: every house in the catalog is playable, and the generic
## behaviors behind items, tools and monsters work from data alone.

const DT: float = 1.0 / 60.0

var balance: GameBalance = load("res://resources/balance.tres") as GameBalance
var catalog: Catalog = load("res://resources/catalog.tres") as Catalog


func test_catalog_size() -> void:
	assert_true(catalog.houses.size() >= 3, "3+ houses")
	assert_eq(catalog.tools.size(), 6, "six tools")
	var item_ids: Dictionary = {}
	var monsters: Dictionary = {}
	for h: HouseData in catalog.houses:
		assert_eq(h.items.size(), h.item_positions.size(), "%s: one position per item" % h.id)
		assert_true(h.monster != null, "%s has a monster" % h.id)
		monsters[h.monster.id] = true
		for it: ItemData in h.items:
			item_ids[it.id] = true
	assert_true(item_ids.size() >= 10, "10+ distinct items in houses, got %d" % item_ids.size())
	assert_true(monsters.size() >= 3, "3 monsters across houses, got %d" % monsters.size())
	for t: ToolData in catalog.tools:
		assert_true(catalog.tool_by_id(t.id) == t, "tool lookup %s" % t.id)


func test_every_house_is_playable() -> void:
	# Geometry and reachability: see test_house_scene.
	for h: HouseData in catalog.houses:
		assert_true(h.layout != null, "%s has a layout" % h.id)
		assert_true(h.scene != null and h.scene.resource_path == "res://scenes/house/house.tscn", "%s uses the house scene" % h.id)
		assert_eq(h.item_lanes.size(), h.items.size(), "%s: a lane per item" % h.id)


func _flat() -> CarrySim:
	var s := WalkSurfaces.new()
	s.add_floor(Vector2(-700, 0), Vector2(1600, 0))
	s.add_stairs(Vector2(300, 0), Vector2(650, -280))
	s.add_floor(Vector2(650, -280), Vector2(1600, -280))
	var sim := CarrySim.new(balance, s)
	sim.rng.seed = 7
	return sim


func _sum(events: Array[Dictionary], kind: StringName) -> float:
	var total: float = 0.0
	for e: Dictionary in events:
		if e["type"] == &"noise" and e["kind"] == kind:
			total += e["amount"]
	return total


func test_aquarium_spills_when_tilted() -> void:
	var sim := _flat()
	var aq: ItemData = load("res://resources/items/aquarium.tres")
	var it: ItemState = sim.add_item(aq, Vector2(500, -160))
	# Lying on the stairs it is tilted past the threshold and slides; hold it there.
	var events: Array[Dictionary] = []
	for i: int in 30:
		sim.step(DT)
		events.append_array(sim.events)
	assert_true(_sum(events, &"spill") > 0.0, "tilted aquarium sloshes loudly")
	assert_true(it.integrity < 100.0, "and loses water (integrity)")
	var level := _flat()
	var calm: ItemState = level.add_item(aq, Vector2(0, 0))
	var calm_events: Array[Dictionary] = []
	for i: int in 30:
		level.step(DT)
		calm_events.append_array(level.events)
	assert_near(_sum(calm_events, &"spill"), 0.0, 0.0001, "level aquarium is quiet")
	assert_near(calm.integrity, 100.0)


func test_clock_chimes_on_its_own() -> void:
	var sim := _flat()
	var clock: ItemData = load("res://resources/items/grandfather_clock.tres")
	sim.add_item(clock, Vector2(0, 0))
	var chimes: int = 0
	for i: int in roundi(100.0 / DT):
		sim.step(DT)
		for e: Dictionary in sim.events:
			if e["type"] == &"chime":
				chimes += 1
	assert_true(chimes >= 2 and chimes <= 4, "chimes every 25-45 s, got %d in 100 s" % chimes)


func test_rags_quiet_steps_and_cart_speed() -> void:
	var box: ItemData = load("res://resources/items/box.tres")
	var results: Dictionary = {}
	for tool_id: StringName in [&"", &"rags", &"cart"]:
		var sim := _flat()
		var it: ItemState = sim.add_item(box, Vector2(0, 0))
		var m: MoverState = sim.add_mover(Vector2(0, 0))
		m.tool = catalog.tool_by_id(tool_id)
		m.pos.x = sim.grip_pos(it, 0).x
		sim.try_grab(m)
		m.move = -1.0
		var events: Array[Dictionary] = []
		for i: int in 60:
			sim.step(DT)
			events.append_array(sim.events)
		results[tool_id] = [_sum(events, &"step"), absf(m.vel.x)]
	assert_true(results[&"rags"][0] < results[&""][0] * 0.6, "rags: much quieter steps")
	assert_true(results[&"rags"][1] < results[&""][1], "rags: slower")
	assert_true(results[&"cart"][1] > results[&""][1], "cart: faster on the flat")
	assert_true(results[&"cart"][0] > results[&""][0], "cart: louder")


func test_cart_is_slow_on_stairs() -> void:
	var sim := _flat()
	var m: MoverState = sim.add_mover(Vector2(450, -120))
	m.on_stairs = true
	m.tool = catalog.tool_by_id(&"cart")
	m.move = 1.0
	for i: int in 30:
		sim.step(DT)
	assert_true(m.on_stairs, "still on the stairs")
	assert_true(absf(m.vel.x) < balance.base_walk_speed, "cart drags on the stairs")


func test_straps_hold_longer() -> void:
	var sofa: ItemData = load("res://resources/items/sofa.tres")
	var broke: Dictionary = {}
	for tool_id: StringName in [&"", &"straps"]:
		var sim := _flat()
		var it: ItemState = sim.add_item(sofa, Vector2(0, 0))
		var a: MoverState = sim.add_mover(Vector2.ZERO)
		var b: MoverState = sim.add_mover(Vector2.ZERO)
		a.tool = catalog.tool_by_id(tool_id)
		a.pos.x = sim.grip_pos(it, 0).x
		sim.try_grab(a)
		b.pos.x = sim.grip_pos(it, 1).x
		sim.try_grab(b)
		# Pull to 3x ideal spacing: past the normal break (2.6), under straps (3.64).
		var ideal: float = sofa.ideal_grip_spacing(balance)
		a.pos.x = -ideal * 1.5
		b.pos.x = ideal * 1.5
		sim.step(DT)
		broke[tool_id] = not it.is_held()
	assert_true(broke[&""], "no straps: the grip tears")
	assert_true(not broke[&"straps"], "straps: still holding")


func test_mistress_is_drawn_to_light() -> void:
	var mistress: MonsterData = load("res://resources/monsters/mistress.tres")
	var speeds: Array[float] = []
	for tool_id: StringName in [&"", &"flashlight"]:
		var sim := _flat()
		var m: MoverState = sim.add_mover(Vector2(-600, 0))
		m.tool = catalog.tool_by_id(tool_id)
		var monster := MonsterSim.new(mistress, sim, NavGraph.new(sim.surfaces))
		monster.wake(PackedVector2Array([Vector2(1000, 0)]))
		monster.step(DT, 50.0)
		speeds.append(absf(monster.body.vel.x))
	assert_near(speeds[1], speeds[0] * mistress.light_attraction, 0.01, "faster towards a flashlight")


func test_fiddler_hears_voices_not_steps() -> void:
	var fiddler: MonsterData = load("res://resources/monsters/fiddler.tres")
	var shadow: MonsterData = load("res://resources/monsters/shadow.tres")
	assert_true(fiddler.hearing(&"step") < 0.3, "steps barely count")
	assert_near(fiddler.hearing(&"creak"), 1.0, 0.0001, "unlisted kinds count fully")
	assert_true(fiddler.voice_noise_per_sec > 0.0, "talking is noise to him")
	assert_near(shadow.voice_noise_per_sec, 0.0, 0.0001, "the shadow ignores voices")
	var radio: ToolData = catalog.tool_by_id(&"radio")
	assert_true(radio.voice_everywhere and radio.voice_noise_min_per_sec > 0.0, "a radio is heard even by the shadow")


## 15A.4: every item with a special behaviour teaches its rule at the object.
func test_special_items_carry_their_rule() -> void:
	for path: String in DirAccess.get_files_at("res://resources/items"):
		if not path.ends_with(".tres"):
			continue
		var d: ItemData = load("res://resources/items/" + path) as ItemData
		var special: bool = d.tilt_noise_per_sec > 0.0 or d.chime_noise > 0.0 or d.unhook_time > 0.0 \
				or d.flee_speed > 0.0 or d.carried_noise_mul > 1.0 or d.cushion
		if special:
			assert_true(not d.rule_text.is_empty(), "%s explains its rule" % d.id)


## Nights: a seeded pick, the same for the same seed; every kind can come up.
func test_nights_are_seeded_and_varied() -> void:
	var cat: Catalog = load("res://resources/catalog.tres")
	assert_true(cat.nights.size() >= 5, "five kinds of nights")
	assert_eq(NightData.pick(cat.nights, 1234), NightData.pick(cat.nights, 1234), "same seed, same night")
	var seen: Dictionary = {}
	for s: int in 400:
		seen[NightData.pick(cat.nights, s).id] = true
	assert_eq(seen.size(), cat.nights.size(), "every night comes up")
