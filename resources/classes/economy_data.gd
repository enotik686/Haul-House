class_name EconomyData
extends Resource
## Company economy: the week of shifts, garage rent, van upgrades.
## Player power never grows here; only choice does (houses, tool slots, looks).

## Shifts in one week; rent is due after the last one.
@export var shifts_per_week: int = 3
## Rent for week 1, then + rent_growth each week.
@export var rent_base: int = 600
@export var rent_growth: int = 250
## Van upgrade prices; each level adds van_slots_per_level places for gear.
@export var van_upgrade_prices: PackedInt32Array = PackedInt32Array([900, 2200])
## Van places (gear rack hooks) at level 0, and more per upgrade.
@export var van_base_slots: int = 4
@export var van_slots_per_level: int = 2
## Copies of one tool the company may own.
@export var max_tool_copies: int = 4


func rent_for_week(week: int) -> int:
	return rent_base + rent_growth * maxi(0, week - 1)


## Gear rack places at a van level (0 = the starting van).
func van_slots(van_level: int) -> int:
	return van_base_slots + van_slots_per_level * van_level

@export_group("Rating")
## Company rating (average client stars, 0-5) at which the next tier opens.
@export var rating_steps: PackedFloat32Array = PackedFloat32Array([3.0, 3.8, 4.5])
## Order bonus multiplier per tier (0 = below the first step).
@export var rating_bonus_mul: PackedFloat32Array = PackedFloat32Array([1.0, 1.25, 1.5, 2.0])
## A new company (no reviews yet) counts as this.
@export var starting_rating: float = 3.0


func van_upgrade_price(van_level: int) -> int:
	return van_upgrade_prices[van_level] if van_level < van_upgrade_prices.size() else -1
