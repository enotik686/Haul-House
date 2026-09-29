extends TestCase
## Company progression: the week, rent, shop, unlocks, loadout, save migration.

var catalog: Catalog = load("res://resources/catalog.tres") as Catalog


func _shift(money: int, house: StringName = &"family_house") -> ShiftResult:
	var r := ShiftResult.new()
	r.house_id = house
	r.money = money
	return r


func test_week_pays_rent_and_moves_on() -> void:
	var c := Company.new(SaveData.new(), catalog)
	var rent: int = c.rent_due()
	var rep: Dictionary = c.record_shift(_shift(400))
	assert_true(not rep["settled"], "rent is due only after the last shift")
	c.record_shift(_shift(400))
	rep = c.record_shift(_shift(400))
	assert_true(rep["settled"] and rep["paid"], "1200 covers week 1 rent")
	assert_eq(c.save.money, 1200 - rent)
	assert_eq(c.save.week, 2)
	assert_eq(c.save.best_week, 2)
	assert_true(c.rent_due() > rent, "rent grows every week")


func test_missed_rent_restarts_the_week_but_keeps_unlocks() -> void:
	var s := SaveData.new()
	s.week = 3
	s.best_week = 3
	var c := Company.new(s, catalog)
	for i: int in 3:
		c.record_shift(_shift(10))
	assert_eq(s.week, 1, "back to week 1")
	assert_eq(s.best_week, 3, "progress in houses is kept")
	assert_eq(s.rent_failures, 1)
	assert_eq(s.money, 30, "cash is kept")
	assert_true(c.house_unlocked(catalog.house_by_id(&"mansion")), "mansion stays open")


func test_houses_unlock_by_week() -> void:
	var c := Company.new(SaveData.new(), catalog)
	assert_true(c.house_unlocked(catalog.house_by_id(&"family_house")))
	assert_true(not c.house_unlocked(catalog.house_by_id(&"collector_attic")), "attic from week 2")
	c.save.best_week = 2
	assert_true(c.house_unlocked(catalog.house_by_id(&"collector_attic")))
	assert_true(not c.house_unlocked(catalog.house_by_id(&"mansion")), "mansion from week 3")


func test_shop_and_loadout() -> void:
	var c := Company.new(SaveData.new(), catalog)
	var rags: ToolData = catalog.tool_by_id(&"rags")
	var light: ToolData = catalog.tool_by_id(&"flashlight")
	assert_true(not c.buy_tool(rags), "no money, no rags")
	c.save.money = 1000
	assert_true(c.buy_tool(rags) and c.buy_tool(light))
	assert_true(not c.buy_tool(rags), "cannot buy twice")
	assert_eq(c.save.money, 1000 - rags.shop_price - light.shop_price)
	c.toggle_equipped(&"rags")
	c.toggle_equipped(&"flashlight")
	assert_eq(c.save.equipped_tools, [&"flashlight"] as Array[StringName], "one slot: the newest tool stays")
	c.save.money = 5000
	assert_true(c.buy_van_upgrade(), "bigger van")
	c.toggle_equipped(&"rags")
	var both: ToolData = c.loadout()
	assert_near(both.step_noise_mul, rags.step_noise_mul * light.step_noise_mul, 0.0001, "effects combine")
	assert_near(both.light_radius_mul, light.light_radius_mul, 0.0001)
	assert_near(catalog.tools_by_ids(String(both.id)).speed_mul, both.speed_mul, 0.0001, "rebuilt from ids")


func test_cosmetics_cost_once() -> void:
	var c := Company.new(SaveData.new(), catalog)
	var cap: CosmeticData = catalog.cosmetics[0]
	c.save.money = cap.price
	assert_true(c.buy_or_wear(cap))
	assert_eq(c.save.money, 0)
	assert_eq(c.save.cap, cap.id)
	assert_true(c.buy_or_wear(cap), "wearing an owned cap is free")
	assert_eq(c.cap_color(Color.BLACK), cap.color)


func test_save_v1_migrates_to_v2() -> void:
	var s: SaveData = SaveData.from_dict({"save_version": 1, "money": 700, "week": 2, "unlocked_tools": ["rags"]})
	assert_eq(s.save_version, SaveData.SAVE_VERSION)
	assert_eq(s.best_week, 2, "best week from the old week")
	assert_eq(s.van_level, 0)
	assert_eq(s.unlocked_tools, [&"rags"] as Array[StringName])
	var back: SaveData = SaveData.from_dict(JSON.parse_string(JSON.stringify(s.to_dict())))
	assert_eq(back.money, 700)
	assert_eq(back.best_week, 2)
