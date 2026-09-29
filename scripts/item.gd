class_name Item
extends Node2D
## View of one furniture piece: follows an ItemState from CarrySim and draws a
## placeholder shape from ItemData (size, color). Generic for every item, so a
## new item needs only a new .tres. No gameplay logic here.

## Tension above this makes the item visibly shake.
const SHAKE_FROM: float = 0.35

var state: ItemState

var _time: float = 0.0


func setup(p_state: ItemState) -> void:
	state = p_state
	_sync()


func _process(delta: float) -> void:
	if state == null:
		return
	_time += delta
	_sync()
	queue_redraw()


func _sync() -> void:
	visible = not state.delivered
	position = state.center
	rotation = state.angle
	if state.tension > SHAKE_FROM:
		position.x += sin(_time * 60.0) * 1.3 * state.tension


func _draw() -> void:
	if state == null:
		return
	var d: ItemData = state.data
	var w: float = d.length
	var h: float = d.height
	var body := Rect2(-w * 0.5, -h * 0.5, w, h)
	# Soft shadow, body, lighter top band, feet
	draw_rect(Rect2(body.position + Vector2(0, 3), body.size), Color(0, 0, 0, 0.35))
	draw_rect(body, d.color)
	draw_rect(Rect2(-w * 0.5, -h * 0.5, w, minf(8.0, h * 0.2)), d.color.lightened(0.2))
	draw_rect(body, d.color.darkened(0.45), false, 2.0)
	if d.grips == 2:
		draw_rect(Rect2(-w * 0.5 + 6, h * 0.5 - 1, 7, 5), d.color.darkened(0.6))
		draw_rect(Rect2(w * 0.5 - 13, h * 0.5 - 1, 7, 5), d.color.darkened(0.6))
	# Cracks show lost integrity
	var crack := Color(1, 1, 1, 0.6)
	if state.integrity < 75.0:
		draw_polyline(PackedVector2Array([Vector2(-w * 0.2, -h * 0.4), Vector2(-w * 0.12, -h * 0.05), Vector2(-w * 0.24, h * 0.2)]), crack, 1.5)
	if state.integrity < 45.0:
		draw_polyline(PackedVector2Array([Vector2(w * 0.25, -h * 0.3), Vector2(w * 0.16, 0), Vector2(w * 0.3, h * 0.3)]), crack, 1.5)
