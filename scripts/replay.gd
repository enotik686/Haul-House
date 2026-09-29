class_name Replay
extends RefCounted
## The last seconds of a shift, for the auto replay ("what just happened?!").
## Records CarrySim + monster state at RATE frames per second into a rolling
## window of LENGTH seconds, plus effects (noise rings, sounds) with their
## times. A clip is a plain Dictionary (JSON-safe): it can be watched again,
## saved to user://replays and rendered to a video. Pure: no scene nodes.

const RATE: float = 30.0
const LENGTH: float = 15.0
## Floats per mover / item in a frame.
const MOVER_F: int = 8
const ITEM_F: int = 6

var frames: Array[Dictionary] = []
var _t: float = 0.0
var _acc: float = 0.0
var _fx: Array = []


## Remembers a one-off effect ([kind, x, y, amount]) for the next frame.
func add_fx(kind: StringName, at: Vector2, amount: float = 0.0) -> void:
	_fx.append([String(kind), at.x, at.y, amount])


func record(dt: float, sim: CarrySim, monster: MonsterSim, noise: float, time_left: float) -> void:
	_t += dt
	_acc += dt
	if _acc < 1.0 / RATE:
		return
	_acc = fmod(_acc, 1.0 / RATE)
	var f: Dictionary = capture(sim, monster, noise, time_left)
	f["t"] = _t
	f["fx"] = _fx
	_fx = []
	frames.append(f)
	while not frames.is_empty() and frames[0]["t"] < _t - LENGTH:
		frames.remove_at(0)


## A copy of the current window, ready to watch or save.
func clip(house_id: StringName) -> Dictionary:
	return {"house": String(house_id), "rate": RATE, "frames": frames.duplicate(true)}


static func capture(sim: CarrySim, monster: MonsterSim, noise: float, time_left: float) -> Dictionary:
	var m := PackedFloat32Array()
	for mv: MoverState in sim.movers:
		m.append_array([mv.pos.x, mv.pos.y, mv.face, mv.vel.x, mv.stun, float(mv.present),
			float(mv.item.id if mv.item != null else -1), mv.speed_mul])
	var i := PackedFloat32Array()
	for it: ItemState in sim.items:
		i.append_array([it.center.x, it.center.y, it.angle, float(it.delivered), it.integrity, it.tension])
	var b: MoverState = monster.body
	return {
		"m": m, "i": i, "mo": PackedFloat32Array([float(monster.active), b.pos.x, b.pos.y, b.face]),
		"n": noise, "tl": time_left, "$": sim.money,
	}


## Duration of a clip in seconds.
static func duration(clip_data: Dictionary) -> float:
	var fr: Array = clip_data.get("frames", [])
	if fr.size() < 2:
		return 0.0
	return float(fr[fr.size() - 1]["t"]) - float(fr[0]["t"])


## Writes the clip state at `t` seconds from its start into sim/monster.
## Positions are interpolated between frames; flags come from the later one.
static func apply(clip_data: Dictionary, t: float, sim: CarrySim, monster: MonsterSim) -> Dictionary:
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
	var ma := PackedFloat32Array(a["m"])
	var mb := PackedFloat32Array(b["m"])
	for n: int in sim.movers.size():
		var o: int = n * MOVER_F
		if o + MOVER_F > mb.size() or o + MOVER_F > ma.size():
			continue
		var mv: MoverState = sim.movers[n]
		mv.pos = Vector2(lerpf(ma[o], mb[o], k), lerpf(ma[o + 1], mb[o + 1], k))
		mv.face = 1 if mb[o + 2] >= 0.0 else -1
		mv.vel.x = mb[o + 3]
		mv.stun = mb[o + 4]
		mv.present = mb[o + 5] > 0.5
		var item_id: int = int(mb[o + 6])
		mv.item = sim.items[item_id] if item_id >= 0 and item_id < sim.items.size() else null
		mv.speed_mul = mb[o + 7]
	var ia := PackedFloat32Array(a["i"])
	var ib := PackedFloat32Array(b["i"])
	for n: int in sim.items.size():
		var o: int = n * ITEM_F
		if o + ITEM_F > ib.size():
			continue
		var it: ItemState = sim.items[n]
		it.center = Vector2(lerpf(ia[o], ib[o], k), lerpf(ia[o + 1], ib[o + 1], k))
		it.angle = lerp_angle(ia[o + 2], ib[o + 2], k)
		it.delivered = ib[o + 3] > 0.5
		it.integrity = ib[o + 4]
		it.tension = ib[o + 5]
	var mo := PackedFloat32Array(b["mo"])
	var moa := PackedFloat32Array(a["mo"])
	monster.active = mo[0] > 0.5
	monster.body.pos = Vector2(lerpf(moa[1], mo[1], k), lerpf(moa[2], mo[2], k))
	monster.body.face = 1 if mo[3] >= 0.0 else -1
	sim.money = int(b["$"])
	return {"noise": float(b["n"]), "time_left": float(b["tl"]), "frame": j}


## Effects of frames (from, to] (indices), for rings and sounds during playback.
static func fx_between(clip_data: Dictionary, from_frame: int, to_frame: int) -> Array:
	var out: Array = []
	var fr: Array = clip_data.get("frames", [])
	for j: int in range(maxi(0, from_frame + 1), mini(to_frame + 1, fr.size())):
		out.append_array(fr[j].get("fx", []))
	return out
