extends TestCase
## Van gear rack: take and hang back tools with grab, at most N per mover,
## tools change the mover, clients only ask.

const DT: float = 1.0 / 60.0

var balance: GameBalance = load("res://resources/balance.tres") as GameBalance
var catalog: Catalog = load("res://resources/catalog.tres") as Catalog


func _world(n_tools: int) -> CarrySim:
	var s := WalkSurfaces.new()
	s.add_floor(Vector2(-700, 0), Vector2(1600, 0))
	var sim := CarrySim.new(balance, s)
	sim.fall_limit_y = 600.0
	var list: Array[ToolData] = []
	for i: int in n_tools:
		list.append(catalog.tools[i % catalog.tools.size()])
	sim.rack = ToolRack.new()
	sim.rack.setup(list, 0.0, 40.0 * (n_tools + 1), 0.0, balance.max_tools_per_mover)
	return sim


## Stands the mover at a hook and presses grab once.
func _press_at(sim: CarrySim, m: MoverState, hook: int) -> void:
	m.pos = sim.rack.spots[hook]
	m.prev_x = m.pos.x
	m.grab = true
	sim.step(DT)
	m.grab = false
	sim.step(DT)


func test_take_and_hang_back() -> void:
	var sim := _world(2)
	var m: MoverState = sim.add_mover(Vector2(-200, 0))
	_press_at(sim, m, 0)
	assert_eq(sim.rack.holders[0], m.id, "took the first tool")
	assert_true(m.tool != null and m.tool.id == sim.rack.tools[0].id)
	_press_at(sim, m, 1)
	assert_eq(sim.rack.count_of(m.id), 2)
	assert_true(String(m.tool.id).contains("+"), "two tools combine")
	_press_at(sim, m, 0)
	assert_eq(sim.rack.holders[0], -1, "hung back")
	assert_eq(m.tool.id, sim.rack.tools[1].id)


func test_at_most_four_each() -> void:
	var sim := _world(6)
	var m: MoverState = sim.add_mover(Vector2(-200, 0))
	for i: int in 6:
		_press_at(sim, m, i)
	assert_eq(sim.rack.count_of(m.id), balance.max_tools_per_mover, "hands full at 4")
	assert_eq(sim.rack.holders[5], -1, "the rest stays on the rack")


func test_others_tool_is_not_yours() -> void:
	var sim := _world(1)
	var a: MoverState = sim.add_mover(Vector2(-200, 0))
	var b: MoverState = sim.add_mover(Vector2(-300, 0))
	_press_at(sim, a, 0)
	_press_at(sim, b, 0)
	assert_eq(sim.rack.holders[0], a.id, "b cannot take a's tool")
	assert_true(b.tool == null)


func test_client_asks_the_host() -> void:
	var sim := _world(1)
	sim.authority = false
	var m: MoverState = sim.add_mover(Vector2(-200, 0))
	m.pos = sim.rack.spots[0]
	m.grab = true
	sim.step(DT)
	assert_eq(sim.rack.holders[0], -1, "the client changes nothing itself")
	var asked: bool = false
	for e: Dictionary in sim.events:
		if e["type"] == &"gear_request" and e["hook"] == 0 and e["hold"]:
			asked = true
	assert_true(asked, "gear_request sent")
	var host := _world(1)
	var hm: MoverState = host.add_mover(Vector2(-200, 0))
	host.request_gear(hm, 0, true)
	host.request_gear(hm, 0, true)
	assert_eq(host.rack.count_of(hm.id), 1, "repeated requests are harmless")


func test_items_come_before_the_rack() -> void:
	var sim := _world(1)
	var box: ItemData = load("res://resources/items/box.tres") as ItemData
	var m: MoverState = sim.add_mover(Vector2(-200, 0))
	sim.add_item(box, sim.rack.spots[0])
	_press_at(sim, m, 0)
	assert_true(m.item != null, "grabbed the box, not the tool")
	assert_eq(sim.rack.holders[0], -1)
