class_name RackView
extends Node2D
## View of the van's gear rack (ToolRack): a wooden stand with one hook per
## tool; a taken tool leaves an empty hook. Placeholder art. No logic here.

const HOOK_Y: float = -58.0
const TAG_SIZE := Vector2(26, 30)

var rack: ToolRack


func setup(p_rack: ToolRack) -> void:
	rack = p_rack


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	if rack == null or rack.spots.is_empty():
		return
	var first: Vector2 = rack.spots[0]
	var last: Vector2 = rack.spots[rack.spots.size() - 1]
	var wood := Color(0.42, 0.29, 0.2)
	# Two legs and a bar.
	draw_rect(Rect2(first.x - 24, HOOK_Y - 12 + first.y, 6, -HOOK_Y + 12), wood)
	draw_rect(Rect2(last.x + 18, HOOK_Y - 12 + first.y, 6, -HOOK_Y + 12), wood)
	draw_rect(Rect2(first.x - 24, HOOK_Y - 14 + first.y, last.x - first.x + 48, 6), wood.lightened(0.1))
	var font: Font = ThemeDB.fallback_font
	for i: int in rack.spots.size():
		var p: Vector2 = rack.spots[i] + Vector2(0, HOOK_Y)
		draw_line(p + Vector2(0, -8), p + Vector2(0, -2), Color(0.7, 0.72, 0.78), 2.0)
		if rack.holders[i] >= 0:
			continue
		var t: ToolData = rack.tools[i]
		var r := Rect2(p + Vector2(-TAG_SIZE.x * 0.5, 0), TAG_SIZE)
		draw_rect(r, t.color.darkened(0.35))
		draw_rect(r.grow(-3), t.color)
		var letter: String = tr(t.display_name).substr(0, 1)
		draw_string(font, r.position + Vector2(0, 21), letter, HORIZONTAL_ALIGNMENT_CENTER, TAG_SIZE.x, 16, Color(0.07, 0.08, 0.12))
