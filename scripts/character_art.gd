class_name CharacterArt
extends RefCounted
## Draws a mover with its outfit on any CanvasItem (the in-house Character and
## the garage wardrobe preview share it). Feet at (0, 0), about 66 px tall.
## Soft light from the front-left: every part gets a lit side and a shaded
## side so the figure reads as a rounded toy, not a flat sticker.

const SKIN := Color(0.94, 0.77, 0.61)
const SHOE := Color(0.08, 0.09, 0.13)
## How much the far side of a part is darkened / the near side lit.
const SHADE: float = 0.28
const LIGHT: float = 0.14


## `pose`: face (-1/1), walk (leg swing phase), moving (0..1), carrying,
## strain (0..1 heavier = darker), tint (player seat color).
static func draw(ci: CanvasItem, pieces: Dictionary[StringName, CosmeticData], pose: Dictionary) -> void:
	var f: float = pose.get("face", 1.0)
	var sw: float = sin(float(pose.get("walk", 0.0)) * 2.0) * 6.0 * float(pose.get("moving", 0.0))
	var tint: Color = pose.get("tint", Color(0.31, 0.63, 1.0))
	var strain: float = pose.get("strain", 0.0)
	var bottom: CosmeticData = pieces.get(&"bottom")
	var top: CosmeticData = pieces.get(&"top")
	# Back leg first (darker), then the front one.
	_leg(ci, Vector2(-4.5 - sw, 0), bottom, tint, 0.18)
	_leg(ci, Vector2(4.5 + sw, 0), bottom, tint, 0.0)
	if bottom != null and bottom.style == &"kilt":
		_kilt(ci, bottom)
	_torso(ci, top, tint, strain, f)
	_arm(ci, top, tint, f, pose.get("carrying", false), sw)
	_head(ci, f)
	_glasses(ci, pieces.get(&"glasses"), f)
	_hat(ci, pieces.get(&"hat"), tint, f)


# --- parts ---------------------------------------------------------------


static func _cloth(c: CosmeticData, tint: Color, fallback: Color) -> Color:
	if c == null:
		return fallback
	return tint if c.player_tint else c.color


static func _leg(ci: CanvasItem, foot: Vector2, bottom: CosmeticData, tint: Color, dim: float) -> void:
	var col: Color = _cloth(bottom, tint, Color(0.17, 0.19, 0.31)).darkened(dim)
	var style: StringName = bottom.style if bottom != null else &"jeans"
	var cloth_to: float = -20.0
	if style == &"shorts" or style == &"kilt":
		# Bare shins under short cloth.
		_rounded(ci, Rect2(foot.x - 3.5, -12, 7, 12), 3.0, SKIN.darkened(dim))
		if style == &"shorts":
			_rounded(ci, Rect2(foot.x - 4.5, -21, 9, 10), 3.0, col)
	else:
		_shaded_rect(ci, Rect2(foot.x - 4.5, cloth_to, 9, 18), 3.5, col)
		match style:
			&"track":
				ci.draw_rect(Rect2(foot.x + 2.0, cloth_to + 1, 1.6, 16), bottom.color2.darkened(dim))
			&"cargo":
				ci.draw_rect(Rect2(foot.x - 3.5, -12, 5, 5), bottom.color2.darkened(dim))
			&"plaid":
				for y: float in [-16.0, -10.0, -4.0]:
					ci.draw_line(Vector2(foot.x - 4.5, y), Vector2(foot.x + 4.5, y), Color(bottom.color2, 0.6), 1.2)
				ci.draw_line(Vector2(foot.x, cloth_to), Vector2(foot.x, -2), Color(bottom.color2, 0.6), 1.2)
			&"jeans":
				ci.draw_line(Vector2(foot.x + 1.5, cloth_to + 2), Vector2(foot.x + 1.5, -3), Color(1, 1, 1, 0.12), 1.0)
	# Shoe with a toe cap pointing forward.
	_rounded(ci, Rect2(foot.x - 5, -4, 11, 5), 2.5, SHOE.lightened(0.05 - dim * 0.2))


