class_name Replay
extends RefCounted
## The last seconds of a shift, for the auto replay ("what just happened?!").
## Records CarrySim + monster state at RATE frames per second into a rolling
## window of `length` seconds, plus effects (noise rings, sounds) with their
## times. A clip is a plain Dictionary (JSON-safe): it can be watched again,
## saved to user://clips (F8 in a shift, or from the replay screen) and
## rendered to a video. Pure: no scene nodes.

const RATE: float = 30.0
## Default window (House sets GameBalance.replay_seconds).
const LENGTH: float = 15.0
## How interesting a moment is (the best one of a shift becomes its replay):
## a catch beats a wake beats a slipped grip beats a corner drop; a damaged
## item scores the money it lost.
const INTEREST: Dictionary[StringName, float] = {
	&"caught": 100.0, &"woke": 50.0, &"grip_broken": 35.0, &"corner_drop": 30.0,
}
const CLIP_DIR: String = "user://clips"
## Floats per mover / item in a frame.
## (clips before emotes have 9; a clip says its own in "mf")
const MOVER_F: int = 13
## (clips before chandeliers have 7; a clip says its own in "if")
const ITEM_F: int = 8
## Floats per monster: active, x, y, face, mood, lane, hunt target, suspect
## spot, suspicion.
## (clips before hunts have 6; a clip says its own in "mof")
const MONSTER_F: int = 9

## Seconds kept in the rolling window.
var length: float = LENGTH
var frames: Array[Dictionary] = []
var _t: float = 0.0
var _acc: float = 0.0
var _fx: Array = []


## Remembers a one-off effect ([kind, x, y, amount, lane]) for the next frame.
func add_fx(kind: StringName, at: Vector2, amount: float = 0.0, lane: int = 0) -> void:
	_fx.append([String(kind), at.x, at.y, amount, lane])


## `house_events` = HouseEvents.pack() (empty = the house has none; old clips have none).
func record(dt: float, sim: CarrySim, monsters: Array[MonsterSim], noise: float, time_left: float, house_events: PackedFloat32Array = PackedFloat32Array()) -> void:
	_t += dt
	_acc += dt
	if _acc < 1.0 / RATE:
		return
	_acc = fmod(_acc, 1.0 / RATE)
	var f: Dictionary = capture(sim, monsters, noise, time_left)
	f["t"] = _t
	f["fx"] = _fx
	if not house_events.is_empty():
		f["ev"] = house_events
	_fx = []
	frames.append(f)
	while not frames.is_empty() and frames[0]["t"] < _t - length:
		frames.remove_at(0)


## Interest of a moment: `kind` from INTEREST, or &"damage" with the money lost.
static func interest(kind: StringName, money_lost: float = 0.0) -> float:
	if kind == &"damage":
		return money_lost
	return INTEREST.get(kind, 10.0)


## Saves a clip as JSON in user://clips; returns the file path ("" on failure).
static func save(clip_data: Dictionary, prefix: String = "clip") -> String:
	DirAccess.make_dir_recursive_absolute(CLIP_DIR)
	var stamp: String = Time.get_datetime_string_from_system().replace(":", "-")
	var path: String = ProjectSettings.globalize_path("%s/%s_%s.json" % [CLIP_DIR, prefix, stamp])
	var f: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return ""
	f.store_string(JSON.stringify(clip_data))
	f.close()
	return path


## A copy of the current window, ready to watch or save.
func clip(house_id: StringName) -> Dictionary:
	return {"house": String(house_id), "rate": RATE, "mf": MOVER_F, "if": ITEM_F, "mof": MONSTER_F, "frames": frames.duplicate(true)}


static func capture(sim: CarrySim, monsters: Array[MonsterSim], noise: float, time_left: float) -> Dictionary:
	var m := PackedFloat32Array()
	for mv: MoverState in sim.movers:
		m.append_array([mv.pos.x, mv.pos.y, mv.face, mv.vel.x, mv.stun, float(mv.present),
			float(mv.item.id if mv.item != null else -1), mv.speed_mul, float(mv.lane), float(mv.emote), mv.depth, float(mv.hide), float(mv.down)])
	var i := PackedFloat32Array()
	for it: ItemState in sim.items:
		i.append_array([it.center.x, it.center.y, it.angle, float(it.delivered), it.integrity, it.tension, float(it.lane), it.attached])
	var mo := PackedFloat32Array()
	for ms: MonsterSim in monsters:
		mo.append_array([float(ms.active), ms.body.pos.x, ms.body.pos.y, ms.body.face, float(ms.mood), float(ms.body.lane), float(ms.hunt_target), float(ms.suspect), ms.suspicion])
	return {
		"m": m, "i": i, "mo": mo,
		"n": noise, "tl": time_left, "$": sim.money,
	}


## Duration of a clip in seconds.
static func duration(clip_data: Dictionary) -> float:
	var fr: Array = clip_data.get("frames", [])
	if fr.size() < 2:
		return 0.0
	return float(fr[fr.size() - 1]["t"]) - float(fr[0]["t"])


