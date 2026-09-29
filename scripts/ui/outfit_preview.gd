class_name OutfitPreview
extends Control
## The garage mirror: a mover in its outfit, drawn big (CharacterArt), slowly
## walking in place and turning around now and then.

var pieces: Dictionary[StringName, CosmeticData] = {}
var tint: Color = Color(0.31, 0.63, 1.0)
var _t: float = 0.0


func _init() -> void:
	custom_minimum_size = Vector2(170, 190)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()


func _draw() -> void:
	var s: float = 2.4
	var foot := Vector2(size.x * 0.5, size.y - 14.0)
	draw_circle(foot + Vector2(0, 2), 30.0, Color(0, 0, 0, 0.18))
	draw_set_transform(foot, 0.0, Vector2(s, s))
	var face: float = 1.0 if fmod(_t, 6.0) < 3.0 else -1.0
	CharacterArt.draw(self, pieces, {"face": face, "walk": _t * 3.0, "moving": 0.6, "tint": tint})
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