static func _kilt(ci: CanvasItem, bottom: CosmeticData) -> void:
	var pts := PackedVector2Array([Vector2(-11, -22), Vector2(11, -22), Vector2(14, -8), Vector2(-14, -8)])
	ci.draw_colored_polygon(pts, bottom.color)
	for x: float in [-7.0, 0.0, 7.0]:
		ci.draw_line(Vector2(x, -22), Vector2(x * 1.25, -8), Color(bottom.color2, 0.7), 1.5)
	ci.draw_line(Vector2(-11, -18), Vector2(11, -18), Color(bottom.color2, 0.5), 1.2)


static func _torso(ci: CanvasItem, top: CosmeticData, tint: Color, strain: float, f: float) -> void:
	var col: Color = _cloth(top, tint, tint).darkened(strain * 0.3)
	var style: StringName = top.style if top != null else &"tee"
	var body := Rect2(-12, -42, 24, 24)
	if style == &"hoodie":
		# The hood hangs behind the neck.
		_rounded(ci, Rect2(-10 - 3 * f, -47, 20, 10), 5.0, col.darkened(0.2))
	if style == &"overalls":
		_shaded_rect(ci, body, 7.0, top.color2)
		_shaded_rect(ci, Rect2(-9, -34, 18, 16), 4.0, col)
		ci.draw_line(Vector2(-8, -42), Vector2(-7, -33), col, 3.0)
		ci.draw_line(Vector2(8, -42), Vector2(7, -33), col, 3.0)
		ci.draw_circle(Vector2(-6.5, -33), 1.4, Color(0.9, 0.85, 0.6))
		ci.draw_circle(Vector2(6.5, -33), 1.4, Color(0.9, 0.85, 0.6))
		return
	if style == &"vest":
		_shaded_rect(ci, body, 7.0, tint)
		_shaded_rect(ci, Rect2(-12, -40, 24, 22), 6.0, col)
		ci.draw_rect(Rect2(-12, -29, 24, 2.5), top.color2)
		ci.draw_rect(Rect2(-12, -23, 24, 2.5), top.color2)
		ci.draw_rect(Rect2(-2, -40, 4, 22), tint)
		return
	_shaded_rect(ci, body, 7.0, col)
	match style:
		&"stripes":
			for y: float in [-37.0, -31.0, -25.0]:
				ci.draw_rect(Rect2(-12, y, 24, 2.6), Color(top.color2, 0.9))
		&"suit":
			ci.draw_colored_polygon(PackedVector2Array([Vector2(-5, -42), Vector2(5, -42), Vector2(0, -30)]), top.color2)
			ci.draw_line(Vector2(0, -38), Vector2(0, -27), Color(0.75, 0.15, 0.2), 2.5)
			ci.draw_line(Vector2(-5, -42), Vector2(-1, -24), col.lightened(0.2), 1.0)
			ci.draw_line(Vector2(5, -42), Vector2(1, -24), col.lightened(0.2), 1.0)
		&"hoodie":
			_rounded(ci, Rect2(-8, -28, 16, 7), 3.0, col.darkened(0.15))
			ci.draw_line(Vector2(-3, -42), Vector2(-3, -35), Color(1, 1, 1, 0.6), 1.2)
			ci.draw_line(Vector2(3, -42), Vector2(3, -35), Color(1, 1, 1, 0.6), 1.2)
		&"tee":
			ci.draw_arc(Vector2(0, -42), 4.5, 0.2, PI - 0.2, 8, col.darkened(0.3), 1.5)


