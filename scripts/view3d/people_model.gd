class_name PeopleModel
extends RefCounted
## The movers' bodies: KayKit Adventurers (Kay Lousberg, CC0,
## assets/models/kaykit, glb + palette texture, one shared rig, 76 clips): the
## chunky cartoon KayKit look the owner picked (KayKit Series 5 style). Their
## weapons, helmets, hats and capes are hidden; the clothes take the outfit
## colours through kaykit_cloth.gdshader (skin and faces stay). Helpers for
## Character3D: which file a look is, the scale for the house, materials split
## into shirt / trousers, the kit's clips under the names Character3D plays, a
## carry pose computed from the bones, and where the head and chest are for
## outfit pieces. Another KayKit character on the same rig (e.g. from a paid
## KayKit pack) only needs a line in LOOKS.

const DIR: String = "res://assets/models/kaykit/"
## Outfit look style -> model file (the look ids stayed from the first kit;
## the outfit colours make the difference between two looks on one body).
const LOOKS: Dictionary = {
	"male-a": "Rogue", "male-b": "Barbarian", "male-c": "Knight",
	"male-d": "Barbarian", "male-e": "Mage", "male-f": "Rogue_Hooded",
	"female-a": "Rogue_Hooded", "female-b": "Mage", "female-c": "Knight",
	"female-d": "Rogue", "female-e": "Barbarian", "female-f": "Mage",
}
## Movers stand this tall in the house (m): a storey (~2 m) reads as roomy.
const HEIGHT: float = 0.85
## Mesh name endings: kept body parts; everything else (weapons in the hand
## slots, hats, helmets, capes) is hidden.
const TOP_PARTS: PackedStringArray = ["_Body", "_ArmLeft", "_ArmRight"]
const BOTTOM_PARTS: PackedStringArray = ["_LegLeft", "_LegRight"]
const HEAD_PART: String = "_Head"
const HEAD: String = "head"
const TORSO: String = "chest"
const UPPER_ARMS: PackedStringArray = ["upperarm.l", "upperarm.r"]
const LOWER_ARMS: PackedStringArray = ["lowerarm.l", "lowerarm.r"]
const UPPER_LEGS: PackedStringArray = ["upperleg.l", "upperleg.r"]
## Character3D's clip names -> the kit's.
const CLIPS: Dictionary = {
	"idle": "Idle", "walk": "Walking_A", "sprint": "Running_A", "jump": "Jump_Idle",
	"fall": "Jump_Idle", "die": "Death_A", "holding-both": "Idle",
	"interact-right": "Interact", "holding-right-shoot": "1H_Ranged_Aiming",
	"interact-left": "Cheer", "emote-yes": "Use_Item", "emote-no": "Hit_B",
	"attack-kick-right": "Spellcasting",
	"stub": "Hit_A", "exhausted": "Sit_Floor_Down", "boost": "Blocking",
}
const LOOPED: PackedStringArray = ["idle", "walk", "sprint", "fall", "attack-kick-right", "boost"]
## A bigger head and hands on top of the kit's own chunky proportions (final
## looks; children are divided by their parent's, see CharacterModel.caricature_pose).
const CARICATURE: Dictionary = {
	"hand.l": Vector3(1.2, 1.2, 1.2),
	"hand.r": Vector3(1.2, 1.2, 1.2),
}
## Model units: the chest box the torso pieces map onto (around the chest bone).
const CHEST_HALF := Vector3(0.38, 0.4, 0.3)
const CHEST_OFFSET := Vector3(0.0, 0.2, 0.0)

const CLOTH: Shader = preload("res://assets/shaders/kaykit_cloth.gdshader")
const HEAD_SHADER: Shader = preload("res://assets/shaders/kaykit_head.gdshader")


static func instantiate(look: String) -> Node3D:
	return (load(DIR + String(LOOKS.get(look, LOOKS["male-a"])) + ".glb") as PackedScene).instantiate()


## Uniform scale that makes the (visible) figure HEIGHT tall.
static func scale_for(model: Node3D) -> float:
	var top: float = 0.0
	for n: Node in model.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = n
		if mi.visible and _kept(String(mi.name)):
			top = maxf(top, mi.get_aabb().end.y)
	return HEIGHT / top if top > 0.0 else 0.35


