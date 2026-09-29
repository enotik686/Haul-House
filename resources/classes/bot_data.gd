class_name BotData
extends Resource
## A helper bot for solo play ("Bob"). He takes the free end of a 2-grip item
## the player picks up, keeps the right spacing along the floor, trips now and
## then, comes when called and never picks items on his own.

@export var id: StringName = &"bob"
## Russian message id, shown through tr().
@export var display_name: String = "Боб"
@export var color: Color = Color(0.39, 0.85, 0.6)

@export_group("Carry")
## Aim for this share of the item's ideal grip spacing (a bit under, so the
## item never starts pulling on the stairs).
@export_range(0.5, 1.0) var hold_spacing: float = 0.97
## Grabs the free grip once his reach point is this close to it.
@export var grab_reach: float = 40.0
## Lets go this long after the player dropped their end.
@export var release_delay: float = 1.0

@export_group("Trips")
@export var trip_interval_min: float = 11.0
@export var trip_interval_max: float = 20.0
@export var trip_pause: float = 0.55
@export var trip_noise: float = 9.0

@export_group("Follow")
## "Bob, come here" keeps him coming for this long.
@export var call_time: float = 3.0
## Starts following when the player is farther than this (walking distance)...
@export var follow_far: float = 110.0
## ...and stops this close.
@export var follow_near: float = 75.0
