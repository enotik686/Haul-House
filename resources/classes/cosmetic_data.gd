class_name CosmeticData
extends Resource
## One piece of an outfit. No effect on play: just so friends are recognizable
## in clips and proud of their company. An outfit is one piece per slot.

const SLOTS: Array[StringName] = [&"hat", &"glasses", &"top", &"bottom", &"look"]

@export var id: StringName = &""
## Russian message id.
@export var display_name: String = ""
## Slot: &"hat", &"glasses", &"top", &"bottom" or &"look" (which figure:
## face and hair; style = the Kenney Mini Characters model, e.g. "male-a").
@export var kind: StringName = &"hat"
## Shape built by Character3D (e.g. cap, beanie, shades, hoodie, kilt).
@export var style: StringName = &"cap"
@export var color: Color = Color.WHITE
## Detail color (stripes, lenses, trim).
@export var color2: Color = Color(0.1, 0.1, 0.12)
## Drawn in the player's seat color instead of `color` (the starter tee), so
## players stay easy to tell apart.
@export var player_tint: bool = false
## 0 = everyone has it from the start.
@export var price: int = 150
## Crew rank (Journal.RANKS index) that opens the piece in the shop.
@export var min_rank: int = 0
