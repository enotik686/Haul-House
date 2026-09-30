extends TestCase
## Client reviews: the most specific review that fits the shift wins.

var pool: Array[ReviewData] = (load("res://resources/catalog.tres") as Catalog).reviews


func _result(won: bool, items: Array[Dictionary]) -> ShiftResult:
	var r := ShiftResult.new()
	r.won = won
	r.items = items
	for e: Dictionary in items:
		if e["delivered"]:
			r.delivered_count += 1
	r.peak_noise = 80.0
	r.time = 150.0
	return r


func _item(id: StringName, integrity: float, delivered: bool = true) -> Dictionary:
	return {"id": id, "name": String(id), "delivered": delivered, "integrity": integrity, "value": 0}


func test_pool_is_loaded() -> void:
	assert_true(pool.size() >= 10, "a pool of reviews")
	for rev: ReviewData in pool:
		assert_true(rev.stars >= 1 and rev.stars <= 5, "%s: 1-5 stars" % rev.id)


func test_broken_piano_beats_everything_but_an_empty_van() -> void:
	var r := _result(true, [_item(&"piano", 30.0), _item(&"sofa", 100.0)])
	r.stuns = 3
	assert_eq(Reviews.pick(pool, r)["id"], &"piano_broken")
	var empty := _result(false, [_item(&"piano", 100.0, false)])
	assert_eq(Reviews.pick(pool, empty)["id"], &"nothing")


func test_quiet_and_whole_shifts_get_five_stars() -> void:
	var quiet := _result(true, [_item(&"sofa", 80.0)])
	quiet.peak_noise = 30.0
	assert_eq(Reviews.pick(pool, quiet)["stars"], 5, "a quiet shift")
	var whole := _result(true, [_item(&"sofa", 100.0), _item(&"box", 98.0)])
	assert_eq(Reviews.pick(pool, whole)["id"], &"all_whole")


func test_any_broken_names_the_worst_item() -> void:
	var r := _result(true, [_item(&"sofa", 35.0), _item(&"wardrobe", 20.0)])
	var rev: Dictionary = Reviews.pick(pool, r)
	assert_eq(rev["id"], &"any_broken")
	assert_eq(rev["about"], "wardrobe", "the worst one")
	assert_true(Reviews.text_of(rev).contains("wardrobe"), "the text names it")


func test_plain_shift_gets_a_default_review_and_seed_picks_between_them() -> void:
	var r := _result(true, [_item(&"sofa", 80.0)])
	var a: Dictionary = Reviews.pick(pool, r, 0)
	var b: Dictionary = Reviews.pick(pool, r, 1)
	assert_true(a["id"] in [&"default_sofa", &"default_loud"], "a default review")
	assert_true(a["id"] != b["id"], "the seed picks between equals")
	assert_eq(Reviews.pick([] as Array[ReviewData], r), {}, "no pool, no review")
