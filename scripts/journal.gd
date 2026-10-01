class_name Journal
extends RefCounted
## The crew's journal (long-term goals between shifts), pure: the crew rank
## from experience, the medals for feats and the bestiary of monsters met.
## SaveData keeps xp, medals (id -> times) and bestiary (id -> {seen, caught});
## Company.record_shift adds a shift; the garage shows it. Titles and texts
## are Russian message ids.

## Experience for the next rank (index = rank), and the rank titles.
const RANK_XP: PackedInt32Array = [0, 300, 900, 2000, 4000, 7000]
const RANKS: PackedStringArray = ["Стажёр", "Грузчик", "Старший грузчик", "Бригадир", "Мастер переездов", "Легенда ночных переездов"]
## Experience per shift: money / XP_PER_MONEY, plus XP_PER_MEDAL for each feat.
const XP_PER_MONEY: int = 10
const XP_PER_MEDAL: int = 25

## id -> [title, how to earn it].
const MEDALS: Dictionary = {
	"hid": ["Тень в шкафу", "Спрятаться, когда за тобой охотятся"],
	"rescue": ["Своих не бросаем", "Дотащить товарища до фургона"],
	"high_five": ["Дай пять!", "Дать пять товарищу на смене"],
	"treasure": ["Ловкие руки", "Вынести шкатулку из логова"],
	"rush": ["Утро наступило", "Пережить рывок перед рассветом"],
	"rubble": ["Раз-два, взяли!", "Разобрать завал вдвоём"],
	"storm": ["Гром не помеха", "Заработать в грозу"],
	"spotless": ["Ни царапины", "Смена без поимок, с выручкой"],
	"full_house": ["Всё до нитки", "Вывезти из дома всё"],
	"collector": ["Коллекционер", "Привезти редкость на полку трофеев"],
}


static func rank_of(xp: int) -> int:
	var r: int = 0
	for i: int in RANK_XP.size():
		if xp >= RANK_XP[i]:
			r = i
	return r


## Experience still needed for the next rank (0 at the top).
static func xp_to_next(xp: int) -> int:
	var r: int = rank_of(xp)
	return 0 if r + 1 >= RANK_XP.size() else RANK_XP[r + 1] - xp


static func xp_for(money: int, feats: int) -> int:
	return maxi(0, money) / XP_PER_MONEY + feats * XP_PER_MEDAL


## Challenges of the week: id -> [text with %d (target), stat, target, reward $].
## Stats come from ShiftResult.stats (House._journal) and add up over the week.
const CHALLENGES: Dictionary = {
	"fives": ["Дайте пять товарищу %d раза", "high_fives", 3, 150],
	"hides": ["Спрячьтесь в укрытие %d раз", "hides", 5, 120],
	"money": ["Заработайте $%d за неделю", "money", 3000, 250],
	"treasure": ["Вынесите шкатулку из логова %d раз", "treasure", 1, 200],
	"spotless": ["%d смены без единой поимки", "spotless", 2, 200],
	"rescue": ["Вытащите товарища к фургону %d раз", "revives", 1, 150],
	"pings": ["Отметьте %d предметов (Z)", "item_pings", 6, 80],
	"events": ["Справьтесь с %d бедами дома", "events_fixed", 3, 150],
	"full": ["Вывезите дом целиком %d раз", "full_house", 1, 300],
}
const CHALLENGES_PER_WEEK: int = 3
## Experience for a finished challenge.
const XP_PER_CHALLENGE: int = 60


## The week's challenges (the same for the same week on every machine).
static func week_challenges(week: int) -> PackedStringArray:
	var ids: Array = CHALLENGES.keys()
	var rng := RandomNumberGenerator.new()
	rng.seed = week * 7919 + 13
	for i: int in range(ids.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var t: Variant = ids[i]
		ids[i] = ids[j]
		ids[j] = t
	return PackedStringArray(ids.slice(0, CHALLENGES_PER_WEEK))


## What reaching `rank` opens (Russian display names): shop pieces and orders.
static func unlocks_at(rank: int, catalog: Catalog) -> PackedStringArray:
	var out := PackedStringArray()
	if catalog == null:
		return out
	for c: CosmeticData in catalog.cosmetics:
		if c.min_rank == rank:
			out.append(c.display_name)
	for o: OrderData in catalog.orders:
		if o.min_rank == rank:
			out.append(o.text)
	return out