static func _arm(ci: CanvasItem, top: CosmeticData, tint: Color, f: float, carrying: bool, sw: float) -> void:
	var col: Color = _cloth(top, tint, tint)
	if top != null and (top.style == &"overalls" or top.style == &"vest"):
		col = top.color2 if top.style == &"overalls" else tint
	col = col.darkened(0.12)
	var shoulder := Vector2(2.0 * f, -38)
	var hand: Vector2 = Vector2(10.0 * f, -33) if carrying else Vector2(4.0 * f - sw * 0.5, -22)
	ci.draw_line(shoulder, hand, col, 6.0)
	ci.draw_circle(hand, 3.2, SKIN.darkened(0.05))


static func _head(ci: CanvasItem, f: float) -> void:
	var c := Vector2(0, -51)
	ci.draw_circle(c, 12.0, SKIN.darkened(SHADE * 0.6))
	# Lit front-left part of the face, like a sphere.
	ci.draw_circle(c + Vector2(-1.5, -1.5), 10.5, SKIN)
	ci.draw_circle(c + Vector2(-4, -4), 3.5, SKIN.lightened(LIGHT))
	# Ear on the back side, eye and a cheek on the face side.
	ci.draw_circle(c + Vector2(-8.5 * f, 1), 2.6, SKIN.darkened(0.12))
	ci.draw_circle(c + Vector2(5.5 * f, 0), 1.9, Color(0.1, 0.08, 0.12))
	ci.draw_circle(c + Vector2(7.0 * f, 4), 2.2, Color(0.95, 0.55, 0.5, 0.45))
	ci.draw_line(c + Vector2(3.5 * f, 6.5), c + Vector2(7.0 * f, 6), Color(0.45, 0.25, 0.2), 1.2)


static func _glasses(ci: CanvasItem, g: CosmeticData, f: float) -> void:
	if g == null or g.style == &"none":
		return
	var eye := Vector2(5.5 * f, -51)
	var back := Vector2(-1.5 * f, -51)
	match g.style:
		&"round":
			ci.draw_arc(eye, 3.6, 0.0, TAU, 14, g.color, 1.4)
			ci.draw_circle(eye, 3.0, Color(g.color2, 0.3))
			ci.draw_line(eye - Vector2(3.6 * f, 0), back, g.color, 1.2)
		&"shades":
			_rounded(ci, Rect2(eye.x - 4.5, eye.y - 2.5, 9, 5), 2.0, g.color)
			ci.draw_line(eye + Vector2(-4.5 * f, -1), back + Vector2(-5 * f, -1), g.color, 1.5)
			ci.draw_line(eye + Vector2(-2, -1.5), eye + Vector2(0, -1.5), Color(1, 1, 1, 0.5), 1.0)
		&"ski":
			ci.draw_line(Vector2(-12, -53), Vector2(12, -53), g.color, 4.0)
			_rounded(ci, Rect2(eye.x - 5.5, eye.y - 4, 11, 7), 3.0, g.color2)
			ci.draw_line(eye + Vector2(-3, -2), eye + Vector2(1, -2), Color(1, 1, 1, 0.6), 1.2)
		&"monocle":
			ci.draw_arc(eye, 3.8, 0.0, TAU, 14, g.color, 1.6)
			ci.draw_circle(eye, 3.2, Color(g.color2, 0.3))
			ci.draw_line(eye + Vector2(0, 3.8), Vector2(eye.x - 2 * f, -38), Color(g.color, 0.8), 0.8)
		&"heart":
			for dx: float in [-1.6, 1.6]:
				ci.draw_circle(eye + Vector2(dx, -1), 2.2, g.color)
			ci.draw_colored_polygon(PackedVector2Array([eye + Vector2(-3.8, -0.4), eye + Vector2(3.8, -0.4), eye + Vector2(0, 3.8)]), g.color)
			ci.draw_line(eye + Vector2(-3.8 * f, -1), back, g.color2, 1.2)


