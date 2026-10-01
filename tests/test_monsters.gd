extends TestCase
## The three monsters' tricks and how many live in a house, headless on a
## long floor: y=0 from -700 to 1600.

const DT: float = 1.0 / 60.0

var balance: GameBalance = load("res://resources/balance.tres") as GameBalance
var shadow: MonsterData = load("res://resources/monsters/shadow.tres") as MonsterData
var fiddler: MonsterData = load("res://resources/monsters/fiddler.tres") as MonsterData
var mistress: MonsterData = load("res://resources/monsters/mistress.tres") as MonsterData


func _world(data: MonsterData, player_at: Vector2, monster_at: Vector2) -> Array:
	var s := WalkSurfaces.new()
	s.add_floor(Vector2(-700, 0), Vector2(1600, 0))
	var sim := CarrySim.new(balance, s)
	sim.fall_limit_y = 600.0
	var m: MoverState = sim.add_mover(player_at)
	var ms := MonsterSim.new(data, sim, NavGraph.new(s))
	ms.wake(PackedVector2Array([monster_at]))
	return [sim, m, ms]


func test_blind_hunter_ignores_a_quiet_player() -> void:
	var w: Array = _world(shadow, Vector2(300, 0), Vector2(600, 0))
	var ms: MonsterSim = w[2]
	for i: int in 120:
		ms.step(DT, 50.0)
	assert_near(ms.body.pos.x, 600.0, 0.5, "no sound, no hunt: she stays")


func test_blind_hunter_dashes_to_a_loud_sound() -> void:
	var w: Array = _world(shadow, Vector2(-500, 0), Vector2(600, 0))
	var ms: MonsterSim = w[2]
	ms.hear(shadow.dash_trigger + 1.0, Vector2(200, -30))
	assert_eq(ms.mood, MonsterSim.Mood.DASH)
	ms.step(DT, 50.0)
	assert_near(absf(ms.body.vel.x), shadow.dash_speed, 0.01, "dash speed")
	for i: int in 180:
		ms.step(DT, 50.0)
	assert_near(ms.body.pos.x, 200.0, 14.0, "arrived where the sound was")
	assert_near((w[1] as MoverState).pos.x, -500.0, 0.01, "the player far away is untouched")


func test_blind_hunter_walks_to_a_soft_sound() -> void:
	var w: Array = _world(shadow, Vector2(-500, 0), Vector2(600, 0))
	var ms: MonsterSim = w[2]
	ms.hear(shadow.hear_min + 0.5, Vector2(400, 0))
	ms.step(DT, 20.0)
	assert_eq(ms.mood, MonsterSim.Mood.HUNT)
	assert_near(absf(ms.body.vel.x), shadow.chase_speed(20.0), 0.01, "walks, no dash")
	ms.hear(shadow.hear_min * 0.5, Vector2(-600, 0))
	assert_near(ms.sound_at.x, 400.0, 0.01, "too soft to notice")


func test_charm_pulls_players_in() -> void:
	# A fiddler rooted to the spot, so only the tune moves anyone.
	var rooted: MonsterData = fiddler.duplicate()
	rooted.base_speed = 0.0
	rooted.speed_per_noise = 0.0
	var w: Array = _world(rooted, Vector2(100, 0), Vector2(300, 0))
	var sim: CarrySim = w[0]
	var m: MoverState = w[1]
	var ms: MonsterSim = w[2]
	var tuned: bool = false
	for i: int in roundi((fiddler.charm_rest_time + 0.2) / DT):
		ms.step(DT, 20.0)
		for e: Dictionary in ms.events:
			if e["type"] == &"tune" and e["on"]:
				tuned = true
	assert_true(tuned and ms.mood == MonsterSim.Mood.TUNE, "the tune starts after the rest")
	assert_eq(ms.charm_dir(m), 1, "pulled towards the fiddler")
	var x0: float = m.pos.x
	for i: int in 60:
		m.move = -1.0
		ms.apply_charm()
		sim.step(DT)
		ms.step(DT, 20.0)
	assert_true(m.pos.x > x0, "walked to him against the input, x %f -> %f" % [x0, m.pos.x])
	assert_near(ms.body.vel.x, 0.0, 0.01, "he stands still while playing")


