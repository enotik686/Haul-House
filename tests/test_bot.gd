extends TestCase
## Bob, the solo helper, headless on the small test house: ground y=0,
## stairs (300,0)->(650,-280), upper floor to the right.

const DT: float = 1.0 / 60.0

var balance: GameBalance = load("res://resources/balance.tres") as GameBalance
var sofa: ItemData = load("res://resources/items/sofa.tres") as ItemData


func _world(player_at: Vector2, bob_at: Vector2) -> Dictionary:
	var s := WalkSurfaces.new()
	s.add_floor(Vector2(-700, 0), Vector2(1600, 0))
	s.add_stairs(Vector2(300, 0), Vector2(650, -280))
	s.add_floor(Vector2(650, -280), Vector2(1600, -280))
	s.add_wall(-700, -2000, 2000)
	s.add_wall(1600, -2000, 2000)
	# The railing along the stairwell upstairs (HouseLayout.blocks).
	s.add_block(300, 650, -2.0, HouseLayout.STAIR_BAND - 0.12, -280, 0, HouseLayout.WALL_H)
	var sim := CarrySim.new(balance, s)
	sim.respawn_point = Vector2(-200, 0)
	sim.fall_limit_y = 600.0
	var nav := NavGraph.new(s)
	var player: MoverState = sim.add_mover(player_at)
	# In step with Bob: the player matches his slow pace (mouse wheel).
	player.pace = balance.bot.pace
	var bob_body: MoverState = sim.add_mover(bob_at)
	var bob := BotBrain.new(balance.bot, sim, nav, bob_body, player, 77)
	return {"sim": sim, "player": player, "bob": bob, "body": bob_body}


## Runs n seconds; returns every sim + bot event.
func _run(w: Dictionary, seconds: float) -> Array[Dictionary]:
	var sim: CarrySim = w["sim"]
	var bob: BotBrain = w["bob"]
	var all: Array[Dictionary] = []
	for i: int in roundi(seconds / DT):
		bob.think(DT)
		all.append_array(bob.events)
		sim.step(DT)
		all.append_array(sim.events)
	return all


func _has(events: Array[Dictionary], type: StringName) -> bool:
	for e: Dictionary in events:
		if e["type"] == type:
			return true
	return false


func _player_grabs(w: Dictionary, it: ItemState, grip: int) -> void:
	var sim: CarrySim = w["sim"]
	var p: MoverState = w["player"]
	p.pos.x = sim.grip_pos(it, grip).x
	p.prev_x = p.pos.x
	assert_true(sim.try_grab(p), "player grabbed grip %d" % grip)


func test_bob_takes_free_end() -> void:
	var w: Dictionary = _world(Vector2(0, 0), Vector2(-300, 0))
	var sim: CarrySim = w["sim"]
	var it: ItemState = sim.add_item(sofa, Vector2(200, 0))
	_player_grabs(w, it, 1)
	_run(w, 8.0)
	var body: MoverState = w["body"]
	assert_true(body.item == it, "Bob holds the sofa")
	assert_eq(it.holder_count(), 2)


func test_carry_on_floor_keeps_spacing() -> void:
	var w: Dictionary = _world(Vector2(0, 0), Vector2(-300, 0))
	var sim: CarrySim = w["sim"]
	var p: MoverState = w["player"]
	var it: ItemState = sim.add_item(sofa, Vector2(200, 0))
	_player_grabs(w, it, 0)
	_run(w, 8.0)
	assert_eq(it.holder_count(), 2, "both hold")
	p.move = -1.0
	var events: Array[Dictionary] = _run(w, 3.0)
	assert_true(not _has(events, &"grip_broken"), "no tearing on the floor")
	assert_eq(it.holder_count(), 2)
	assert_true(it.tension < 0.5, "little tension, got %f" % it.tension)


func test_carry_down_the_stairs() -> void:
	var w: Dictionary = _world(Vector2(800, -280), Vector2(1200, -280))
	var sim: CarrySim = w["sim"]
	var p: MoverState = w["player"]
	var it: ItemState = sim.add_item(sofa, Vector2(900, -280))
	_player_grabs(w, it, 0)
	_run(w, 8.0)
	assert_eq(it.holder_count(), 2, "Bob joined upstairs")
	# Walk in to the stairwell first (the railing stops you at the front).
	p.climb = true
	_run(w, 2.0)
	p.climb = false
	p.move = -1.0
	var events: Array[Dictionary] = _run(w, 14.0)
	assert_true(not _has(events, &"grip_broken"), "no tearing down the stairs")
	assert_eq(it.holder_count(), 2, "still carried together")
	assert_near(p.pos.y, 0.0, 0.01, "player downstairs")
	assert_true(it.center.y > -120.0, "sofa came down, y=%f" % it.center.y)


