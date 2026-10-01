class_name GarageLayout
extends RefCounted
## The company garage as a place (pure): one long room the crew walks around
## between shifts (the same walk as in a house: CarrySim over WalkSurfaces),
## with zones along the back wall. Walk up to one (towards the wall, W) and
## press E: the exit, the mirror (wardrobe), the job board, the phone (reviews,
## the crew), the trophy shelf (journal, collection), the workbench (gear) and
## the van (its upgrades and "На смену"). Coordinates are house pixels.

const WIDTH: float = 1900.0
## How close (px along the row) to a zone's middle you must stand.
const ZONE_HALF: float = 100.0
## How far in (MoverState.depth) you must walk towards the wall.
const ZONE_DEPTH: float = 0.3

## id, x of the middle, title (a Russian message id), what E does there.
const ZONES: Array[Dictionary] = [
	{"id": &"exit", "x": 90.0, "title": "Выход", "hint": "в меню"},
	{"id": &"mirror", "x": 300.0, "title": "Зеркало", "hint": "переодеться"},
	{"id": &"board", "x": 560.0, "title": "Доска заказов", "hint": "дом, ночь и заказ"},
	{"id": &"phone", "x": 800.0, "title": "Телефон", "hint": "отзывы и бригада"},
	{"id": &"trophies", "x": 1040.0, "title": "Полка трофеев", "hint": "журнал и коллекция"},
	{"id": &"bench", "x": 1290.0, "title": "Верстак", "hint": "снаряжение"},
	{"id": &"van", "x": 1660.0, "title": "Фургон", "hint": "на смену"},
]
## The van stands here (x span, px) in the back half of the room: a block.
const VAN_X0: float = 1500.0
const VAN_X1: float = 1830.0
const VAN_DEPTH: float = 0.55
## The van zone is in front of it and wider.
const VAN_HALF: float = 170.0


static func surfaces() -> WalkSurfaces:
	var s := WalkSurfaces.new()
	s.add_floor(Vector2(0.0, 0.0), Vector2(WIDTH, 0.0))
	s.add_wall(0.0, -400.0, 0.0)
	s.add_wall(WIDTH, -400.0, 0.0)
	s.add_block(VAN_X0, VAN_X1, VAN_DEPTH, 2.0, 0.0, 0, 400.0)
	return s


## The zone a mover stands at (its id), or &"" for none.
static func zone_at(feet: Vector2, depth: float) -> StringName:
	for z: Dictionary in ZONES:
		var van: bool = z["id"] == &"van"
		var half: float = VAN_HALF if van else ZONE_HALF
		if absf(feet.x - float(z["x"])) <= half and (van or depth >= ZONE_DEPTH):
			return z["id"]
	return &""


static func zone(id: StringName) -> Dictionary:
	for z: Dictionary in ZONES:
		if z["id"] == id:
			return z
	return {}


## Where the i-th mover appears (by the door, side by side).
static func spawn(i: int) -> Vector2:
	return Vector2(420.0 + i * 70.0, 0.0)
