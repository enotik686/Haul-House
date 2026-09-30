extends TestCase
## The auto replay: a rolling 15 s window that plays back the same motion.

const DT: float = 1.0 / 60.0

var balance: GameBalance = load("res://resources/balance.tres") as GameBalance
var box: ItemData = load("res://resources/items/box.tres") as ItemData
var shadow: MonsterData = load("res://resources/monsters/shadow.tres") as MonsterData


func _world() -> Array:
	var s := WalkSurfaces.new()
	s.add_floor(Vector2(-2000, 0), Vector2(4000, 0))
	var sim := CarrySim.new(balance, s)
	var m: MoverState = sim.add_mover(Vector2(0, 0))
	sim.add_item(box, Vector2(0, 0))
	var monster := MonsterSim.new(shadow, sim, NavGraph.new(s))
	var list: Array[MonsterSim] = [monster]
	return [sim, m, list]


func test_window_keeps_last_seconds() -> void:
	var w: Array = _world()
	var rec := Replay.new()
	for i: int in roundi(25.0 / DT):
		(w[0] as CarrySim).step(DT)
		rec.record(DT, w[0], w[2], 0.0, 100.0)
	var d: float = Replay.duration(rec.clip(&"x"))
	assert_true(d > Replay.LENGTH - 0.2 and d <= Replay.LENGTH + 0.05, "about 15 s kept, got %f" % d)


func test_playback_matches_recording_and_survives_json() -> void:
	var w: Array = _world()
	var sim: CarrySim = w[0]
	var m: MoverState = w[1]
	var rec := Replay.new()
	m.move = 1.0
	var truth: Array[float] = []
	for i: int in roundi(3.0 / DT):
		sim.step(DT)
		rec.record(DT, sim, w[2], 12.0, 50.0)
		truth.append(m.pos.x)
	rec.add_fx(&"ring", Vector2(1, 2), 20.0)
	sim.step(DT)
	rec.record(1.0 / Replay.RATE, sim, w[2], 12.0, 50.0)
	var clip: Dictionary = JSON.parse_string(JSON.stringify(rec.clip(&"family_house")))
	assert_eq(clip["house"], "family_house")
	# Play it back into a fresh world.
	var w2: Array = _world()
	var out: Dictionary = Replay.apply(clip, 1.0, w2[0], w2[2])
	var first_t: float = float(clip["frames"][0]["t"])
	var expected: float = truth[clampi(roundi((first_t + 1.0) / DT) - 1, 0, truth.size() - 1)]
	assert_near((w2[1] as MoverState).pos.x, expected, 4.0, "position at 1 s matches the recording")
	assert_near(out["noise"], 12.0, 0.001)
	var fx: Array = Replay.fx_between(clip, 0, clip["frames"].size() - 1)
	assert_eq(fx.size(), 1, "the effect is in the clip")
	assert_eq(fx[0][0], "ring")


func test_window_length_is_settable() -> void:
	var w: Array = _world()
	var rec := Replay.new()
	rec.length = 5.0
	for i: int in roundi(9.0 / DT):
		(w[0] as CarrySim).step(DT)
		rec.record(DT, w[0], w[2], 0.0, 100.0)
	var d: float = Replay.duration(rec.clip(&"x"))
	assert_true(d > 4.8 and d <= 5.05, "about 5 s kept, got %f" % d)


func test_interest_ranks_moments() -> void:
	assert_true(Replay.interest(&"caught") > Replay.interest(&"woke"), "a catch beats a wake")
	assert_true(Replay.interest(&"woke") > Replay.interest(&"corner_drop"), "a wake beats a corner drop")
	assert_near(Replay.interest(&"damage", 160.0), 160.0, 0.001, "a smashed piano scores the money lost")
	assert_true(Replay.interest(&"damage", 160.0) > Replay.interest(&"caught"), "a smashed piano beats a catch")


func test_emotes_replay_and_old_clips_still_play() -> void:
	var w: Array = _world()
	var sim: CarrySim = w[0]
	var m: MoverState = w[1]
	var rec := Replay.new()
	m.move = 1.0
	m.emote = 3
	for i: int in roundi(2.0 / DT):
		sim.step(DT)
		rec.record(DT, sim, w[2], 0.0, 50.0)
	var clip: Dictionary = JSON.parse_string(JSON.stringify(rec.clip(&"x")))
	var w2: Array = _world()
	Replay.apply(clip, 1.0, w2[0], w2[2])
	assert_eq((w2[1] as MoverState).emote, 3, "the emote is replayed")
	# A clip from before emotes: 9 floats per mover, no "mf".
	var old: Dictionary = clip.duplicate(true)
	old.erase("mf")
	for f: Dictionary in old["frames"]:
		var src := PackedFloat32Array(f["m"])
		f["m"] = src.slice(0, 9)
	var w3: Array = _world()
	Replay.apply(old, 1.0, w3[0], w3[2])
	assert_near((w3[1] as MoverState).pos.x, (w2[1] as MoverState).pos.x, 0.01, "an old clip plays the same motion")
	assert_eq((w3[1] as MoverState).emote, -1, "no emote in an old clip")
