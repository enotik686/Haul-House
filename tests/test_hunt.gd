extends TestCase
## Phase 15A.3a: the hunt. The Shadow locks on to the mover it heard, chases
## faster, only catches that mover, loses them when contact breaks and then
## searches where it last had them.

const DT: float = 1.0 / 60.0

var shadow: MonsterData = load("res://resources/monsters/shadow.tres") as MonsterData


func _world() -> Array:
	GameManager.balance = load(GameManager.BALANCE_PATH) as GameBalance
	var s := WalkSurfaces.new()
	s.add_floor(Vector2(-700, 0), Vector2(1600, 0))
	s.add_wall(-700, -2000, 2000)
	s.add_wall(1600, -2000, 2000)
	var sim := CarrySim.new(GameManager.balance, s)
	var ms := MonsterSim.new(shadow, sim, NavGraph.new(s))
	return [sim, ms]


func test_a_sound_locks_it_on_and_it_growls() -> void:
	var w: Array = _world()
	var sim: CarrySim = w[0]
	var ms: MonsterSim = w[1]
	var loud: MoverState = sim.add_mover(Vector2(900, 0))
	var quiet: MoverState = sim.add_mover(Vector2(200, 0))
	ms.wake(PackedVector2Array([Vector2(500, 0)]))
	ms.events.clear()
	ms.hear(1.0, loud.pos, 0, loud.id)
	assert_eq(ms.hunt_target, -1, "a whisper is not enough")
	ms.hear(5.0, loud.pos, 0, loud.id)
	assert_eq(ms.hunt_target, loud.id, "locked on the one who made the sound")
	assert_eq(ms.events[0]["type"], &"hunt", "a growl tells them")
	ms.step(DT, 60.0)
	var hunting: float = absf(ms.body.vel.x)
	assert_true(hunting > shadow.chase_speed(60.0), "faster while it hunts")
	assert_true(quiet.stun <= 0.0)


func test_it_only_catches_the_one_it_noticed() -> void:
	var w: Array = _world()
	var sim: CarrySim = w[0]
	var ms: MonsterSim = w[1]
	var m: MoverState = sim.add_mover(Vector2(535, 0))
	ms.wake(PackedVector2Array([Vector2(500, 0)]))
	# Standing right next to it but out of its senses? The Shadow feels breath
	# up close: that is a contact, so it locks on first.
	ms.step(DT, 20.0)
	assert_eq(ms.hunt_target, m.id, "sensed up close")
	var w2: Array = _world()
	var sim2: CarrySim = w2[0]
	var ms2: MonsterSim = w2[1]
	var hid: MoverState = sim2.add_mover(Vector2(505, 0))
	hid.hide = 0
	ms2.wake(PackedVector2Array([Vector2(500, 0)]))
	for i: int in 30:
		ms2.step(DT, 20.0)
	assert_eq(ms2.hunt_target, -1, "a hidden mover is never sensed")
	assert_true(hid.stun <= 0.0, "nor caught")


func test_breaking_contact_loses_it_and_it_searches() -> void:
	var w: Array = _world()
	var sim: CarrySim = w[0]
	var ms: MonsterSim = w[1]
	var m: MoverState = sim.add_mover(Vector2(1300, 0))
	ms.wake(PackedVector2Array([Vector2(600, 0)]))
	ms.hear(8.0, m.pos, 0, m.id)
	assert_eq(ms.hunt_target, m.id)
	# It slips away out of earshot and keeps quiet.
	m.pos = Vector2(-650, 0)
	var lost: bool = false
	for i: int in int(shadow.lose_time / DT) + 30:
		ms.step(DT, 30.0)
		for e: Dictionary in ms.events:
			lost = lost or e["type"] == &"lost"
		if lost:
			break
	assert_true(lost, "quiet and far: it loses the mover")
	assert_eq(ms.hunt_target, -1)
	assert_eq(ms.sound_at, Vector2(1300, 0), "and heads for where it last had them")
	assert_true(m.stun <= 0.0, "never caught")


func test_stomps_while_hunting() -> void:
	var w: Array = _world()
	var sim: CarrySim = w[0]
	var ms: MonsterSim = w[1]
	var m: MoverState = sim.add_mover(Vector2(1300, 0))
	ms.wake(PackedVector2Array([Vector2(600, 0)]))
	ms.hear(8.0, m.pos, 0, m.id)
	var stomps: int = 0
	for i: int in 120:
		ms.step(DT, 60.0)
		for e: Dictionary in ms.events:
			stomps += int(e["type"] == &"stomp")
	assert_true(stomps >= 2, "heard as it comes")


