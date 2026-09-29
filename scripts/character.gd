class_name Character
extends Node2D
## View of one mover: follows a MoverState from CarrySim and draws a
## the figure in its outfit (CharacterArt), name, pace pips, talk arcs, bubble.
## No gameplay logic here.

var mover: MoverState
var color: Color = Color(0.31, 0.63, 1.0)
var display_name: String = ""
## Speech bubble text (already translated), empty = none.
var bubble: String = ""
## 0..1 how loud this player is talking right now (drawn as sound arcs).
var talking: float = 0.0
## What this mover wears, by slot (see Outfit, CharacterArt).
var outfit: Dictionary[StringName, CosmeticData] = {}

var _walk_phase: float = 0.0


func setup(p_mover: MoverState, p_color: Color, p_name: String) -> void:
	mover = p_mover
	color = p_color
	display_name = p_name
	position = mover.pos


func _process(delta: float) -> void:
	if mover == null:
		return
	visible = mover.present
	position = mover.pos
	_walk_phase += absf(mover.vel.x) * delta * 0.06
	queue_redraw()


func _draw() -> void:
	if mover == null:
		return
	var f: float = float(mover.face)
	var moving: float = minf(1.0, absf(mover.vel.x) / 60.0)
	_ellipse(Vector2(0, 1), Vector2(15, 4), Color(0, 0, 0, 0.3))
	# A stunned mover lies tipped over.
	draw_set_transform(Vector2.ZERO, f * 1.25 if mover.stun > 0.0 else 0.0)
	CharacterArt.draw(self, outfit, {
		"face": f, "walk": _walk_phase, "moving": moving, "tint": color,
		"carrying": mover.item != null, "strain": (1.0 - mover.speed_mul) if mover.item != null else 0.0,
	})
	draw_set_transform(Vector2.ZERO, 0.0)
	if not display_name.is_empty():
		var font: Font = ThemeDB.fallback_font
		draw_string(font, Vector2(-40, -70), display_name, HORIZONTAL_ALIGNMENT_CENTER, 80, 12, Color(1, 1, 1, 0.8))
	if mover.item != null and mover.item.data.grips == 2:
		# Pace pips while carrying together: partners compare them to walk in step.
		var pips: int = Hud.pace_pips(mover.pace)
		for i: int in Hud.PACE_PIPS:
			var lit: bool = i < pips
			draw_rect(Rect2(-16 + i * 4, -88, 3, 6), Color(1.0, 0.71, 0.27, 0.95) if lit else Color(1, 1, 1, 0.18))
	if talking > 0.05:
		# Sound arcs next to the head: someone is talking (and you can hear them).
		var c := Color(1, 1, 1, clampf(talking, 0.2, 0.9))
		for i: int in 3:
			var r: float = 6.0 + i * 5.0
			draw_arc(Vector2(14.0 * face_sign(), -50), r, -0.7, 0.7, 8, c, 1.5)
	if not bubble.is_empty():
		var font: Font = ThemeDB.fallback_font
		var w: float = font.get_string_size(bubble, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x + 14.0
		draw_rect(Rect2(-w * 0.5, -104, w, 22), Color(0.035, 0.05, 0.11, 0.88))
		draw_string(font, Vector2(-w * 0.5, -88), bubble, HORIZONTAL_ALIGNMENT_CENTER, w, 13, Color(1, 1, 1))


func face_sign() -> float:
	return float(mover.face) if mover != null else 1.0


func _ellipse(center: Vector2, radius: Vector2, c: Color) -> void:
	var pts := PackedVector2Array()
	for i: int in 16:
		var a: float = TAU * i / 16.0
		pts.append(center + Vector2(cos(a) * radius.x, sin(a) * radius.y))
	draw_colored_polygon(pts, c)


## Dresses the figure from an outfit (slot -> cosmetic id).
func set_outfit(ids: Dictionary[StringName, StringName]) -> void:
	outfit = Outfit.pieces(ids, GameManager.catalog)
