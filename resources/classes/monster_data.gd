class_name MonsterData
extends Resource
## One monster type. Numbers from the prototype's "shadow".

@export var id: StringName = &""
@export var display_name: String = ""

@export_group("Wake")
@export var wake_noise: float = 100.0
## Noise is set to this right after waking.
@export var noise_after_wake: float = 75.0

@export_group("Senses")
## How much of each kind of noise this monster hears (step, drag, impact, land,
## spill, chime, creak, bump, catch, voice). Missing kinds count fully.
@export var noise_multipliers: Dictionary[StringName, float] = {}
## Noise per second a talking player makes for this monster (x voice level).
## 0 = voice is not a noise (it still carries to other players).
@export var voice_noise_per_sec: float = 0.0

@export_group("Chase")
## Speed = base_speed + speed_per_noise x noise, px/s.
@export var base_speed: float = 28.0
@export var speed_per_noise: float = 0.95
## Speed multiplier while chasing a player who carries a light (flashlight).
@export var light_attraction: float = 1.0

@export_group("Catch")
@export var stun_time: float = 2.3
@export var fine: int = 25
@export var catch_noise: float = 10.0
@export var recoil_time: float = 2.5
@export var attack_cooldown: float = 4.0
## A mover within this box around the monster's feet is caught.
@export var catch_reach: Vector2 = Vector2(26.0, 50.0)
## Knockback of a caught mover: x away from the monster, y up.
@export var knockback: Vector2 = Vector2(240.0, 260.0)

@export_group("Leave")
## Leaves when noise stays below leave_noise for leave_time seconds.
@export var leave_noise: float = 10.0
@export var leave_time: float = 5.0


func hearing(kind: StringName) -> float:
	return noise_multipliers.get(kind, 1.0)


func chase_speed(noise: float) -> float:
	return base_speed + speed_per_noise * minf(noise, 100.0)
