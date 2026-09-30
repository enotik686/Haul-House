class_name BotData
extends Resource
## A helper bot for solo play ("Bob"). He takes the free end of a 2-grip item
## the player picks up, keeps the right spacing along the floor, trips now and
## then, comes when called and never picks items on his own.

@export var id: StringName = &"bob"
## Russian message id, shown through tr().
@export var display_name: String = "Боб"
@export var color: Color = Color(0.39, 0.85, 0.6)
## What Bob wears (Outfit.encode format: hat,glasses,top,bottom).
@export var outfit: String = "hat_hardhat,glasses_round,top_overalls,bottom_cargo,look_male_d"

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
## Panic: badly scared (fear over panic_fear) with a load, Bob may drop his
## end (chance per second), yelling.
@export var panic_fear: float = 0.8
@export var panic_chance: float = 0.35

@export_group("Follow")
## "Bob, come here" keeps him coming for this long.
@export var call_time: float = 3.0
## Starts following when the player is farther than this (walking distance)...
@export var follow_far: float = 110.0
## ...and stops this close.
@export var follow_near: float = 75.0

@export_group("Pace")
## Bob always walks slowly: his pace (share of full speed). A player carrying
## with him has to slow down to it (mouse wheel), or his corner drops.
@export_range(0.3, 1.0) var pace: float = 0.55
## When called ("Bob, come here") he hurries a bit.
@export_range(0.3, 1.0) var call_pace: float = 0.75
