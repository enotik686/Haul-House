extends TestCase
## Leaving early requires secured cargo and a human mover at the van.


func test_departure_requires_cargo_and_safe_position() -> void:
	# The SceneTree test runner does not enter autoload _ready().
	GameManager.balance = load(GameManager.BALANCE_PATH) as GameBalance
	var h := House.new()
	h.layout = (load("res://resources/houses/family_house.tres") as HouseData).layout
	h.sim = CarrySim.new(GameManager.balance, h.layout.build_surfaces())
	var m: MoverState = h.sim.add_mover(Vector2(h.layout.van_x(), h.layout.floor_y[0]))
	m.grounded = true
	h.local_players = [m]
	assert_true(not h._can_depart(m), "empty van cannot leave")
	h.sim.money = 100
	assert_true(h._can_depart(m), "loaded van and safe mover can leave")
	m.pos.x += GameManager.balance.departure_radius + 1.0
	assert_true(not h._can_depart(m), "outside departure radius")
	m.pos.x = h.layout.van_x()
	m.stun = 1.0
	assert_true(not h._can_depart(m), "stunned mover cannot vote")
	m.stun = 0.0
	h.request_depart_vote(m.id)
	assert_eq(h._departure_ready.size(), 1, "valid human vote is recorded")
	h.request_depart_vote(999)
	assert_eq(h._departure_ready.size(), 1, "unknown mover cannot vote")
	h.free()


func test_only_human_seats_vote() -> void:
	var h := House.new()
	h.layout = (load("res://resources/houses/family_house.tres") as HouseData).layout
	h.sim = CarrySim.new(GameManager.balance, h.layout.build_surfaces())
	var human: MoverState = h.sim.add_mover(h.layout.spawn_point())
	h.sim.add_mover(h.layout.spawn_point())  # Bob is not in local_players.
	h.local_players = [human]
	assert_eq(h._departure_voters(), 1)
	h.free()
