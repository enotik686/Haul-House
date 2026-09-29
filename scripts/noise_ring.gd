class_name NoiseRing
extends Node2D
## Expanding ring where a loud sound happened, so players see who gave the
## team away. Bigger sounds make bigger rings. Frees itself.

const LIFE: float = 1.1
const COLOR := Color(1.0, 0.71, 0.27)

var power: float = 10.0
var _t: float = 0.0


func _process(delta: float) -> void:
	_t += delta
	if _t >= LIFE:
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	var k: float = _t / LIFE
	var r: float = 20.0 + k * (60.0 + power * 5.0)
	var pts := PackedVector2Array()
	for i: int in 33:
		var a: float = TAU * i / 32.0
		pts.append(Vector2(cos(a) * r, sin(a) * r * 0.55))
	draw_polyline(pts, Color(COLOR, 0.7 * (1.0 - k)), 3.0 * (1.0 - k) + 1.0)
