extends TestCase
## Company progression: the week, rent, shop, unlocks, van gear, save migration.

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


func test_shop_and_van() -> void:
	var c := Company.new(SaveData.new(), catalog)
	var rags: ToolData = catalog.tool_by_id(&"rags")
	var light: ToolData = catalog.tool_by_id(&"flashlight")
	assert_true(not c.buy_tool(rags), "no money, no rags")
	c.save.money = 5000
	assert_true(c.buy_tool(rags) and c.buy_tool(light) and c.buy_tool(light))
	assert_eq(c.owned_count(&"flashlight"), 2, "copies")
	assert_eq(c.save.money, 5000 - rags.shop_price - light.shop_price * 2)
	assert_eq(c.van_tools().size(), 3, "bought tools go into the van")
	assert_true(c.unload_tool(&"flashlight"))
	assert_eq(c.loaded_count(&"flashlight"), 1)
	assert_true(c.load_tool(&"flashlight"))
	assert_true(not c.load_tool(&"flashlight"), "only owned copies")
	for i: int in 3:
		c.buy_tool(rags)
	assert_true(not c.buy_tool(rags), "max copies")
	assert_eq(c.van_tools().size(), c.van_slots(), "the van is full")
	var slots: int = c.van_slots()
	assert_true(c.buy_van_upgrade(), "bigger van")
	assert_eq(c.van_slots(), slots + catalog.economy.van_slots_per_level)


func test_outfit_pieces_cost_once() -> void:
	var c := Company.new(SaveData.new(), catalog)
	var shades: CosmeticData = catalog.cosmetic_by_id(&"glasses_shades")
	c.save.money = shades.price
	assert_true(c.buy_or_wear(shades))
	assert_eq(c.save.money, 0)
	assert_eq(c.save.outfit[&"glasses"], &"glasses_shades", "worn in its slot")
	assert_eq(c.save.outfit[&"hat"], Outfit.DEFAULT[&"hat"], "other slots unchanged")
	assert_true(c.buy_or_wear(shades, true), "owned: free for player 2 too")
	assert_eq(c.save.outfit_p2[&"glasses"], &"glasses_shades")
	assert_true(c.owns_cosmetic(&"top_tee"), "starter pieces are free")


func test_every_slot_has_five_pieces() -> void:
	var c := Company.new(SaveData.new(), catalog)
	for slot: StringName in CosmeticData.SLOTS:
		assert_true(c.cosmetics_for(slot).size() >= 5, "%s has 5+ pieces" % slot)
		assert_true(catalog.cosmetic_by_id(Outfit.DEFAULT[slot]) != null, "default %s exists" % slot)


func test_outfit_roundtrip() -> void:
	var o: Dictionary[StringName, StringName] = Outfit.DEFAULT.duplicate()
	o[&"bottom"] = &"bottom_kilt"
	var back: Dictionary[StringName, StringName] = Outfit.decode(Outfit.encode(o))
	assert_eq(back[&"bottom"], &"bottom_kilt")
	assert_eq(Outfit.pieces(Outfit.decode("nonsense,,,"), catalog).size(), CosmeticData.SLOTS.size(), "junk falls back to defaults")


func test_save_v2_cap_becomes_hat() -> void:
	var s: SaveData = SaveData.from_dict({"save_version": 2, "cap": "cap_red", "owned_cosmetics": ["cap_red"]})
	assert_eq(s.save_version, SaveData.SAVE_VERSION)
	assert_eq(s.outfit[&"hat"], &"cap_red")
	assert_eq(s.outfit[&"top"], &"top_tee")


func test_save_v1_migrates_to_v2() -> void:
	var s: SaveData = SaveData.from_dict({"save_version": 1, "money": 700, "week": 2, "unlocked_tools": ["rags"]})
	assert_eq(s.save_version, SaveData.SAVE_VERSION)
	assert_eq(s.best_week, 2, "best week from the old week")
	assert_eq(s.van_level, 0)
	assert_eq(s.unlocked_tools, [&"rags"] as Array[StringName])
	var back: SaveData = SaveData.from_dict(JSON.parse_string(JSON.stringify(s.to_dict())))
	assert_eq(back.money, 700)
	assert_eq(back.best_week, 2)