static func _kept(mesh_name: String) -> bool:
	for p: String in TOP_PARTS + BOTTOM_PARTS:
		if mesh_name.ends_with(p):
			return true
	return _is_head(mesh_name)


## Hides props, gives the head a toon copy of its material and the clothes a
## recolouring material. Returns {"top": [mats], "bottom": [mats]}.
static func dress_parts(model: Node3D) -> Dictionary:
	var top: Array[ShaderMaterial] = []
	var bottom: Array[ShaderMaterial] = []
	var heads: Array[ShaderMaterial] = []
	for n: Node in model.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = n
		var mesh_name: String = String(mi.name)
		if not _kept(mesh_name):
			mi.visible = false
			continue
		var src: Material = mi.get_active_material(0)
		var tex: Texture2D = (src as BaseMaterial3D).albedo_texture if src is BaseMaterial3D else null
		if _is_head(mesh_name):
			# Own hair colour and skin tone per look (tint_head).
			var head := ShaderMaterial.new()
			head.shader = HEAD_SHADER
			head.set_shader_parameter(&"albedo_tex", tex)
			mi.material_override = head
			heads.append(head)
			continue
		var m := ShaderMaterial.new()
		m.shader = CLOTH
		m.set_shader_parameter(&"albedo_tex", tex)
		mi.material_override = m
		var is_top: bool = false
		for p: String in TOP_PARTS:
			if mesh_name.ends_with(p):
				is_top = true
		(top if is_top else bottom).append(m)
	return {"top": top, "bottom": bottom, "head": heads}



## The look's hair colour and skin tone (CosmeticData color / color2 of a look).
static func tint_head(parts: Dictionary, hair: Color, skin: Color) -> void:
	for m: ShaderMaterial in parts.get("head", []):
		m.set_shader_parameter(&"hair", hair)
		m.set_shader_parameter(&"skin", skin)

## The shirt and sleeves in the top colour, the trousers in the bottom's.
static func recolor(parts: Dictionary, top: Color, _top2: Color, bottom: Color, _bottom2: Color) -> void:
	for m: ShaderMaterial in parts.get("top", []):
		m.set_shader_parameter(&"cloth", top)
	for m: ShaderMaterial in parts.get("bottom", []):
		m.set_shader_parameter(&"cloth", bottom)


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


## Rotations (local, for UPPER_ARMS) that hold both arms out forward and a bit
## down, as if carrying a box, computed from the rest pose: each upper arm is
## turned so it points from itself to where it should.
static func hold_pose(skel: Skeleton3D) -> Array[Quaternion]:
	var out: Array[Quaternion] = []
	for i: int in 2:
		var b: int = skel.find_bone(UPPER_ARMS[i])
		var c: int = skel.find_bone(LOWER_ARMS[i])
		if b < 0 or c < 0:
			out.append(Quaternion.IDENTITY)
			continue
		var side: float = signf(skel.get_bone_global_rest(c).origin.x - skel.get_bone_global_rest(b).origin.x)
		out.append(_aim(skel, b, c, Vector3(side * 0.3, -0.35, 1.0)))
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
		if _is_head(String(mi.name)):
			head_box = mi.get_aabb()
	var head_rest: Transform3D = skel.get_bone_global_rest(skel.find_bone(HEAD))
	var torso_rest: Transform3D = skel.get_bone_global_rest(skel.find_bone(TORSO))
	var hs: Vector3 = Vector3.ONE * (minf(head_box.size.x, head_box.size.z) * 0.5 / old_r)
	var head_in_model := Transform3D(Basis.from_scale(hs), head_box.get_center() - old_head * hs)
	var ts: Vector3 = CHEST_HALF / old_torso_half
	var torso_in_model := Transform3D(Basis.from_scale(ts), torso_rest.origin + CHEST_OFFSET - old_torso * ts)
	return {"head": head_rest.affine_inverse() * head_in_model, "torso": torso_rest.affine_inverse() * torso_in_model}


## The head mesh; some figures wear it with a hood built in ("Rogue_Head_Hooded").
static func _is_head(mesh_name: String) -> bool:
	return mesh_name.ends_with(HEAD_PART) or mesh_name.contains(HEAD_PART + "_")
