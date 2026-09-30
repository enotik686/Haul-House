extends TestCase
## Seeded houses: many seeds make valid houses (8-15 rooms, every item, room
## and the van reachable), and one seed always makes the same house.

var theme: ThemeData = load("res://resources/themes/old_town.tres") as ThemeData


func test_many_seeds_make_playable_houses() -> void:
	var failed: Array[int] = []
	for seed: int in 200:
		var h: HouseData = HouseGenerator.house(seed * 7919 + 13, theme)
		if h.layout == null or not HouseGenerator.valid(h.layout, h.item_positions, h.item_lanes):
			failed.append(seed)
			continue
		assert_true(h.items.size() >= 5, "seed %d: enough loot" % seed)
		assert_eq(h.item_positions.size(), h.items.size())
		assert_true(h.monster != null, "seed %d: something lives there" % seed)
	assert_eq(failed.size(), 0, "every seed made a house (failed: %s)" % [failed])


func test_same_seed_same_house() -> void:
	var a: HouseData = HouseGenerator.house(12345, theme)
	var b: HouseData = HouseGenerator.house(12345, theme)
	assert_eq(a.layout.rooms.size(), b.layout.rooms.size())
	for i: int in a.layout.rooms.size():
		assert_eq(a.layout.rooms[i].name, b.layout.rooms[i].name)
		assert_near(a.layout.rooms[i].x0, b.layout.rooms[i].x0, 0.001)
	assert_eq(a.item_positions, b.item_positions)
	assert_eq(a.monster, b.monster)
	assert_eq(a.display_name, b.display_name)
	var c: HouseData = HouseGenerator.house(54321, theme)
	assert_true(c.item_positions != a.item_positions or c.layout.rooms.size() != a.layout.rooms.size(), "another seed, another house")


func test_house_of_the_day() -> void:
	var day: int = HouseGenerator.day_number(1790000000.0)
	assert_eq(HouseGenerator.day_number(1790000000.0 + 60.0), day, "a minute later: the same day")
	var a: HouseData = HouseGenerator.daily(day, theme)
	var b: HouseData = HouseGenerator.daily(day, theme)
	assert_eq(a.item_positions, b.item_positions, "one house for everyone")
	assert_eq(String(a.id), "daily_%d" % day, "a best score per day")
	var back: HouseData = HouseGenerator.from_ref(HouseGenerator.ref(a))
	assert_eq(back.id, a.id, "travels by ref")
	assert_eq(back.item_positions, a.item_positions)
	var g: HouseData = HouseGenerator.house(777, theme)
	assert_eq(HouseGenerator.from_ref(HouseGenerator.ref(g)).item_positions, g.item_positions, "a random address too")
	assert_true(HouseGenerator.daily(day + 1, theme).item_positions != a.item_positions, "tomorrow another house")


func test_no_doorway_under_a_staircase() -> void:
	var catalog: Catalog = load("res://resources/catalog.tres") as Catalog
	for h: HouseData in catalog.houses:
		for d: DoorData in h.layout.doors:
			for s: StairData in h.layout.stairs:
				if s.lane != d.lane or (s.storey != d.storey and s.storey != d.storey - 1):
					continue
				var a: float = minf(s.x_bottom, s.x_top) - 80.0
				var b: float = maxf(s.x_bottom, s.x_top) + 80.0
				assert_true(d.x < a or d.x > b, "%s: a doorway at %d (storey %d) under the stairs" % [h.id, d.x, d.storey])
