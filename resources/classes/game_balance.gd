class_name GameBalance
extends Resource
## Global balance numbers that are not tied to one item, house or monster.
## Values are taken from the browser prototype (sim.js), px and seconds.

@export_group("World")
@export var gravity: float = 1100.0

@export_group("Movement")
@export var base_walk_speed: float = 165.0
@export var accel: float = 1500.0
@export var decel: float = 2400.0
@export var jump_speed: float = 440.0
@export var jump_speed_carrying: float = 400.0

@export_group("Carry")
## Ideal spacing between hands = item length x this.
@export var grip_spacing_ratio: float = 0.84
## Hands farther than ideal x this start pulling both movers together.
@export var tension_start: float = 1.1
## Hands farther than ideal x this: the grip breaks and the item falls.
@export var tension_break: float = 2.6
## Speed multiplier when one mover drags a 2-grip item alone.
@export var drag_speed_mul: float = 0.55
## Radius in which a mover can reach a grip point.
@export var grab_radius: float = 54.0

@export_group("Impacts")
## Vertical speed above which a landing is audible.
@export var impact_noise_speed: float = 220.0
## Vertical speed above which a landing damages the item.
@export var impact_damage_speed: float = 320.0
@export var impact_noise_max: float = 40.0

@export_group("Noise")
@export var noise_max: float = 100.0
## Decay per second, starts noise_decay_delay seconds after the last loud sound.
@export var noise_decay_per_sec: float = 5.0
@export var noise_decay_delay: float = 0.8
@export var stairs_step_noise_mul: float = 1.8
@export var drag_noise_per_sec: float = 5.0
@export var bump_noise: float = 9.0
## Sounds at or above this are shown as a ring in the scene.
@export var ring_min_noise: float = 8.0

@export_group("Fog")
@export var light_radius: float = 230.0
@export_range(0.0, 1.0) var dim_other_rooms: float = 0.9

@export_group("Stars")
## Share of the house maximum needed for 1, 2, 3 stars.
@export var star_thresholds: PackedFloat32Array = PackedFloat32Array([0.3, 0.6, 0.9])
