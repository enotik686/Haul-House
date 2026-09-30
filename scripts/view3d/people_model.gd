class_name PeopleModel
extends RefCounted
## The movers' bodies: Quaternius Ultimate Modular Men / Women (CC0,
## assets/models/people, glTF, one 62-bone humanoid rig, T-pose, ~1.85 m,
## 24 clips). Adult cartoon people in the "cartoon suburbia" look (close to
## Neighbors: Suburban Warfare). Helpers for Character3D: which file a look is,
## per-instance materials split into shirt / trousers / the rest, the kit's
## clips under the names Character3D plays, a carry pose computed from the
## bones, and where the head and chest are for outfit pieces.

const DIR: String = "res://assets/models/people/"
## Outfit look style -> model file (the look ids stayed from the Kenney kit).
const LOOKS: Dictionary = {
	"male-a": "Casual_2", "male-b": "Casual_Hoodie", "male-c": "Suit",
	"male-d": "Worker", "male-e": "Farmer", "male-f": "Beach",
	"female-a": "Woman_Casual", "female-b": "Woman_Formal", "female-c": "Woman_Soldier",
	"female-d": "Woman_Witch", "female-e": "Punk", "female-f": "Adventurer",
}
## Meshes kept (a character file also has props such as a pistol).
const PARTS: PackedStringArray = ["_Body", "_Legs", "_Feet", "_Head"]
const HEAD: String = "Head"
const TORSO: String = "Chest"
const UPPER_ARMS: PackedStringArray = ["UpperArm.L", "UpperArm.R"]
const LOWER_ARMS: PackedStringArray = ["LowerArm.L", "LowerArm.R"]
## Character3D's clip names -> the kit's.
const CLIPS: Dictionary = {
	"idle": "Idle", "walk": "Walk", "sprint": "Run", "jump": "Idle_Neutral",
	"fall": "HitRecieve", "die": "Death", "holding-both": "Idle",
	"interact-right": "Interact", "holding-right-shoot": "Idle_Gun_Pointing",
	"interact-left": "Wave", "emote-yes": "Wave", "emote-no": "HitRecieve_2",
	"attack-kick-right": "Punch_Right",
}
const LOOPED: PackedStringArray = ["idle", "walk", "sprint", "attack-kick-right"]
## Cartoon proportions on the adult rig: a bigger head and big hands (final looks; children are divided by their parent's, see
## CharacterModel.caricature_pose).
const CARICATURE: Dictionary = {
	"Head": Vector3(1.18, 1.18, 1.18),
	"Wrist.L": Vector3(1.3, 1.3, 1.3),
	"Wrist.R": Vector3(1.3, 1.3, 1.3),
}
## Model units: the chest box the torso pieces map onto (around the Chest bone).
const CHEST_HALF := Vector3(0.2, 0.22, 0.14)
const CHEST_OFFSET := Vector3(0.0, 0.08, 0.0)


static func instantiate(look: String) -> Node3D:
	return (load(DIR + String(LOOKS.get(look, LOOKS["male-a"])) + ".gltf") as PackedScene).instantiate()


## Hides props and gives every surface its own toon material. Returns
## {"top": [mats], "bottom": [mats]}: the body's clothing surfaces (skin kept)
## and the legs' first surface.
static func dress_parts(model: Node3D) -> Dictionary:
	var top: Array[StandardMaterial3D] = []
	var bottom: Array[StandardMaterial3D] = []
	for n: Node in model.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = n
		var part: String = ""
		for p: String in PARTS:
			if String(mi.name).ends_with(p):
				part = p
		if part.is_empty():
			mi.visible = false
			continue
		for s: int in mi.mesh.get_surface_count():
			var src: Material = mi.mesh.surface_get_material(s)
			var m: StandardMaterial3D = (src.duplicate() as StandardMaterial3D) if src is StandardMaterial3D else StandardMaterial3D.new()
			View3D.toon(m)
			m.roughness = 0.9
			m.metallic = 0.0
			mi.set_surface_override_material(s, m)
			var skin: bool = src != null and src.resource_name.to_lower().begins_with("skin")
			if part == "_Body" and not skin:
				top.append(m)
			elif part == "_Legs" and not skin and bottom.is_empty():
				bottom.append(m)
	return {"top": top, "bottom": bottom}


