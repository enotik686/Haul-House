class_name VuMeter
extends Control
## The noise scale as an old VU meter: a cream dial with ticks 0-100, a red
## zone from `red_from`, and a needle that eases to the value, jumps a little
## past it on a sudden peak and trembles in the red. Drawn in code.

## 0..100.
var value: float = 0.0:
	set(v):
		if v - value > 6.0:
			_kick = minf(8.0, v - value) * 0.5
		value = clampf(v, 0.0, 100.0)
var red_from: float = 80.0
## Needle and label colour when the house is awake.
var alarm: bool = false

const SWEEP: float = deg_to_rad(55.0)
const DIAL := Color(0.93, 0.88, 0.74)
const INK := Color(0.16, 0.13, 0.12)
const RED := Color(0.85, 0.2, 0.16)

var _shown: float = 0.0
var _kick: float = 0.0
var _t: float = 0.0


func _init() -> void:
	custom_minimum_size = Vector2(230, 84)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	_t += delta
	_shown = lerpf(_shown, value + _kick, minf(1.0, delta * 9.0))
	_kick = move_toward(_kick, 0.0, delta * 20.0)
	queue_redraw()


func _draw() -> void:
	var w: float = size.x
	var h: float = size.y
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.12, 0.09, 0.07))
	draw_rect(Rect2(Vector2(4, 4), size - Vector2(8, 8)), DIAL)
	var pivot := Vector2(w * 0.5, h * 1.25)
	var radius: float = h * 1.02
	# Scale: ticks every 10, the red zone as a thick arc.
	draw_arc(pivot, radius - 6.0, _angle(red_from) - PI * 0.5, _angle(100.0) - PI * 0.5, 16, RED, 6.0)
	for v: int in range(0, 101, 10):
		var a: float = _angle(float(v)) - PI * 0.5
		var dir := Vector2(cos(a), sin(a))
		var long: bool = v % 50 == 0
		draw_line(pivot + dir * (radius - (16.0 if long else 11.0)), pivot + dir * (radius - 3.0), RED if v >= red_from else INK, 2.0)
	var font: Font = get_theme_default_font()
	draw_string(font, Vector2(10, h - 10), "0", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, INK)
	draw_string(font, Vector2(w - 30, h - 10), "100", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, RED)
	draw_string(font, Vector2(w * 0.5 - 14, h - 10), "VU", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, INK)
	# The needle (trembling in the red).
	var shown: float = _shown + (sin(_t * 47.0) * 1.5 if _shown > red_from else 0.0)
	var na: float = _angle(shown) - PI * 0.5
	var tip: Vector2 = pivot + Vector2(cos(na), sin(na)) * (radius - 2.0)
	var base: Vector2 = pivot + Vector2(cos(na), sin(na)) * (h * 0.45)
	draw_line(base, tip, RED if alarm else INK, 2.5, true)
	draw_rect(Rect2(Vector2(4, h - 6), Vector2(w - 8, 2)), Color(0.12, 0.09, 0.07))


func _angle(v: float) -> float:
	return lerpf(-SWEEP, SWEEP, clampf(v / 100.0, 0.0, 1.0))
