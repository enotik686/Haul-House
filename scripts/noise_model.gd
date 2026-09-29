class_name NoiseModel
extends RefCounted
## Pure model of the shared noise scale (0..noise_max, the monster wakes at the
## top). Sources add to it; decay starts `noise_decay_delay` seconds after the
## last loud sound, so quiet continuous sources (heavy steps) do not hold decay
## back but scrapes, falls and creaks do. The house creaks on its own, louder
## towards dawn. Seeded RNG keeps tests deterministic.

var level: float = 0.0
## Highest level since the last take_peak(): the wake check reads this, so a
## peak is not lost to decay ticking between the sound and the check.
var peak: float = 0.0
var max_level: float = 100.0
var decay_per_sec: float = 5.0
var decay_delay: float = 0.8

## Seconds until decay may start again.
var _cooldown: float = 0.0

# Creaks (from HouseData). Disabled when no house is configured.
var _house: HouseData
var _creak_timer: float = INF
var _rng := RandomNumberGenerator.new()


func configure(balance: GameBalance, house: HouseData, rng_seed: int = 0) -> void:
	max_level = balance.noise_max
	decay_per_sec = balance.noise_decay_per_sec
	decay_delay = balance.noise_decay_delay
	_house = house
	if house != null:
		decay_per_sec *= house.noise_decay_mul
	_rng.seed = rng_seed if rng_seed != 0 else randi()
	_creak_timer = house.first_creak_time if house != null else INF
	level = 0.0
	_cooldown = 0.0
	peak = 0.0


## Adds noise. Loud sounds restart the decay delay.
func add(amount: float, loud: bool) -> void:
	if amount <= 0.0:
		return
	level = minf(max_level, level + amount)
	peak = maxf(peak, level)
	if loud:
		_cooldown = decay_delay


func set_level(value: float) -> void:
	level = clampf(value, 0.0, max_level)
	peak = level


## Returns the peak since the last call and restarts tracking from now.
func take_peak() -> float:
	var p: float = maxf(peak, level)
	peak = level
	return p


func is_max() -> bool:
	return level >= max_level - 0.0001


## Advances decay and the creak clock. Returns the noise of a creak that
## happened this step (0 if none); the caller emits it as a loud sound.
func tick(dt: float, shift_time: float) -> float:
	_cooldown -= dt
	if _cooldown <= 0.0:
		level = maxf(0.0, level - decay_per_sec * dt)
	if _house == null:
		return 0.0
	_creak_timer -= dt
	if _creak_timer > 0.0:
		return 0.0
	_creak_timer = _rng.randf_range(_house.creak_interval_min, _house.creak_interval_max)
	return _house.creak_noise(shift_time)


## Random index for picking where a creak sounds.
func pick(count: int) -> int:
	return _rng.randi_range(0, count - 1) if count > 0 else -1
