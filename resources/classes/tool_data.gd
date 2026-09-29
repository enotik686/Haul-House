class_name ToolData
extends Resource
## A tool a mover brings into the house. Every tool has an upside and a price in
## noise or speed. Multipliers are 1.0 = no change.

@export var id: StringName = &""
@export var display_name: String = ""
@export var description: String = ""
@export var icon: Texture2D
@export var shop_price: int = 100

@export_group("Effects")
@export var speed_mul: float = 1.0
@export var step_noise_mul: float = 1.0
@export var drag_noise_mul: float = 1.0
@export var light_radius_mul: float = 1.0
@export var grip_break_mul: float = 1.0
## Speed multiplier on stairs (a cart does not climb well).
@export var stairs_speed_mul: float = 1.0
## Radio: your voice reaches every player in the house, walls or not...
@export var voice_everywhere: bool = false
## ...but the monster hears it more (x MonsterData.voice_noise_per_sec, and a
## minimum for monsters that normally ignore voice).
@export var voice_noise_mul: float = 1.0
@export var voice_noise_min_per_sec: float = 0.0
