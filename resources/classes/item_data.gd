class_name ItemData
extends Resource
## One furniture type. A new item = a new .tres of this class, no new code.
## Units follow the browser prototype: pixels and seconds.

## Stable id used in saves and results ("box", "sofa", ...).
@export var id: StringName = &""
## Russian message id, shown through tr().
@export var display_name: String = ""
## Its handling rule, taught at the object before anyone lifts it (Russian
## message id; shown under the grab hint). Empty = an ordinary thing.
@export var rule_text: String = ""
@export var texture: Texture2D
## Placeholder fill until the art pass.
@export var color: Color = Color(0.72, 0.54, 0.33)
## 3D look: a model in assets/models/furniture (file name without .glb), fitted
## to length x height; empty = built by Item3D from `id` or a plain box.
@export var model: String = ""
## Turn the model around y (degrees) before fitting, e.g. a bed shown side on.
@export var model_turn: float = 0.0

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

@export_group("Special")
## Noise per second while tilted past tilt_threshold radians (spills, rattles). 0 = none.
@export var tilt_noise_per_sec: float = 0.0
@export var tilt_threshold: float = 0.35
## Jingles when its holder runs faster than jingle_speed (px/s): this much
## noise per second (a jewel box). 0 = never.
@export var jingle_noise_per_sec: float = 0.0
@export var jingle_speed: float = 110.0
## Integrity lost per second while tilted that far (water sloshing out).
@export var tilt_damage_per_sec: float = 0.0
## Makes a sound on its own every chime_interval_min..max seconds while in the
## house (a striking clock). chime_noise 0 = never.
@export var chime_noise: float = 0.0
@export var chime_interval_min: float = 25.0
@export var chime_interval_max: float = 45.0
## The chime's noise kind (monsters weigh kinds) and its toast ("%s" = name;
## empty = no toast): a clock strikes, a doll whispers, a cat meows.
@export var chime_kind: StringName = &"chime"
@export var chime_toast: String = "%s пробили!"
## Fixed in place (a chandelier): grabbing starts unhooking it, which takes
## this long with the mover staying close, making unhook_noise_per_sec.
@export var unhook_time: float = 0.0
@export var unhook_noise_per_sec: float = 4.0
## While carried, every noise its holder makes is this much louder (a cursed doll).
@export var carried_noise_mul: float = 1.0
## Runs away from a mover closer than flee_radius at flee_speed (a cat).
@export var flee_speed: float = 0.0
@export var flee_radius: float = 170.0
## A bonus: its money counts, but not for the stars or "everything delivered".
@export var bonus: bool = false
## A rarity for the garage trophy shelf (Catalog.rarities): delivered, it goes
## into SaveData.collection.
@export var collectible: bool = false

## Soft: things (and people) landing on it while it lies on the floor land
## softly (a mattress under a window).
@export var cushion: bool = false

@export_group("Breakage")
## What flies off when it is hit (view only): &"splinters", &"shards", &"fluff",
## &"water", &"sparks" or &"paper"; see Fx3D.debris.
@export var debris: StringName = &"splinters"
@export var debris_color: Color = Color(0.55, 0.38, 0.22)

@export_group("Value")
@export var price: int = 80
## Damage multiplier on impacts: 1.0 normal, >1 fragile, <1 soft.
@export var fragility: float = 1.0


## Ideal hand spacing for a 2-grip item; tension is measured against it.
func ideal_grip_spacing(balance: GameBalance) -> float:
	return length * balance.grip_spacing_ratio


func delivered_value(integrity: float) -> int:
	return roundi(price * clampf(integrity, 0.0, 100.0) / 100.0)
