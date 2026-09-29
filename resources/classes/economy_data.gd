class_name EconomyData
extends Resource
## Company economy: the week of shifts, garage rent, van upgrades.
## Player power never grows here; only choice does (houses, tool slots, looks).

## Shifts in one week; rent is due after the last one.
@export var shifts_per_week: int = 3
## Rent for week 1, then + rent_growth each week.
@export var rent_base: int = 600
@export var rent_growth: int = 250
## Van upgrade prices; each level adds one tool slot for the crew.
@export var van_upgrade_prices: PackedInt32Array = PackedInt32Array([900, 2200])


func rent_for_week(week: int) -> int:
	return rent_base + rent_growth * maxi(0, week - 1)


## Tool slots per player at a van level (0 = the starting van).
func tool_slots(van_level: int) -> int:
	return 1 + van_level


func van_upgrade_price(van_level: int) -> int:
	return van_upgrade_prices[van_level] if van_level < van_upgrade_prices.size() else -1
