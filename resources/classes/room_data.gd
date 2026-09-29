class_name RoomData
extends Resource
## One room of a house layout: a span of a storey in one depth lane. The
## diorama dresses it (wallpaper, floor, lamp, window, props); the fog of war
## lights it while someone is inside.

## Russian message id, shown as a sign on the wall.
@export var name: String = ""
@export var lane: int = 0
@export var storey: int = 0
@export var x0: float = 0.0
@export var x1: float = 400.0
@export_group("Look")
## Wallpaper pattern: &"plain", &"stripes", &"damask", &"checks", &"tiles", &"wood".
@export var wallpaper: StringName = &"stripes"
@export var wall_color: Color = Color(0.45, 0.52, 0.42)
@export var accent: Color = Color(0.36, 0.42, 0.33)
## Floor: &"planks", &"worn", &"tiles".
@export var floor_style: StringName = &"planks"
## Lamp light color; alpha 0 = no lamp.
@export var lamp: Color = Color(1.0, 0.78, 0.5, 1.0)
## A window in the back wall (moonlight) at this share of the width (<0 none).
@export var window_at: float = -1.0
## Decor models (not haulable): "model_name@x" with x in house pixels from x0,
## optionally "@x@scale". Models live in assets/models/furniture.
@export var props: PackedStringArray = PackedStringArray()


func rect(floor_y: float, height: float) -> Rect2:
	return Rect2(x0, floor_y - height, x1 - x0, height)
