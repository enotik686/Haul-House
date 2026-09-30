class_name CharacterModel
extends RefCounted
## Kenney Mini Characters (assets/models/characters, CC0) prepared for outfits:
## a copy of each skinned mesh with per-vertex regions baked in (see
## character.gdshader: COLOR = region, its mean brightness, position along the
## limb; UV2 = rest-pose x, y) and the face's skin colour. Built once per model
## and cached; every Character3D shares the meshes and gets its own material.

const DIR: String = "res://assets/models/characters/"
## Bones of the Kenney rig.
const HEAD: String = "head"
const TORSO: String = "torso"
const ARMS: PackedStringArray = ["arm-left", "arm-right"]
const LEGS: PackedStringArray = ["leg-left", "leg-right"]
## Rest pose: arms stretch out along x from the shoulder to the hand, legs
## go from the foot (y 0) to the hip.
const SHOULDER_X: float = 0.1
const ARM_LEN: float = 0.28
const HIP_Y: float = 0.176
## Caricature proportions (cartoon suburbia, like Neighbors: Suburban
## Warfare): a broad chest, thick arms with big fists, a big head, stubby
## legs. Final looks per bone; a child bone inherits its parent's scale, so
## Character3D divides the children by the torso (see caricature_pose).
const CARICATURE: Dictionary = {
	"torso": Vector3(1.22, 1.0, 1.15),
	"head": Vector3(1.28, 1.28, 1.28),
	"arm-left": Vector3(1.35, 1.08, 1.35),
	"arm-right": Vector3(1.35, 1.08, 1.35),
	"leg-left": Vector3(1.18, 0.94, 1.18),
	"leg-right": Vector3(1.18, 0.94, 1.18),
}


## Bone index -> pose scale that gives CARICATURE on this skeleton.
static func caricature_pose(skel: Skeleton3D, table: Dictionary = CARICATURE) -> Dictionary:
	var out: Dictionary = {}
	for bone: String in table:
		var b: int = skel.find_bone(bone)
		if b < 0:
			continue
		var want: Vector3 = table[bone]
		var p: int = skel.get_bone_parent(b)
		if p >= 0 and table.has(skel.get_bone_name(p)):
			want /= table[skel.get_bone_name(p)] as Vector3
		out[b] = want
	return out

static var _cache: Dictionary[String, Dictionary] = {}


## {meshes: {mesh node name: ArrayMesh}, skin: Color, colormap: Texture2D},
## head_origin, torso_origin (Vector3, rest pose)
## for a model id like "male-a"; empty if the file is missing.
static func prepared(model_id: String) -> Dictionary:
	if _cache.has(model_id):
		return _cache[model_id]
	var path: String = DIR + "character-%s.glb" % model_id
	if not ResourceLoader.exists(path):
		return {}
	var root: Node = (load(path) as PackedScene).instantiate()
	var skel: Skeleton3D = root.find_children("*", "Skeleton3D", true, false)[0]
	var colormap: Texture2D = null
	var meshes: Dictionary[String, ArrayMesh] = {}
	var skin := Color(0.96, 0.78, 0.62)
	var img: Image = null
	for n: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = n
		if colormap == null:
			var m: Material = mi.get_active_material(0)
			if m is BaseMaterial3D:
				colormap = (m as BaseMaterial3D).albedo_texture
				if colormap != null:
					img = colormap.get_image()
					if img != null and img.is_compressed():
						img.decompress()
	var body_src: ArrayMesh = null
	var head_src: ArrayMesh = null
	for n: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = n
		meshes[String(mi.name)] = _bake(mi.mesh as ArrayMesh, skel, img)
		if String(mi.name).begins_with("head"):
			head_src = mi.mesh
		else:
			body_src = mi.mesh
	skin = _skin_colour(body_src, head_src, img, skel)
	var head_bone: int = skel.find_bone(HEAD)
	var torso_bone: int = skel.find_bone(TORSO)
	var out: Dictionary = {
		"meshes": meshes, "skin": skin, "colormap": colormap,
		# Rest-pose bone origins: outfit pieces sit relative to these.
		"head_origin": skel.get_bone_global_rest(head_bone).origin,
		"torso_origin": skel.get_bone_global_rest(torso_bone).origin,
	}
	root.free()
	_cache[model_id] = out
	return out


static func _texel(img: Image, uv: Vector2) -> Color:
	if img == null:
		return Color.GRAY
	return img.get_pixel(clampi(int(uv.x * img.get_width()), 0, img.get_width() - 1),
		clampi(int(uv.y * img.get_height()), 0, img.get_height() - 1))