static func _hat(ci: CanvasItem, h: CosmeticData, tint: Color, f: float) -> void:
	var col: Color = _cloth(h, tint, tint)
	var style: StringName = h.style if h != null else &"cap"
	var top := Vector2(0, -62)
	match style:
		&"cap":
			_dome(ci, top + Vector2(0, 3), 12.5, 8.0, col)
			_rounded(ci, Rect2(3.0 if f > 0 else -17.0, -56, 14, 4), 2.0, col.darkened(0.25))
		&"beanie":
			_dome(ci, top + Vector2(0, 4), 12.5, 11.0, col)
			_rounded(ci, Rect2(-12.5, -58, 25, 5), 2.0, col.darkened(0.2))
			ci.draw_circle(top + Vector2(0, -7), 4.0, h.color2 if h != null else Color.WHITE)
		&"hardhat":
			_dome(ci, top + Vector2(0, 4), 13.0, 10.0, col)
			_rounded(ci, Rect2(-16, -58, 32, 3.5), 1.5, col.darkened(0.15))
			ci.draw_line(top + Vector2(0, -6), top + Vector2(0, 3), col.lightened(0.25), 2.0)
		&"cowboy":
			ci.draw_colored_polygon(PackedVector2Array([Vector2(-22, -57), Vector2(22, -57), Vector2(17, -60), Vector2(-17, -60)]), col.darkened(0.15))
			_rounded(ci, Rect2(-9, -72, 18, 14), 4.0, col)
			ci.draw_rect(Rect2(-9, -62, 18, 2.5), h.color2)
		&"tophat":
			_rounded(ci, Rect2(-15, -60, 30, 3.5), 1.5, col)
			_shaded_rect(ci, Rect2(-9, -80, 18, 21), 2.0, col)
			ci.draw_rect(Rect2(-9, -64, 18, 3), h.color2)
		&"bucket":
			ci.draw_colored_polygon(PackedVector2Array([Vector2(-17, -55), Vector2(17, -55), Vector2(10, -69), Vector2(-10, -69)]), col)
			ci.draw_line(Vector2(-17, -55), Vector2(17, -55), h.color2, 2.0)


# --- shapes ----------------------------------------------------------------


## A rounded rect with a lit left edge and a shaded right edge.
static func _shaded_rect(ci: CanvasItem, r: Rect2, radius: float, c: Color) -> void:
	_rounded(ci, r, radius, c.darkened(SHADE))
	_rounded(ci, Rect2(r.position, Vector2(r.size.x * 0.72, r.size.y)), radius, c)
	ci.draw_rect(Rect2(r.position + Vector2(2, 3), Vector2(2.5, r.size.y - 6)), Color(1, 1, 1, LIGHT))


static func _dome(ci: CanvasItem, base: Vector2, half_w: float, height: float, c: Color) -> void:
	var pts := PackedVector2Array()
	for i: int in 13:
		var a: float = PI + PI * i / 12.0
		pts.append(base + Vector2(cos(a) * half_w, sin(a) * height))
	ci.draw_colored_polygon(pts, c)
	ci.draw_circle(base + Vector2(-half_w * 0.35, -height * 0.55), height * 0.28, Color(1, 1, 1, LIGHT))


static func _rounded(ci: CanvasItem, r: Rect2, radius: float, c: Color) -> void:
	var rad: float = minf(radius, minf(r.size.x, r.size.y) * 0.5)
	var pts := PackedVector2Array()
	var corners: Array[Vector2] = [
		r.position + Vector2(r.size.x - rad, rad), r.position + Vector2(r.size.x - rad, r.size.y - rad),
		r.position + Vector2(rad, r.size.y - rad), r.position + Vector2(rad, rad)]
	for k: int in 4:
		for i: int in 4:
			var a: float = -PI * 0.5 + (k + i / 3.0) * PI * 0.5
			pts.append(corners[k] + Vector2(cos(a), sin(a)) * rad)
	ci.draw_colored_polygon(pts, c)
