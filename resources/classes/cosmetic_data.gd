class_name CosmeticData
extends Resource
## A look for the crew. No effect on play: just so friends are recognizable
## in clips and proud of their company.

@export var id: StringName = &""
## Russian message id.
@export var display_name: String = ""
## What it changes: &"cap" (cap color).
@export var kind: StringName = &"cap"
@export var color: Color = Color.WHITE
@export var price: int = 150