static func _luma(c: Color) -> float:
	return c.r * 0.299 + c.g * 0.587 + c.b * 0.114


## The copy of a skinned mesh with regions in COLOR and rest x, y in UV2.
static func _bake(src: ArrayMesh, skel: Skeleton3D, img: Image) -> ArrayMesh:
	var head: int = skel.find_bone(HEAD)
	var torso: int = skel.find_bone(TORSO)
	var arms: Array[int] = [skel.find_bone(ARMS[0]), skel.find_bone(ARMS[1])]
	var legs: Array[int] = [skel.find_bone(LEGS[0]), skel.find_bone(LEGS[1])]
	var out := ArrayMesh.new()
	for s: int in src.get_surface_count():
		var arrays: Array = src.surface_get_arrays(s)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var per: int = bones.size() / maxi(1, verts.size())
		var regions := PackedFloat32Array()
		regions.resize(verts.size())
		var along := PackedFloat32Array()
		along.resize(verts.size())
		# Region of every vertex by its strongest bone.
		var sums: Dictionary[float, Vector2] = {}
		for i: int in verts.size():
			var best: int = bones[i * per]
			var bw: float = -1.0
			for k: int in per:
				if weights[i * per + k] > bw:
					bw = weights[i * per + k]
					best = bones[i * per + k]
			var r: float = 0.0
			var v: Vector3 = verts[i]
			if best == torso:
				r = 0.25
			elif arms.has(best):
				r = 0.5
				along[i] = clampf((absf(v.x) - SHOULDER_X) / ARM_LEN, 0.0, 1.0)
			elif legs.has(best):
				r = 0.75
				along[i] = clampf(v.y / HIP_Y, 0.0, 1.0)
			elif best != head:
				r = 0.25
			regions[i] = r
			var l: float = _luma(_texel(img, uvs[i]))
			sums[r] = sums.get(r, Vector2.ZERO) + Vector2(l, 1.0)
		var colors := PackedColorArray()
		colors.resize(verts.size())
		var uv2 := PackedVector2Array()
		uv2.resize(verts.size())
		for i: int in verts.size():
			var sm: Vector2 = sums[regions[i]]
			colors[i] = Color(regions[i], sm.x / sm.y, along[i], 1.0)
			uv2[i] = Vector2(verts[i].x, verts[i].y)
		arrays[Mesh.ARRAY_COLOR] = colors
		arrays[Mesh.ARRAY_TEX_UV2] = uv2
		var flags: int = src.surface_get_format(s) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, flags)
	return out


## The skin: a warm colour found both on the hands (the far end of the arms)
## and on the head, the most common one; failing that, the head's most common
## warm colour (gloved hands).
static func _skin_colour(body: ArrayMesh, head_mesh: ArrayMesh, img: Image, skel: Skeleton3D) -> Color:
	var arms: Array[int] = [skel.find_bone(ARMS[0]), skel.find_bone(ARMS[1])]
	var hands: Dictionary[String, int] = _warm_counts(body, img, func(v: Vector3, bone: int) -> bool:
		return arms.has(bone) and (absf(v.x) - SHOULDER_X) / ARM_LEN > 0.75)
	var head: Dictionary[String, int] = _warm_counts(head_mesh, img, func(_v: Vector3, _bone: int) -> bool: return true)
	var best: String = ""
	for key: String in hands:
		if head.has(key) and (best.is_empty() or hands[key] + head[key] > hands[best] + head[best]):
			best = key
	if best.is_empty():
		for key: String in head:
			if best.is_empty() or head[key] > head[best]:
				best = key
	return Color.html(best) if not best.is_empty() else Color(0.96, 0.78, 0.62)


## Counts of skin-like colours (warm hue, some saturation, not dark) on the
## vertices that pass `keep(rest_position, bone)`.
static func _warm_counts(mesh: ArrayMesh, img: Image, keep: Callable) -> Dictionary[String, int]:
	var counts: Dictionary[String, int] = {}
	if mesh == null or img == null:
		return counts
	var arrays: Array = mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var per: int = bones.size() / maxi(1, verts.size())
	for i: int in verts.size():
		if not keep.call(verts[i], bones[i * per]):
			continue
		var c: Color = _texel(img, uvs[i])
		if (c.h > 0.13 and c.h < 0.95) or c.s < 0.18 or c.s > 0.8 or c.v < 0.3:
			continue
		var key: String = c.to_html(false)
		counts[key] = counts.get(key, 0) + 1
	return counts