## The shirt: its biggest cloth surface (the first) in the top colour, a second
## one (tie, vest, collar) in the second colour; trousers in the bottom colour.
static func recolor(parts: Dictionary, top: Color, top2: Color, bottom: Color, _bottom2: Color) -> void:
	var tops: Array = parts.get("top", [])
	for i: int in tops.size():
		if i <= 1:
			(tops[i] as StandardMaterial3D).albedo_color = top if i == 0 else top2
	for m: StandardMaterial3D in parts.get("bottom", []):
		m.albedo_color = bottom


## Adds the names Character3D plays to the player's library (once per shared
## library) and marks the looping ones.
static func alias_animations(ap: AnimationPlayer) -> void:
	var lib: AnimationLibrary = ap.get_animation_library(&"")
	if lib == null:
		return
	for name: String in CLIPS:
		if lib.has_animation(name):
			continue
		var src: String = CLIPS[name]
		if lib.has_animation(src):
			lib.add_animation(name, lib.get_animation(src))
	for name: String in LOOPED:
		if lib.has_animation(name):
			lib.get_animation(name).loop_mode = Animation.LOOP_LINEAR


## Rotations (local, for UPPER_ARMS then LOWER_ARMS) that hold both arms out
## forward and a bit down, as if carrying a box, computed from the rest pose:
## each bone is turned so it points from itself to where it should.
static func hold_pose(skel: Skeleton3D) -> Array[Quaternion]:
	var out: Array[Quaternion] = []
	for i: int in 2:
		var side: float = 1.0 if i == 0 else -1.0
		var b: int = skel.find_bone(UPPER_ARMS[i])
		var c: int = skel.find_bone(LOWER_ARMS[i])
		if b < 0 or c < 0:
			out.append(Quaternion.IDENTITY)
			continue
		# Which way is "left" on this rig: the side the left arm sticks out.
		var sx: float = signf(skel.get_bone_global_rest(c).origin.x - skel.get_bone_global_rest(b).origin.x)
		side = sx if sx != 0.0 else side
		out.append(_aim(skel, b, c, Vector3(side * 0.28, -0.42, 1.0)))
	return out


## Local rotation of bone b that points it (towards its child c) along dir
## (skeleton space).
static func _aim(skel: Skeleton3D, b: int, c: int, dir: Vector3) -> Quaternion:
	var g: Transform3D = skel.get_bone_global_rest(b)
	var now: Vector3 = (skel.get_bone_global_rest(c).origin - g.origin).normalized()
	var turn := Quaternion(now, dir.normalized())
	var p: int = skel.get_bone_parent(b)
	var parent_basis: Basis = skel.get_bone_global_rest(p).basis if p >= 0 else Basis()
	return (parent_basis.inverse() * (Basis(turn) * g.basis)).get_rotation_quaternion()


## Transforms (in the head / chest bone's space) that map the outfit pieces'
## old coordinates (a head sphere of radius old_r around old_head, a torso box
## old_torso_half around old_torso) onto this model.
static func spaces(model: Node3D, skel: Skeleton3D, old_head: Vector3, old_r: float, old_torso: Vector3, old_torso_half: Vector3) -> Dictionary:
	var head_box := AABB()
	for n: Node in model.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = n
		if String(mi.name).ends_with("_Head"):
			head_box = mi.get_aabb()
	var hb: int = skel.find_bone(HEAD)
	var tb: int = skel.find_bone(TORSO)
	var head_rest: Transform3D = skel.get_bone_global_rest(hb)
	var torso_rest: Transform3D = skel.get_bone_global_rest(tb)
	# The skull without the hair's height: a sphere fitted to the box width.
	var hs: Vector3 = Vector3.ONE * (minf(head_box.size.x, head_box.size.z) * 0.5 / old_r)
	var center: Vector3 = head_box.get_center() - Vector3(0.0, head_box.size.y * 0.08, 0.0)
	var head_in_model := Transform3D(Basis.from_scale(hs), center - old_head * hs)
	var ts: Vector3 = CHEST_HALF / old_torso_half
	var chest: Vector3 = torso_rest.origin + CHEST_OFFSET
	var torso_in_model := Transform3D(Basis.from_scale(ts), chest - old_torso * ts)
	return {"head": head_rest.affine_inverse() * head_in_model, "torso": torso_rest.affine_inverse() * torso_in_model}