func test_charm_has_a_range() -> void:
	var w: Array = _world(fiddler, Vector2(-600, 0), Vector2(300, 0))
	var ms: MonsterSim = w[2]
	ms.mood = MonsterSim.Mood.TUNE
	assert_eq(ms.charm_dir(w[1]), 0, "too far to hear the tune")


func test_statue_freezes_when_watched() -> void:
	var w: Array = _world(mistress, Vector2(100, 0), Vector2(400, 0))
	var m: MoverState = w[1]
	var ms: MonsterSim = w[2]
	m.face = 1
	for i: int in 30:
		ms.step(DT, 50.0)
	assert_true(ms.seen, "watched")
	assert_near(ms.body.pos.x, 400.0, 0.01, "does not move while watched")
	m.face = -1
	ms.step(DT, 50.0)
	assert_true(not ms.seen)
	assert_near(absf(ms.body.vel.x), mistress.chase_speed(50.0) * mistress.unseen_speed_mul, 0.01, "fast when unseen")


func test_statue_eats_light() -> void:
	var w: Array = _world(mistress, Vector2(100, 0), Vector2(200, 0))
	var ms: MonsterSim = w[2]
	assert_near(ms.light_scale(Vector2(150, 0)), mistress.light_kill_scale, 0.001)
	assert_near(ms.light_scale(Vector2(1500, 0)), 1.0, 0.001)


func test_monsters_per_crew() -> void:
	var family: HouseData = load("res://resources/houses/family_house.tres") as HouseData
	var mansion: HouseData = load("res://resources/houses/mansion.tres") as HouseData
	assert_eq(family.monsters_for(1).size(), 2, "the family house: the Shadow and the ghost child")
	assert_eq(family.monsters_for(3).size(), 3, "a crowd wakes one more")
	assert_eq(family.monsters_for(1)[1].id, &"ghost_child")
	assert_eq(mansion.monsters_for(2).size(), 2, "the mansion has two")
	assert_eq(mansion.monsters_for(4).size(), 3, "and three for a full crew")
	assert_eq(mansion.monsters_for(4)[0].id, &"mistress", "the house's own wakes first")


func test_screaming_draws_every_monster() -> void:
	for path: String in ["res://resources/monsters/shadow.tres", "res://resources/monsters/fiddler.tres", "res://resources/monsters/mistress.tres"]:
		var d: MonsterData = load(path)
		assert_true(d.voice_noise(1.0) > 0.0, "%s hears a scream" % d.id)
		assert_true(d.voice_noise(0.9) >= d.voice_noise(0.3), "%s: louder is not quieter" % d.id)
	var shadow: MonsterData = load("res://resources/monsters/shadow.tres")
	var mistress: MonsterData = load("res://resources/monsters/mistress.tres")
	assert_true(shadow.voice_noise(0.9) > mistress.voice_noise(0.9), "the blind Shadow hears a scream best")
	assert_near(mistress.voice_noise(0.2), mistress.voice_noise_per_sec * 0.2, 0.001, "quiet talk: only the monster's own voice hearing")


func test_mimic_bites_whoever_grabs_it() -> void:
	var mimic: MonsterData = load("res://resources/monsters/mimic.tres")
	var s := WalkSurfaces.new()
	s.add_floor(Vector2(-700, 0), Vector2(1600, 0))
	var sim := CarrySim.new(balance, s)
	var m: MoverState = sim.add_mover(Vector2(300, 0))
	var ms := MonsterSim.new(mimic, sim, NavGraph.new(s))
	ms.disguise_at(Vector2(320, 0), 0)
	assert_true(ms.disguised and not ms.active, "it waits as furniture")
	ms.poke(m, Vector2(900, -30))
	assert_true(ms.disguised, "a grab far away does nothing")
	assert_true(not sim.try_grab(m), "there is no item to grab")
	for e: Dictionary in sim.events:
		if e["type"] == &"grab_miss":
			ms.poke(m, e["position"])
	assert_true(ms.active and not ms.disguised, "it woke up")
	assert_true(m.stun > 0.0, "and bit the grabber")
	# Going quiet: it leaves and is furniture again where it stands.
	ms.cooldown = 0.0
	for i: int in roundi((mimic.leave_time + 1.0) / DT):
		ms.step(DT, 0.0)
	assert_true(not ms.active and ms.disguised, "furniture again")


