class_name ItemData
extends Resource
## One furniture type. A new item = a new .tres of this class, no new code.
## Units follow the browser prototype: pixels and seconds.

## Stable id used in saves and results ("box", "sofa", ...).
@export var id: StringName = &""
## Russian message id, shown through tr().
@export var display_name: String = ""
@export var texture: Texture2D
## Placeholder fill until the art pass.
@export var color: Color = Color(0.72, 0.54, 0.33)

@export_group("Shape")
## Length of the rigid bar along the grip axis, px.
@export var length: float = 44.0
@export var height: float = 36.0
## 1 = one mover carries it, 2 = one end per mover.
@export_range(1, 2) var grips: int = 1

@export_group("Carry")
## Multiplier on GameBalance.base_walk_speed while this item is held.
@export_range(0.1, 1.0) var speed_factor: float = 1.0
## Continuous noise per second of walking with the item (x stairs multiplier on stairs).
@export var carry_noise_per_sec: float = 0.8

@export_group("Value")
@export var price: int = 80
## Damage multiplier on impacts: 1.0 normal, >1 fragile, <1 soft.
@export var fragility: float = 1.0


## Ideal hand spacing for a 2-grip item; tension is measured against it.
func ideal_grip_spacing(balance: GameBalance) -> float:
	return length * balance.grip_spacing_ratio


func delivered_value(integrity: float) -> int:
	return roundi(price * clampf(integrity, 0.0, 100.0) / 100.0)