func test_reviews_are_kept_newest_first() -> void:
	var c := Company.new(SaveData.new(), catalog)
	for k: int in SaveData.REVIEWS_KEPT + 3:
		var r := ShiftResult.new()
		r.house_id = &"family_house"
		r.review = {"text": "t%d" % k, "about": "", "stars": 3}
		c.record_shift(r)
	assert_eq(c.save.reviews.size(), SaveData.REVIEWS_KEPT, "only the last ones")
	assert_eq(c.save.reviews[0]["text"], "t%d" % (SaveData.REVIEWS_KEPT + 2), "newest first")
	var back: SaveData = SaveData.from_dict(JSON.parse_string(JSON.stringify(c.save.to_dict())))
	assert_eq(back.reviews.size(), SaveData.REVIEWS_KEPT, "reviews survive the save")


func test_save_v3_gets_reviews() -> void:
	var s: SaveData = SaveData.from_dict({"save_version": 3, "money": 50})
	assert_eq(s.save_version, SaveData.SAVE_VERSION)
	assert_eq(s.reviews.size(), 0)
	assert_eq(s.money, 50)


## The crew journal: experience and rank, medals, the bestiary; old saves get it.
func test_journal_rank_medals_and_bestiary() -> void:
	var save := SaveData.new()
	var company := Company.new(save, load("res://resources/catalog.tres") as Catalog)
	var r := ShiftResult.new()
	r.money = 3000
	r.feats = PackedStringArray(["hid", "rescue"])
	r.monsters_met = PackedStringArray(["shadow"])
	r.caught_by = PackedStringArray(["shadow"])
	company.record_shift(r)
	assert_eq(save.xp, 300 + 2 * Journal.XP_PER_MEDAL)
	assert_eq(r.rank_after, 1, "a rank up")
	assert_eq(r.new_medals.size(), 2)
	assert_eq(int(save.bestiary["shadow"]["seen"]), 1)
	assert_eq(int(save.bestiary["shadow"]["caught"]), 1)
	var r2 := ShiftResult.new()
	r2.feats = PackedStringArray(["hid"])
	company.record_shift(r2)
	assert_eq(r2.new_medals.size(), 0, "an old medal is not new")
	var back: SaveData = SaveData.from_dict(save.to_dict())
	assert_eq(back.xp, save.xp, "saved and loaded")
	assert_eq(int(back.medals["hid"]), 2)
	var old: SaveData = SaveData.from_dict({"save_version": 4, "money": 5})
	assert_eq(old.xp, 0, "a v4 save migrates")


## Challenges of the week add up over shifts and pay once.
func test_weekly_challenges_add_up_and_pay_once() -> void:
	var save := SaveData.new()
	var company := Company.new(save, load("res://resources/catalog.tres") as Catalog)
	var ids: PackedStringArray = Journal.week_challenges(save.week)
	assert_eq(ids.size(), Journal.CHALLENGES_PER_WEEK)
	assert_eq(ids, Journal.week_challenges(save.week), "the same for the same week")
	var c: Array = Journal.CHALLENGES[ids[0]]
	var half: int = maxi(1, int(c[2]) / 2)
	var r := ShiftResult.new()
	r.stats = {c[1]: half}
	company.record_shift(r)
	var money_before: int = save.money
	var r2 := ShiftResult.new()
	r2.stats = {c[1]: int(c[2])}
	company.record_shift(r2)
	assert_true(r2.challenges_finished.has(ids[0]), "finished")
	assert_true(save.money >= money_before + int(c[3]), "paid")
	var r3 := ShiftResult.new()
	r3.stats = {c[1]: 99}
	company.record_shift(r3)
	assert_true(not r3.challenges_finished.has(ids[0]), "only once")