## Counterplay: a teammate's shout pulls the hunter off a hidden mate's spot
## (it turns to the one who shouted), and Bob does it for the player in solo,
## then hides himself.
func test_a_shout_pulls_it_off_a_hiding_spot() -> void:
	GameManager.balance = load(GameManager.BALANCE_PATH) as GameBalance
	var house: HouseData = load("res://resources/houses/family_house.tres")
	var sim := CarrySim.new(GameManager.balance, house.layout.build_surfaces())
	sim.hides = house.layout.hide_spots().duplicate(true)
	var h: Dictionary = sim.hides[0]
	var hider: MoverState = sim.add_mover(Vector2(float(h["x"]), float(h["y"])))
	hider.lane = int(h["lane"])
	hider.grounded = true
	assert_true(sim.enter_hide(hider, 0))
	var mate: MoverState = sim.add_mover(Vector2(float(h["x"]) - 400.0, float(h["y"])))
	mate.lane = hider.lane
	mate.grounded = true
	var ms := MonsterSim.new(shadow, sim, NavGraph.new(sim.surfaces))
	ms.wake(PackedVector2Array([Vector2(float(h["x"]) + 200.0, float(h["y"]))]), PackedInt32Array([hider.lane]))
	ms._suspect_spot(0, 0.8)
	assert_eq(ms.suspect, 0)
	ms.hear(GameManager.balance.shout_noise, mate.pos, mate.lane, mate.id)
	assert_eq(ms.hunt_target, mate.id, "it turns to the one who shouted")
	assert_eq(ms.suspect, -1, "and forgets the spot")


func test_bob_shouts_for_the_hidden_player_and_gets_away() -> void:
	GameManager.balance = load(GameManager.BALANCE_PATH) as GameBalance
	var house: HouseData = load("res://resources/houses/family_house.tres")
	var sim := CarrySim.new(GameManager.balance, house.layout.build_surfaces())
	sim.hides = house.layout.hide_spots().duplicate(true)
	var h: Dictionary = sim.hides[0]
	var player: MoverState = sim.add_mover(Vector2(float(h["x"]), float(h["y"])))
	player.lane = int(h["lane"])
	player.grounded = true
	sim.enter_hide(player, 0)
	var bob_body: MoverState = sim.add_mover(Vector2(float(h["x"]) - 250.0, float(h["y"])))
	bob_body.lane = player.lane
	bob_body.grounded = true
	var nav := NavGraph.new(sim.surfaces)
	var bob := BotBrain.new(GameManager.balance.bot, sim, nav, bob_body, player, 7)
	var ms := MonsterSim.new(shadow, sim, nav)
	ms.wake(PackedVector2Array([Vector2(float(h["x"]) + 300.0, float(h["y"]))]), PackedInt32Array([player.lane]))
	bob.monsters = [ms]
	ms._suspect_spot(0, 0.8)
	var shouted: bool = false
	for i: int in 60 * 15:
		bob.think(DT)
		for e: Dictionary in bob.events:
			if e["type"] == &"noise":
				shouted = true
				ms.hear(e["amount"], e["position"], e["lane"], e["mover"])
		sim.step(DT)
		ms.step(DT, 50.0)
	assert_true(shouted, "Bob shouted")
	assert_true(bob_body.hp >= GameManager.balance.max_hp - 0.01 and bob_body.stun <= 0.0, "and got away (hid, ran or froze)")
	assert_true(player.hidden and player.stun <= 0.0, "the player was not found")


## Fear: an awake monster close by makes carrying tire the arms faster.
func test_fear_drains_stamina_faster() -> void:
	var w: Array = _world()
	var sim: CarrySim = w[0]
	var ms: MonsterSim = w[1]
	var box: ItemData = load("res://resources/items/box.tres")
	var drains: Array[float] = []
	for scared: bool in [false, true]:
		var s2 := CarrySim.new(GameManager.balance, sim.surfaces)
		var m: MoverState = s2.add_mover(Vector2(0.0, 0.0))
		m.grounded = true
		var it: ItemState = s2.add_item(box, Vector2(0.0, 0.0))
		m.pos.x = s2.grip_pos(it, 0).x
		s2.try_grab(m)
		var ms2 := MonsterSim.new(shadow, s2, NavGraph.new(s2.surfaces))
		ms2.wake(PackedVector2Array([m.pos + Vector2(60.0, 0.0)]))
		m.fear = ms2.fear_of(m) if scared else 0.0
		for i: int in 60:
			m.move = 1.0 if i % 2 == 0 else -1.0
			s2.step(DT)
		drains.append(1.0 - m.stamina)
	assert_true(drains[1] > drains[0] * 1.5, "scared arms tire faster (%.3f vs %.3f)" % [drains[1], drains[0]])


