class_name EmoteWheel
extends Control
## The emote wheel: shown while the emote key is held, six slices around the
## screen centre; the mouse direction (or the right stick) picks one, letting
## go of the key shows it (House reads `selected`). Drawn in code.

var names: PackedStringArray = PackedStringArray()
## The slice pointed at, -1 = none (the middle: cancel).
var selected: int = -1

const RADIUS: float = 170.0
const INNER: float = 55.0


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


func open() -> void:
	selected = -1
	visible = true


func _process(_delta: float) -> void:
	if not visible or names.is_empty():
		return
	var centre: Vector2 = size * 0.5
	var dir: Vector2 = get_local_mouse_position() - centre
	var stick := Vector2(Input.get_joy_axis(0, JOY_AXIS_RIGHT_X), Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y))
	if stick.length() > 0.5:
		dir = stick * RADIUS
	if dir.length() < INNER:
		selected = -1
	else:
		# Slice 0 straight up, clockwise.
		var a: float = fposmod(atan2(dir.x, -dir.y), TAU)
		selected = int(roundf(a / (TAU / names.size()))) % names.size()
	queue_redraw()


func _draw() -> void:
	var n: int = names.size()
	if n == 0:
		return
	var centre: Vector2 = size * 0.5
	draw_circle(centre, RADIUS + 8.0, Color(0.02, 0.03, 0.08, 0.72))
	draw_circle(centre, INNER, Color(0.1, 0.12, 0.2, 0.9))
	var font: Font = get_theme_default_font()
	for i: int in n:
		var a: float = TAU * i / n
		var dir := Vector2(sin(a), -cos(a))
		if i == selected:
			draw_circle(centre + dir * (RADIUS * 0.66), 52.0, Color(1.0, 0.71, 0.27, 0.35))
		var text: String = tr(names[i])
		var w: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
		draw_string(font, centre + dir * (RADIUS * 0.66) + Vector2(-w * 0.5, 6.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 18,
			Color(1.0, 0.85, 0.5) if i == selected else Color(0.93, 0.95, 0.97))
	var hint: String = tr("отпусти T")
	var hw: float = font.get_string_size(hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
	draw_string(font, centre + Vector2(-hw * 0.5, 5.0), hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.6, 0.65, 0.78))
