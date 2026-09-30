extends TestCase
## Client orders: the board only offers what the house can do, the same for
## the same seed, and a shift meets an order or not.

var catalog: Catalog = load("res://resources/catalog.tres") as Catalog
var family: HouseData = load("res://resources/houses/family_house.tres") as HouseData
var attic: HouseData = load("res://resources/houses/collector_attic.tres") as HouseData


func _order(id: StringName) -> OrderData:
	return catalog.order_by_id(id)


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


func test_board_offers_only_what_the_house_has() -> void:
	for o: OrderData in Orders.for_house(catalog.orders, family):
		assert_true(o.condition != &"item" or o.item == &"piano", "family house: %s" % o.id)
	var ids: Array = Orders.for_house(catalog.orders, attic).map(func(o: OrderData) -> StringName: return o.id)
	assert_true(ids.has(&"aquarium") and not ids.has(&"piano"), "the attic has an aquarium, no piano")


func test_board_is_stable_for_a_seed() -> void:
	var a: Array[OrderData] = Orders.board(catalog.orders, family, 42)
	var b: Array[OrderData] = Orders.board(catalog.orders, family, 42)
	assert_eq(a.size(), 3, "three offers")
	assert_eq(a, b, "same seed, same board")


func test_orders_are_met_or_not() -> void:
	var whole := _result(true, [{"id": &"piano", "name": "piano", "delivered": true, "integrity": 92.0, "value": 0}])
	assert_true(Orders.done(_order(&"no_broken"), whole), "all at 92% >= 90%")
	assert_true(Orders.done(_order(&"piano"), whole), "the piano at 92%")
	assert_true(Orders.done(_order(&"all"), whole))
	assert_true(not Orders.done(_order(&"quiet"), whole), "peak 80 is not quiet")
	assert_true(not Orders.done(_order(&"fast"), whole), "150 s is not under two minutes")
	whole.time = 100.0
	assert_true(Orders.done(_order(&"fast"), whole))
	var broken := _result(false, [{"id": &"piano", "name": "piano", "delivered": true, "integrity": 40.0, "value": 0}])
	assert_true(not Orders.done(_order(&"piano"), broken), "a broken piano")
	assert_true(not Orders.done(_order(&"all"), broken), "not everything out")
	var none := _result(false, [])
	none.peak_noise = 10.0
	assert_true(not Orders.done(_order(&"quiet"), none), "a quiet shift must still deliver something")


func test_order_bonus_is_paid() -> void:
	var c := Company.new(SaveData.new(), catalog)
	var r := ShiftResult.new()
	r.money = 100
	r.order_bonus = 150
	c.record_shift(r)
	assert_eq(c.save.money, 250, "shift money + order bonus")