func test_maid_carries_things_home_and_catches_nobody() -> void:
	var maid: MonsterData = load("res://resources/monsters/maid.tres")
	var box: ItemData = load("res://resources/items/box.tres")
	var w: Array = _world(maid, Vector2(600, 0), Vector2(500, 0))
	var sim: CarrySim = w[0]
	var m: MoverState = w[1]
	var ms: MonsterSim = w[2]
	sim.delivery_zone = Rect2(-700, -100, 50, 100)
	var it: ItemState = sim.add_item(box, Vector2(-200, 0))
	it.home_lane = 0
	it.base = Vector2(400, 0)
	sim._layout_free(it)
	for i: int in roundi(20.0 / DT):
		sim.step(DT)
		ms.step(DT, 60.0)
	assert_true(absf(it.center.x - (-200.0)) < 40.0, "the box is back home (at %.0f)" % it.center.x)
	assert_near(m.stun, 0.0, 0.001, "she never catches anyone")


func test_ghost_child_steals_from_a_lonely_mover_but_fears_light() -> void:
	var ghost: MonsterData = load("res://resources/monsters/ghost_child.tres")
	var rags: ToolData = load("res://resources/tools/rags.tres")
	var torch: ToolData = load("res://resources/tools/flashlight.tres")
	var w: Array = _world(ghost, Vector2(300, 0), Vector2(800, 0))
	var sim: CarrySim = w[0]
	var m: MoverState = w[1]
	var ms: MonsterSim = w[2]
	sim.rack = ToolRack.new()
	sim.rack.setup([rags, torch] as Array[ToolData], -600.0, -500.0, 0.0, 4)
	sim.rack.holders[0] = m.id
	sim.apply_gear(m)
	for i: int in roundi(15.0 / DT):
		ms.step(DT, 60.0)
		if not ms.active:
			break
	assert_eq(sim.rack.holders[0], -1, "the rags are back on the van rack")
	assert_true(m.stun <= 0.0, "it steals, it does not catch")
	# With a flashlight it keeps away.
	var w2: Array = _world(ghost, Vector2(300, 0), Vector2(450, 0))
	var sim2: CarrySim = w2[0]
	var m2: MoverState = w2[1]
	var ms2: MonsterSim = w2[2]
	sim2.rack = ToolRack.new()
	sim2.rack.setup([torch] as Array[ToolData], -600.0, -500.0, 0.0, 4)
	sim2.rack.holders[0] = m2.id
	sim2.apply_gear(m2)
	for i: int in roundi(2.0 / DT):
		ms2.step(DT, 60.0)
	assert_true(ms2.body.pos.x > 450.0, "it backs off from the light (at %.0f)" % ms2.body.pos.x)


## With nothing to steal the ghost child does not just stand: it wanders the
## rooms and shoves lying things now and then.
func test_ghost_child_wanders_and_plays_pranks() -> void:
	GameManager.balance = load(GameManager.BALANCE_PATH) as GameBalance
	var house: HouseData = load("res://resources/houses/family_house.tres")
	var sim := CarrySim.new(GameManager.balance, house.layout.build_surfaces())
	sim.rack = ToolRack.new()
	var ghost: MonsterData = load("res://resources/monsters/ghost_child.tres")
	var ms := MonsterSim.new(ghost, sim, NavGraph.new(sim.surfaces))
	var p: MoverState = sim.add_mover(Vector2(-60, 0))
	p.grounded = true
	var box: ItemData = load("res://resources/items/box.tres")
	sim.add_item(box, Vector2(700, 0))
	ms.wake(house.layout.room_centers())
	var start: Vector2 = ms.body.pos
	var travelled: float = 0.0
	var pranks: int = 0
	for i: int in 60 * 40:
		var before: Vector2 = ms.body.pos
		ms.step(1.0 / 60.0, 50.0)
		travelled += before.distance_to(ms.body.pos)
		for e: Dictionary in ms.events:
			if e["type"] == &"prank":
				pranks += 1
	assert_true(travelled > 400.0, "it walks about: %.0f px from %s" % [travelled, start])
	assert_true(pranks >= 2, "and plays pranks: %d" % pranks)
