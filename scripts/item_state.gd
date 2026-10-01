class_name ItemState
extends RefCounted
## One furniture piece inside CarrySim. The item is a rigid bar of
## `data.length`; `base` is the bottom-center point while it lies free,
## `center` and `angle` are its pose for drawing and grip math.

var id: int = 0
var data: ItemData
var base: Vector2 = Vector2.ZERO
var vel: Vector2 = Vector2.ZERO
var grounded: bool = true
var angle: float = 0.0
var center: Vector2 = Vector2.ZERO
## Mover id holding each grip, -1 = free. 1-grip items use only holders[0].
var holders: Array[int] = [-1, -1]
## The dragged end of a 2-grip item held by one mover.
var free_end: Vector2 = Vector2.ZERO
var free_end_vy: float = 0.0
var integrity: float = 100.0
var delivered: bool = false
## Depth lane it lies or is carried in (see WalkSurfaces).
var lane: int = 0
## How far into the row (MoverState.depth): the holders' average while carried.
var depth: float = 0.0
## 0..1, how hard the two holders are pulling apart.
var tension: float = 0.0
## True while one holder drags the free end along the floor.
var dragging: bool = false
var scrape_timer: float = 0.0
## Seconds until the next chime (items with ItemData.chime_noise).
var chime_timer: float = 0.0
## Mover who last held it: gets the blame for its falls.
var last_holder: int = -1
## Going down a rope from a throw window (see CarrySim.release).
var roped: bool = false
## Unhooking a fixed item (ItemData.unhook_time): seconds left (starts at the
## unhook time) and who is doing it (-1 = nobody).
var attached: float = 0.0
var unhooker: int = -1
## Where it stood at the start (the Maid carries things back there).
var home: Vector2 = Vector2.ZERO
var home_lane: int = 0
## False loot (a house event, FalseLoot): a fake that shrieks when grabbed.
## Hidden as "delivered" while not in play; never counts as cargo.
var decoy: bool = false
## On a flight of stairs (held: a holder is on one; free: lies on one). The
## view puts it on the flight's depth only then (Diorama.walk_z).
var on_stairs: bool = false


func holder_count() -> int:
	var n: int = 0
	for h: int in holders:
		if h >= 0:
			n += 1
	return n


func is_held() -> bool:
	return holder_count() > 0


## Unit vector pointing "up" out of the item's top for a given tilt.
static func up_vec(a: float) -> Vector2:
	return Vector2(sin(a), -cos(a))
