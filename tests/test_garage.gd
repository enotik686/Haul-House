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


## Rarities: a delivered one goes onto the trophy shelf (SaveData.collection),
## the first of its kind is news, the save keeps it.
func test_a_rarity_goes_on_the_shelf() -> void:
	var catalog: Catalog = load("res://resources/catalog.tres")
	assert_true(catalog.rarities.size() >= 6, "rarities in the catalog")
	for r: ItemData in catalog.rarities:
		assert_true(r.collectible and r.bonus, "%s is a collectible bonus" % r.id)
	var save := SaveData.new()
	var c := Company.new(save, catalog)
	var res := ShiftResult.new()
	res.collected = PackedStringArray(["rare_bear"])
	c.record_shift(res)
	assert_eq(int(save.collection.get("rare_bear", 0)), 1)
	assert_eq(res.new_rarities, PackedStringArray(["rare_bear"]))
	var res2 := ShiftResult.new()
	res2.collected = PackedStringArray(["rare_bear"])
	c.record_shift(res2)
	assert_eq(int(save.collection.get("rare_bear", 0)), 2)
	assert_eq(res2.new_rarities.size(), 0, "not new the second time")
	var back: SaveData = SaveData.from_dict(save.to_dict())
	assert_eq(int(back.collection.get("rare_bear", 0)), 2, "saved")


## The pick prefers what the crew does not have yet.
func test_rarity_pick_prefers_missing_ones() -> void:
	if GameManager.catalog == null:
		GameManager.catalog = load("res://resources/catalog.tres")
	GameManager.balance = load(GameManager.BALANCE_PATH) as GameBalance
	var house: HouseData = load("res://resources/houses/family_house.tres")
	var saved: Dictionary = SaveManager.data.collection.duplicate()
	var week: int = SaveManager.data.week
	var keep_chance: float = GameManager.balance.rarity_chance
	GameManager.balance.rarity_chance = 1.0
	for r: ItemData in GameManager.catalog.rarities:
		SaveManager.data.collection[String(r.id)] = 1
	SaveManager.data.collection.erase("rare_tv")
	for w: int in 5:
		SaveManager.data.week = w + 1
		assert_eq(GameManager.rarity_for(house).id, &"rare_tv")
	GameManager.balance.rarity_chance = keep_chance
	SaveManager.data.collection = saved
	SaveManager.data.week = week


## Ranks open shop pieces and harder, better-paid orders.
func test_ranks_open_pieces_and_orders() -> void:
	var catalog: Catalog = load("res://resources/catalog.tres")
	var save := SaveData.new()
	save.money = 5000
	var c := Company.new(save, catalog)
	var suit: CosmeticData = catalog.cosmetic_by_id(&"top_suit")
	assert_true(suit.min_rank > 0, "the suit needs a rank")
	assert_true(c.rank_locked(suit))
	assert_true(not c.buy_or_wear(suit), "a trainee cannot buy it")
	save.xp = Journal.RANK_XP[suit.min_rank]
	assert_true(not c.rank_locked(suit))
	assert_true(c.buy_or_wear(suit), "now it is for sale")
	var house: HouseData = load("res://resources/houses/family_house.tres")
	var low: Array[OrderData] = Orders.for_house(catalog.orders, house, 99, 0)
	var high: Array[OrderData] = Orders.for_house(catalog.orders, house, 99, 4)
	assert_true(high.size() > low.size(), "more orders for veterans")
	for o: OrderData in low:
		assert_eq(o.min_rank, 0)
	assert_true(Journal.unlocks_at(4, catalog).size() > 0, "the top rank opens something")
