extends TestCase
## The final rush: near dawn the whole house wakes and every monster rages.

func test_the_whole_house_wakes_before_dawn() -> void:
	GameManager.balance = load(GameManager.BALANCE_PATH) as GameBalance
	var b: GameBalance = GameManager.balance
	var data: HouseData = load("res://resources/houses/mansion.tres")
	var h := House.new()
	h.layout = data.layout
	h.sim = CarrySim.new(b, h.layout.build_surfaces())
	h.sim.add_mover(h.layout.spawn_point())
	var nav := NavGraph.new(h.sim.surfaces)
	for md: MonsterData in data.monsters_for(4):
		h.monsters.append(MonsterSim.new(md, h.sim, nav, h.monsters.size()))
	h.time_left = b.final_rush_seconds + b.final_rush_warning - 0.5
	var ev: Array[Dictionary] = h.rush_step()
	assert_eq(h.rush, 1, "warned first")
	assert_eq(ev[0]["phase"], &"warn")
	assert_eq(h.awake_count(), 0, "nobody up yet")
	h.time_left = b.final_rush_seconds - 0.1
	h.rush_step()
	assert_eq(h.rush, 2, "on")
	assert_eq(h.awake_count(), h.monsters.size(), "everyone is up")
	for ms: MonsterSim in h.monsters:
		assert_true(ms.rage >= b.final_rush_rage - 0.001, "and raging")
	h.free()
