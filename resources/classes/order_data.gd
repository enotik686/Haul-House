class_name OrderData
extends Resource
## A client's special request for a shift, taken on the garage job board for a
## bonus paid when the shift meets it (Orders.done). Russian text.

@export var id: StringName = &""
@export_multiline var text: String = ""
## &"no_broken" (every delivered item at least `threshold` %), &"quiet" (peak
## noise under `threshold`), &"fast" (everything out in under `threshold` s),
## &"item" (`item` delivered at least `threshold` %), &"no_wakes" (nothing woke),
## &"all" (everything delivered).
@export var condition: StringName = &"all"
@export var item: StringName = &""
@export var threshold: float = 0.0
@export var bonus: int = 100
## Company rating tier (EconomyData.rating_steps) this client wants first.
@export var min_tier: int = 0
## Crew rank (Journal.RANKS index) the order needs: veterans get harder,
## better-paid jobs.
@export var min_rank: int = 0
