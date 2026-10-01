class_name NightData
extends Resource
## What kind of night a shift falls on (variety for long sessions): a seeded
## pick per week, shift and house (NightData.pick), shown in the garage and
## the intro. Multipliers and switches only; House applies them.

@export var id: StringName = &"plain"
## Russian message ids.
@export var display_name: String = "Обычная ночь"
@export_multiline var description: String = ""
## Chance weight in the pick.
@export var weight: float = 1.0
@export var color: Color = Color(0.85, 0.85, 0.95)

@export_group("Effects")
## Every delivery is worth this much more (or less).
@export var pay_mul: float = 1.0
## Monsters chase this much faster.
@export var rage_mul: float = 1.0
## Noise fades this much faster (< 1 = it lingers).
@export var noise_decay_mul: float = 1.0
## A thunderstorm: thunder every thunder_min..thunder_max seconds; for
## thunder_mask seconds after a clap the monsters hear nothing.
@export var thunder: bool = false
@export var thunder_min: float = 16.0
@export var thunder_max: float = 28.0
@export var thunder_mask: float = 2.5
## The fuses are out from the start (the house's outage event fires at once).
@export var start_outage: bool = false


## The night for a seed (the same on every machine for the same seed).
static func pick(pool: Array[NightData], seed_value: int) -> NightData:
	if pool.is_empty():
		return null
	var total: float = 0.0
	for n: NightData in pool:
		total += maxf(0.0, n.weight)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var r: float = rng.randf() * total
	for n: NightData in pool:
		r -= maxf(0.0, n.weight)
		if r <= 0.0:
			return n
	return pool[pool.size() - 1]
