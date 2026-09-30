class_name Awards
extends RefCounted
## Funny end-of-shift awards (the design calls them anti-awards): who was the
## loudest, who broke the valuables, who ran off and left a friend holding the
## sofa, whom the monster liked best, and one proper award for hauling the most.
## Pure: reads MoverState stats. Titles and details are Russian message ids.

## Minimum stat for an award to be worth showing.
const MIN_NOISE: float = 5.0
const MIN_DAMAGE: float = 8.0


## [{title, name, detail, value}] in display order. `names[i]` names mover i.
static func compute(movers: Array[MoverState], names: PackedStringArray) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	_best(out, movers, names, "Самый громкий", "%d шума", func(m: MoverState) -> float: return m.noise_made, MIN_NOISE)
	_best(out, movers, names, "Уронил всё ценное", "-%d%% целостности", func(m: MoverState) -> float: return m.damage_caused, MIN_DAMAGE)
	_best(out, movers, names, "Спасатель", "дотащил до фургона %d раз", func(m: MoverState) -> float: return float(m.rescues), 1.0)
	_best(out, movers, names, "Живая приманка", "на него охотились %d раз", func(m: MoverState) -> float: return float(m.times_hunted), 2.0)
	_best(out, movers, names, "Мастер пряток", "прятался %d раз", func(m: MoverState) -> float: return float(m.hides_used), 2.0)
	_best(out, movers, names, "Сбежал от друга", "бросил край %d раз", func(m: MoverState) -> float: return float(m.abandons), 1.0)
	_best(out, movers, names, "Любимчик монстра", "пойман %d раз", func(m: MoverState) -> float: return float(m.times_caught), 1.0)
	_best(out, movers, names, "Укладчик года", "уложил %d вещей", func(m: MoverState) -> float: return float(m.loads), 2.0)
	_best(out, movers, names, "Золотые руки", "вынес на $%d", func(m: MoverState) -> float: return float(m.hauled_value), 1.0)
	return out


static func _best(out: Array[Dictionary], movers: Array[MoverState], names: PackedStringArray,
		title: String, detail: String, stat: Callable, minimum: float) -> void:
	var best: int = -1
	var best_v: float = minimum - 0.0001
	for i: int in movers.size():
		var v: float = stat.call(movers[i])
		if v > best_v:
			best_v = v
			best = i
	if best < 0:
		return
	out.append({
		"title": title,
		"name": names[best] if best < names.size() else "?",
		"detail": detail,
		"value": roundi(best_v),
	})
