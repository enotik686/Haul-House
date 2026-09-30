extends TestCase
## Owner request 2026-09-30: health. Catches and hard landings hurt; at 0 a
## mover is down, a teammate drags them into the van's drop zone, where they
## come to with a third of their health, which comes back very slowly. Bob
## drags the player in solo.

const DT: float = 1.0 / 60.0


func _house() -> Array:
	GameManager.balance = load(GameManager.BALANCE_PATH) as GameBalance
	var house: HouseData = load("res://resources/houses/family_house.tres")
	var sim := CarrySim.new(GameManager.balance, house.layout.build_surfaces())
	sim.delivery_zone = house.layout.delivery_zone()
	sim.respawn_point = house.layout.spawn_point()
	return [house, sim]


func _mover(sim: CarrySim, x: float) -> MoverState:
	var m: MoverState = sim.add_mover(Vector2(x, 0.0))
	m.grounded = true
	return m


func test_no_health_left_means_down_and_the_load_drops() -> void:
	var w: Array = _house()
	var house: HouseData = w[0]
	var sim: CarrySim = w[1]
	var m: MoverState = _mover(sim, 250.0)
	var it: ItemState = sim.add_item(house.items[0], Vector2(250.0, 0.0))
	m.pos.x = sim.grip_pos(it, 0).x
	assert_true(sim.try_grab(m))
	sim.hurt(m, 40.0)
	assert_true(not m.down and m.hp < GameManager.balance.max_hp)
	sim.hurt(m, 100.0)
	assert_true(m.down and m.hp == 0.0, "down")
	assert_true(m.item == null and not it.is_held(), "the load drops")
	var x: float = m.pos.x
	m.move = 1.0
	for i: int in 30:
		sim.step(DT)
	assert_near(m.pos.x, x, 0.5, "out cold: no walking")


func test_a_monster_catch_hurts() -> void:
	var w: Array = _house()
	var house: HouseData = w[0]
	var sim: CarrySim = w[1]
	var m: MoverState = _mover(sim, 300.0)
	var ms := MonsterSim.new(house.monster, sim, NavGraph.new(sim.surfaces))
	ms._catch(m)
	assert_near(m.hp, GameManager.balance.max_hp - house.monster.hp_damage, 0.01)


func test_dragged_to_the_van_they_come_to_with_a_third() -> void:
	var w: Array = _house()
	var house: HouseData = w[0]
	var sim: CarrySim = w[1]
	var zone: Rect2 = sim.delivery_zone
	var down: MoverState = _mover(sim, zone.end.x + 200.0)
	var mate: MoverState = _mover(sim, zone.end.x + 230.0)
	sim.hurt(down, 1000.0)
	assert_true(down.down)
	mate.grab = true
	sim.step(DT)
	mate.grab = false
	assert_eq(mate.dragging, down.id, "took them by the collar")
	var revived: bool = false
	for i: int in 60 * 12:
		mate.move = -1.0
		sim.step(DT)
		for e: Dictionary in sim.events:
			revived = revived or e["type"] == &"revived"
		if revived:
			break
	assert_true(revived and not down.down, "back on their feet in the drop zone")
	assert_near(down.hp, GameManager.balance.max_hp * GameManager.balance.revive_share, 0.5)
	assert_eq(mate.dragging, -1)
	var hp: float = down.hp
	for i: int in 60 * 10:
		sim.step(DT)
	assert_true(down.hp > hp and down.hp < hp + 3.0, "heals, very slowly")


func test_dragging_is_slow_and_hands_are_full() -> void:
	var w: Array = _house()
	var sim: CarrySim = w[1]
	var down: MoverState = _mover(sim, 600.0)
	var mate: MoverState = _mover(sim, 630.0)
	sim.hurt(down, 1000.0)
	assert_true(sim.start_drag(mate, down))
	mate.move = -1.0
	for i: int in 30:
		sim.step(DT)
	assert_near(mate.speed_mul, GameManager.balance.drag_body_speed_mul, 0.001)
	assert_true(absf(down.pos.x - mate.pos.x) < 40.0, "the body trails along")


func test_a_hard_landing_hurts() -> void:
	var w: Array = _house()
	var sim: CarrySim = w[1]
	var m: MoverState = sim.add_mover(Vector2(600.0, -600.0))
	m.grounded = false
	m.vel = Vector2(0.0, 900.0)
	for i: int in 60:
		sim.step(DT)
	assert_true(m.hp < GameManager.balance.max_hp, "fell hard")


func test_bob_drags_the_player_to_the_van() -> void:
	var w: Array = _house()
	var house: HouseData = w[0]
	var sim: CarrySim = w[1]
	var player: MoverState = _mover(sim, 250.0)
	var bob_body: MoverState = _mover(sim, 450.0)
	var bob := BotBrain.new(GameManager.balance.bot, sim, NavGraph.new(sim.surfaces), bob_body, player, 3)
	sim.hurt(player, 1000.0)
	var revived: bool = false
	for i: int in 60 * 30:
		bob.think(DT)
		sim.step(DT)
		for e: Dictionary in sim.events:
			revived = revived or e["type"] == &"revived"
		if revived:
			break
	assert_true(revived and not player.down, "Bob brought them round")
