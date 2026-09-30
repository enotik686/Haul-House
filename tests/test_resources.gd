extends TestCase
## Checks that data resources load and match the prototype's numbers.

const BALANCE: String = "res://resources/balance.tres"
const HOUSE: String = "res://resources/houses/family_house.tres"


func test_items_match_prototype() -> void:
	# id: [grips, speed_factor, carry_noise, price, fragility]
	var expected: Dictionary = {
		"box": [1, 0.92, 0.8, 80, 1.5],
		"sofa": [2, 0.78, 2.2, 300, 1.0],
		"wardrobe": [2, 0.58, 2.6, 400, 1.2],
		"piano": [2, 0.5, 3.2, 600, 1.5],
	}
	for id: String in expected:
		var item: ItemData = load("res://resources/items/%s.tres" % id) as ItemData
		assert_true(item != null, "item %s loads" % id)
		if item == null:
			continue
		var row: Array = expected[id]
		assert_eq(item.id, StringName(id))
		assert_eq(item.grips, row[0], id)
		assert_near(item.speed_factor, row[1], 0.0001, id)
		assert_near(item.carry_noise_per_sec, row[2], 0.0001, id)
		assert_eq(item.price, row[3], id)
		assert_near(item.fragility, row[4], 0.0001, id)


func test_house_setup() -> void:
	var house: HouseData = load(HOUSE) as HouseData
	assert_true(house != null, "house loads")
	if house == null:
		return
	assert_eq(house.items.size(), 6)
	assert_eq(house.item_positions.size(), house.items.size(), "one position per item")
	assert_eq(house.max_money(), 80 + 600 + 300 + 400 + 80 + 40, "box, piano, sofa, wardrobe, box, mattress")
	assert_true(house.monster != null, "house has a monster")
	assert_near(house.creak_noise(0.0), 18.0)
	assert_near(house.creak_noise(house.shift_duration), 40.0)


func test_balance_and_monster() -> void:
	var balance: GameBalance = load(BALANCE) as GameBalance
	assert_true(balance != null, "balance loads")
	if balance == null:
		return
	assert_near(balance.base_walk_speed, 165.0)
	var sofa: ItemData = load("res://resources/items/sofa.tres") as ItemData
	assert_near(sofa.ideal_grip_spacing(balance), 140.0 * 0.84, 0.001)
	var monster: MonsterData = load("res://resources/monsters/shadow.tres") as MonsterData
	assert_near(monster.chase_speed(0.0), 28.0)
	assert_near(monster.chase_speed(100.0), 123.0, 0.001)
	assert_near(monster.chase_speed(150.0), 123.0, 0.001, "capped at noise 100")


func test_delivered_value_and_stars() -> void:
	var piano: ItemData = load("res://resources/items/piano.tres") as ItemData
	assert_eq(piano.delivered_value(100.0), 600)
	assert_eq(piano.delivered_value(50.0), 300)
	assert_eq(piano.delivered_value(-5.0), 0)
	var th := PackedFloat32Array([0.3, 0.6, 0.9])
	assert_eq(ShiftResult.compute_stars(0, 1460, th), 0)
	assert_eq(ShiftResult.compute_stars(438, 1460, th), 1)
	assert_eq(ShiftResult.compute_stars(900, 1460, th), 2)
	assert_eq(ShiftResult.compute_stars(1460, 1460, th), 3)
	assert_eq(ShiftResult.compute_stars(10, 0, th), 0)


func test_save_data_roundtrip() -> void:
	var s := SaveData.new()
	s.money = 1234
	s.week = 2
	s.unlocked_tools.append(&"flashlight")
	s.best_scores[&"family_house"] = 900
	var json: String = JSON.stringify(s.to_dict())
	var back: SaveData = SaveData.from_dict(JSON.parse_string(json))
	assert_eq(back.save_version, SaveData.SAVE_VERSION)
	assert_eq(back.money, 1234)
	assert_eq(back.week, 2)
	assert_eq(back.unlocked_tools, [&"flashlight"] as Array[StringName])
	assert_eq(back.best_scores.get(&"family_house", 0), 900)


func test_save_data_migrates_unversioned() -> void:
	var back: SaveData = SaveData.from_dict({"money": 5})
	assert_eq(back.save_version, SaveData.SAVE_VERSION)
	assert_eq(back.money, 5)
