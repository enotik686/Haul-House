class_name StairData
extends Resource
## A staircase from storey `storey` up to the next one, inside one lane:
## foot at x_bottom on the lower floor, top at x_top on the upper floor.

@export var lane: int = 0
@export var storey: int = 0
@export var x_bottom: float = 0.0
@export var x_top: float = 300.0
