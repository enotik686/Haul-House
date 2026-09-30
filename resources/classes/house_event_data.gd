class_name HouseEventData
extends Resource
## One escalation of a house (Phase 15A.3): "the house fights back". Every
## event is telegraphed (a warning with sound and flicker) and has a
## countermeasure. The first kind is the power outage: the lights flicker,
## the fuses blow, the rooms go dark and movers without a flashlight walk
## slower until someone holds E at the fuse box. Parameters only; the logic
## lives in PowerGrid (scripts/power_grid.gd).

@export var id: StringName = &"power_outage"
## What happens: &"outage" (the only kind so far).
@export var kind: StringName = &"outage"

@export_group("Trigger")
## Seconds of shift clock before the event may start.
@export var min_time: float = 25.0
## Never starts with fewer seconds left than this.
@export var min_time_left: float = 40.0
## Starts after a delivery worth at least this much ($) ...
@export var trigger_value: int = 250
## ... or when the noise reaches this level.
@export var trigger_noise: float = 70.0

@export_group("Warning")
## Seconds of flickering lights and crackling wires before the fuses blow.
@export var warning_seconds: float = 4.0
## The breaker pops at the fuse box: a noise (and a ring) that shows where it is.
@export var pop_noise: float = 10.0

@export_group("Outage")
## Movers without a flashlight walk this much slower in the dark.
@export var dark_walk_mul: float = 0.75
## How much of the room light is left while the power is out (0 = none).
@export_range(0.0, 1.0) var dark_light: float = 0.18
## The fuse box: hold E this long within fix_radius (same row) to reset it.
@export var fix_seconds: float = 2.5
@export var fix_radius: float = 70.0
## Letting go keeps the progress but it drains at this rate per second.
@export var fix_decay: float = 0.5
## Resetting the fuse clunks loudly.
@export var fix_noise: float = 6.0