## Monsters recorded in a clip.
static func monster_count(clip_data: Dictionary) -> int:
	var fr: Array = clip_data.get("frames", [])
	return 1 if fr.is_empty() else maxi(1, floori(PackedFloat32Array(fr[0]["mo"]).size() / float(int(clip_data.get("mof", 6)))))


## Writes the clip state at `t` seconds from its start into sim/monsters.
## Positions are interpolated between frames; flags come from the later one.
static func apply(clip_data: Dictionary, t: float, sim: CarrySim, monsters: Array[MonsterSim]) -> Dictionary:
	var fr: Array = clip_data.get("frames", [])
	if fr.is_empty():
		return {}
	var start: float = float(fr[0]["t"])
	var target: float = start + t
	var j: int = 0
	while j < fr.size() - 2 and float(fr[j + 1]["t"]) < target:
		j += 1
	var a: Dictionary = fr[j]
	var b: Dictionary = fr[mini(j + 1, fr.size() - 1)]
	var span: float = float(b["t"]) - float(a["t"])
	var k: float = clampf((target - float(a["t"])) / span, 0.0, 1.0) if span > 0.0 else 0.0
	var stride: int = int(clip_data.get("mf", 9))
	var ma := PackedFloat32Array(a["m"])
	var mb := PackedFloat32Array(b["m"])
	for n: int in sim.movers.size():
		var o: int = n * stride
		if o + stride > mb.size() or o + stride > ma.size():
			continue
		var mv: MoverState = sim.movers[n]
		# Views estimate its depth speed from the frames (it is not simulated).
		mv.simulated = false
		mv.pos = Vector2(lerpf(ma[o], mb[o], k), lerpf(ma[o + 1], mb[o + 1], k))
		mv.face = 1 if mb[o + 2] >= 0.0 else -1
		mv.vel.x = mb[o + 3]
		mv.stun = mb[o + 4]
		mv.present = mb[o + 5] > 0.5
		var item_id: int = int(mb[o + 6])
		mv.item = sim.items[item_id] if item_id >= 0 and item_id < sim.items.size() else null
		mv.speed_mul = mb[o + 7]
		mv.lane = int(mb[o + 8])
		mv.emote = int(mb[o + 9]) if stride > 9 else -1
		mv.depth = lerpf(ma[o + 10], mb[o + 10], k) if stride > 10 else 0.0
		mv.hide = int(mb[o + 11]) if stride > 11 else -1
		mv.down = mb[o + 12] > 0.5 if stride > 12 else false
	var istride: int = int(clip_data.get("if", 7))
	var ia := PackedFloat32Array(a["i"])
	var ib := PackedFloat32Array(b["i"])
	for n: int in sim.items.size():
		var o: int = n * istride
		if o + istride > ib.size():
			continue
		var it: ItemState = sim.items[n]
		it.center = Vector2(lerpf(ia[o], ib[o], k), lerpf(ia[o + 1], ib[o + 1], k))
		it.angle = lerp_angle(ia[o + 2], ib[o + 2], k)
		it.delivered = ib[o + 3] > 0.5
		it.integrity = ib[o + 4]
		it.tension = ib[o + 5]
		it.lane = int(ib[o + 6])
		it.attached = ib[o + 7] if istride > 7 else 0.0
	var mo := PackedFloat32Array(b["mo"])
	var moa := PackedFloat32Array(a["mo"])
	var mstride: int = int(clip_data.get("mof", 6))
	for n: int in monsters.size():
		var o: int = n * mstride
		if o + mstride > mo.size() or o + mstride > moa.size():
			continue
		var ms: MonsterSim = monsters[n]
		ms.active = mo[o] > 0.5
		ms.body.pos = Vector2(lerpf(moa[o + 1], mo[o + 1], k), lerpf(moa[o + 2], mo[o + 2], k))
		ms.body.face = 1 if mo[o + 3] >= 0.0 else -1
		ms.mood = int(mo[o + 4]) as MonsterSim.Mood
		ms.body.lane = int(mo[o + 5])
		ms.hunt_target = int(mo[o + 6]) if mstride > 6 else -1
		ms.suspect = int(mo[o + 7]) if mstride > 8 else -1
		ms.suspicion = mo[o + 8] if mstride > 8 else 0.0
	sim.money = int(b["$"])
	return {"noise": float(b["n"]), "time_left": float(b["tl"]), "frame": j, "house_events": PackedFloat32Array(b.get("ev", []))}


## Effects of frames (from, to] (indices), for rings and sounds during playback.
static func fx_between(clip_data: Dictionary, from_frame: int, to_frame: int) -> Array:
	var out: Array = []
	var fr: Array = clip_data.get("frames", [])
	for j: int in range(maxi(0, from_frame + 1), mini(to_frame + 1, fr.size())):
		out.append_array(fr[j].get("fx", []))
	return out
