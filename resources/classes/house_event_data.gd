class_name HouseEventData
extends Resource
## One escalation of a house (Phase 15A.3): "the house fights back". Every
## event is telegraphed (a warning with sound and a toast) and has a
## countermeasure (hold E at its spot, or wait it out). Parameters only; the
## logic lives in HouseEvent and its kinds:
##   &"outage"  PowerGrid: the fuses blow, rooms go dark, movers without a
##              flashlight walk slower until someone resets the fuse box.
##   &"shove"   FurnitureShove: a lying item crawls by itself towards the
##              stairwell (a tumble breaks it) until someone grabs it.
##   &"lure"    FalseLoot: a too-good, violet-shimmering fake of the best
##              item appears in a far room and whispers; grabbed, it shrieks.
##   &"jam"     DoorJam: a doorway between rows slams and jams on the crew's
##              way; movers cannot pass (monsters can) until it is forced open
##              with E (noisy) or it unjams by itself.
## A house lists its events in HouseData.events; each shift draws a seeded
## deck of HouseData.events_per_shift of them (HouseEvents).

@export var id: StringName = &"power_outage"
@export var kind: StringName = &"outage"

@export_group("Trigger")
## Seconds of shift clock before the event may start.
@export var min_time: float = 25.0
## Never starts with fewer seconds left than this.
@export var min_time_left: float = 40.0
## Starts after a delivery worth at least this much ($) ...
@export var trigger_value: int = 250
## ... or when the noise reaches this level ...
@export var trigger_noise: float = 70.0
## ... or anyway after this much shift clock (0 = never by time alone).
@export var trigger_time: float = 0.0

@export_group("Warning")
## Seconds of warning (flicker, rattling) before it happens.
@export var warning_seconds: float = 4.0
## Russian message ids; "%s" = the room of the event's spot.
@export var warn_text: String = "Проводка трещит — сейчас выбьет пробки!"
@export var warn_sound: StringName = &"buzz"

@export_group("Active")
@export var start_text: String = "Свет выбило! Щиток: %s (E — удерживать)"
@export var start_sound: StringName = &"breaker"
## A noise (and a ring) at the spot when it happens: shows where it is.
@export var start_noise: float = 10.0
## Russian message id of the mark over the spot while active.
@export var mark_text: String = "⚡ ЩИТОК"
## Status line while active; "%s" = the room.
@export var status_text: String = "Нет света! Щиток: %s — держите E у щитка. Фонарик помогает идти быстрее"
## Hint over the spot for a mover who can fix it; "%d%%" = progress.
@export var fix_hint: String = "Держите E — включить свет %d%%"
## Ends by itself after this long (0 = only when fixed).
@export var active_seconds: float = 0.0

@export_group("Fix")
## Hold E this long within fix_radius (same row) to end it (0 = cannot);
## fix_holders movers have to hold at once (2 = a job for two).
@export var fix_holders: int = 1
@export var fix_seconds: float = 2.5
@export var fix_radius: float = 70.0
## Letting go keeps the progress but it drains at this rate per second.
@export var fix_decay: float = 0.5
## Fixing it is heard.
@export var fix_noise: float = 6.0
## Russian message id when it ends; "%s" = who fixed it (empty = ended by itself).
@export var end_text: String = "Свет есть! Спасибо: %s"
@export var end_text_self: String = "Свет есть!"
@export var end_sound: StringName = &"power_on"

@export_group("Outage")
## Movers without a flashlight walk this much slower in the dark.
@export var dark_walk_mul: float = 0.75
## How much of the room light is left while the power is out (0 = none).
@export_range(0.0, 1.0) var dark_light: float = 0.18

@export_group("Shove")
## Moving furniture (kind &"shove"): the pushed item crawls this fast (px/s)
## towards the stairwell of its storey (or away from the crew) ...
@export var shove_speed: float = 35.0
## ... or faster: it reaches the edge in this many seconds wherever it starts.
@export var shove_seconds: float = 12.0
## ... scraping, a quiet noise per second (heard by the monsters too).
@export var shove_noise_per_sec: float = 3.0
## Only items at least this far from every mover are picked (px): someone
## has to run for it, but it is never out of reach for the whole shift.
@export var shove_min_distance: float = 220.0