## Owner: carrying down, Bob stayed at the front edge upstairs and never went
## to the stairs. At the top he walks in past the railing and follows.
func test_bob_follows_down_the_stairs_from_the_top() -> void:
	var w: Dictionary = _world(Vector2(760, -280), Vector2(1100, -280))
	var sim: CarrySim = w["sim"]
	var p: MoverState = w["player"]
	var body: MoverState = w["body"]
	var it: ItemState = sim.add_item(sofa, Vector2(860, -280))
	_player_grabs(w, it, 0)
	_run(w, 8.0)
	assert_eq(it.holder_count(), 2, "Bob joined upstairs")
	# The player walks in to the flight and down it.
	p.climb = true
	_run(w, 2.0)
	p.climb = false
	p.move = -1.0
	var events: Array[Dictionary] = _run(w, 16.0)
	assert_true(not _has(events, &"grip_broken"), "no tearing down the stairs")
	assert_eq(it.holder_count(), 2, "still carried together")
	assert_true(p.pos.y > -5.0, "player downstairs, y=%f" % p.pos.y)
	assert_true(body.pos.y > -140.0, "Bob came down the flight too, y=%f depth %.2f" % [body.pos.y, body.depth])

func test_carry_up_the_stairs() -> void:
	var w: Dictionary = _world(Vector2(100, 0), Vector2(-300, 0))
	var sim: CarrySim = w["sim"]
	var p: MoverState = w["player"]
	var it: ItemState = sim.add_item(sofa, Vector2(160, 0))
	_player_grabs(w, it, 1)
	_run(w, 8.0)
	assert_eq(it.holder_count(), 2, "Bob joined")
	p.move = 1.0
	p.climb = true
	var events: Array[Dictionary] = _run(w, 16.0)
	assert_true(not _has(events, &"grip_broken"), "no tearing up the stairs")
	assert_eq(it.holder_count(), 2, "still carried together")
	assert_near(p.pos.y, -280.0, 0.01, "player upstairs")
	var body: MoverState = w["body"]
	assert_true(body.pos.y < -200.0, "Bob came up too, y=%f" % body.pos.y)


func test_bob_lets_go_after_player() -> void:
	var w: Dictionary = _world(Vector2(0, 0), Vector2(-300, 0))
	var sim: CarrySim = w["sim"]
	var p: MoverState = w["player"]
	var body: MoverState = w["body"]
	var it: ItemState = sim.add_item(sofa, Vector2(200, 0))
	_player_grabs(w, it, 1)
	_run(w, 8.0)
	sim.release(p)
	_run(w, 0.5)
	assert_true(body.item == it, "still holding half a second later")
	_run(w, 1.0)
	assert_true(body.item == null, "released after ~1 s")


func test_bob_trips_and_makes_noise() -> void:
	var w: Dictionary = _world(Vector2(0, 0), Vector2(-300, 0))
	var sim: CarrySim = w["sim"]
	var it: ItemState = sim.add_item(sofa, Vector2(200, 0))
	_player_grabs(w, it, 1)
	var events: Array[Dictionary] = _run(w, 25.0)
	var bob: BotBrain = w["bob"]
	assert_true(bob.stumbles >= 1, "tripped at least once in 25 s")
	assert_true(_has(events, &"trip"))
	var loud: float = 0.0
	for e: Dictionary in events:
		if e["type"] == &"noise" and e["loud"] and e["amount"] >= balance.bot.trip_noise:
			loud += e["amount"]
	assert_true(loud >= balance.bot.trip_noise, "a trip is a loud +9")


func test_bob_follows_and_comes_when_called() -> void:
	var w: Dictionary = _world(Vector2(900, -280), Vector2(-300, 0))
	var body: MoverState = w["body"]
	_run(w, 16.0)
	assert_true(body.pos.y < -200.0 and absf(body.pos.x - 900.0) < 150.0, "followed the player upstairs")
	# Called while already close: comes right up.
	var bob: BotBrain = w["bob"]
	bob.summon()
	assert_eq(bob.bubble, "Бегу!", "says he is coming")
	_run(w, 2.0)
	assert_true(absf(body.pos.x - 900.0) <= balance.bot.follow_near + 5.0, "came when called")


func test_bob_never_takes_items_alone() -> void:
	var w: Dictionary = _world(Vector2(-300, 0), Vector2(190, 0))
	var sim: CarrySim = w["sim"]
	var it: ItemState = sim.add_item(sofa, Vector2(200, 0))
	_run(w, 8.0)
	assert_true(not it.is_held(), "Bob did not pick it up")


func test_rushing_player_drops_bobs_corner() -> void:
	var w: Dictionary = _world(Vector2(0, 0), Vector2(-300, 0))
	var sim: CarrySim = w["sim"]
	var p: MoverState = w["player"]
	var it: ItemState = sim.add_item(sofa, Vector2(200, 0))
	_player_grabs(w, it, 1)
	_run(w, 8.0)
	assert_eq(it.holder_count(), 2, "Bob joined")
	p.pace = 1.0
	p.move = 1.0 if (w["body"] as MoverState).pos.x < p.pos.x else -1.0
	var events: Array[Dictionary] = _run(w, 3.0)
	assert_true(_has(events, &"corner_drop"), "Bob walks slowly: his corner drops")
	assert_true(p.item == it, "the player still has the sofa")