## Ambush: after searching in vain the Shadow may slip into the walls, then
## warns (emerge_warn in a room near the crew) and comes out there.
func test_it_lurks_and_comes_out_near_the_crew() -> void:
	GameManager.balance = load(GameManager.BALANCE_PATH) as GameBalance
	var house: HouseData = load("res://resources/houses/family_house.tres")
	var sim := CarrySim.new(GameManager.balance, house.layout.build_surfaces())
	var m: MoverState = sim.add_mover(house.layout.room_centers()[0])
	m.grounded = true
	var d: MonsterData = shadow.duplicate()
	d.lurk_chance = 1.0
	var ms := MonsterSim.new(d, sim, NavGraph.new(sim.surfaces))
	ms.wake(house.layout.room_centers(), house.layout.room_lanes())
	ms._start_lurk()
	assert_eq(ms.mood, MonsterSim.Mood.LURK)
	var warned: bool = false
	var out: bool = false
	for i: int in int((d.lurk_time + 1.0) / DT):
		ms.step(DT, 50.0)
		for e: Dictionary in ms.events:
			warned = warned or e["type"] == &"emerge_warn"
			if e["type"] == &"emerge":
				out = true
				assert_true(warned, "warned before it comes out")
		if out:
			break
	assert_true(out, "it comes out")
	var dist: float = ms.body.pos.distance_to(m.pos)
	assert_true(dist >= 200.0, "not on top of anyone (%.0f px)" % dist)
	assert_true(m.stun <= 0.0, "nobody caught from the walls")


## Seeing hunters prowl at first and only catch after they noticed you.
func test_a_seeing_hunter_notices_before_it_catches() -> void:
	GameManager.balance = load(GameManager.BALANCE_PATH) as GameBalance
	var fiddler: MonsterData = (load("res://resources/monsters/fiddler.tres") as MonsterData).duplicate()
	fiddler.charm_radius = 0.0
	var w: Array = _world()
	var sim: CarrySim = w[0]
	var m: MoverState = sim.add_mover(Vector2(0.0, 0.0))
	m.grounded = true
	var ms := MonsterSim.new(fiddler, sim, NavGraph.new(sim.surfaces))
	ms.wake(PackedVector2Array([Vector2(1000.0, 0.0)]))
	var noticed_at: float = INF
	var caught: bool = false
	for i: int in 60 * 20:
		ms.step(DT, 60.0)
		for e: Dictionary in ms.events:
			if e["type"] == &"hunt" and noticed_at == INF:
				noticed_at = absf(ms.body.pos.x - m.pos.x)
			if e["type"] == &"caught":
				caught = true
		if caught:
			break
	assert_true(noticed_at <= fiddler.sense_radius + 1.0 and noticed_at > fiddler.catch_reach.x, "noticed first, at a distance (%.0f)" % noticed_at)
	assert_true(caught, "then caught")


## Bob panics: very scared with a load, he lets go of his end.
func test_bob_panics_next_to_a_monster() -> void:
	GameManager.balance = load(GameManager.BALANCE_PATH) as GameBalance
	var house: HouseData = load("res://resources/houses/family_house.tres")
	var sim := CarrySim.new(GameManager.balance, house.layout.build_surfaces())
	var sofa: ItemData = load("res://resources/items/sofa.tres")
	var it: ItemState = sim.add_item(sofa, Vector2(620.0, 0.0))
	var player: MoverState = sim.add_mover(sim.grip_pos(it, 0) + Vector2(0.0, 32.0))
	player.grounded = true
	var bob_body: MoverState = sim.add_mover(sim.grip_pos(it, 1) + Vector2(0.0, 32.0))
	bob_body.grounded = true
	sim.try_grab(player)
	sim.try_grab(bob_body)
	var data: BotData = GameManager.balance.bot.duplicate()
	data.panic_chance = 50.0
	var bob := BotBrain.new(data, sim, NavGraph.new(sim.surfaces), bob_body, player, 3)
	bob_body.fear = 1.0
	for i: int in 10:
		bob.think(DT)
		sim.step(DT)
		bob_body.fear = 1.0
		if bob_body.item == null:
			break
	assert_true(bob_body.item == null, "Bob dropped his end")
	assert_true(player.item != null, "the player still holds theirs")


## Thunder: a deaf monster hears nothing.
func test_thunder_masks_sounds() -> void:
	var w: Array = _world()
	var sim: CarrySim = w[0]
	var ms: MonsterSim = w[1]
	var m: MoverState = sim.add_mover(Vector2(900, 0))
	ms.wake(PackedVector2Array([Vector2(500, 0)]))
	ms.deaf = 2.0
	ms.hear(20.0, m.pos, 0, m.id)
	assert_eq(ms.hunt_target, -1, "a crash under the thunder goes unheard")
	for i: int in 150:
		ms.step(DT, 30.0)
	ms.hear(20.0, m.pos, 0, m.id)
	assert_eq(ms.hunt_target, m.id, "after it, heard again")
