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
