class_name ToolData
extends Resource
## A purchasable tool. Every tool has an upside and a price in noise or speed.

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
