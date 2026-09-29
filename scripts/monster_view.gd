class_name MonsterView
extends Node2D
## View of the monster. Two instances: BODY lives under the fog and is shown
## only in lit rooms (stranger than scary); EYES lives above the fog and shows
## just the glowing eyes while the monster is in a dark room. Before it wakes,
## the eyes blink from the attic (`sleep_point`; INF = no sleeping eyes, for
## the house's other monsters). Its trick shows too: notes while a tune plays,
## streaks on a dash, no sway while a statue is watched.

enum Mode { BODY, EYES }

const EYE_COLOR := Color(1.0, 0.85, 0.35)

var mode: Mode = Mode.BODY
var monster: MonsterSim
var fog: Fog
var sleep_point: Vector2 = Vector2.ZERO

## 0..1 fade-in after waking.
var _alpha: float = 0.0
var _time: float = 0.0


func setup(p_monster: MonsterSim, p_fog: Fog, p_mode: Mode, p_sleep_point: Vector2) -> void:
	monster = p_monster
	fog = p_fog
	mode = p_mode
	sleep_point = p_sleep_point


func _process(delta: float) -> void:
	if monster == null:
		return
	_time += delta
	_alpha = minf(1.0, _alpha + delta * 1.2) if monster.active else maxf(0.0, _alpha - delta * 2.0)
	position = monster.body.pos
	queue_redraw()


func _draw() -> void:
	if monster == null:
		return
	var in_light: bool = fog.is_visible_at(monster.body.pos)
	if mode == Mode.BODY:
		if _alpha > 0.0 and in_light:
			_draw_body()
		if _alpha > 0.0 and in_light:
			_draw_trick()
		return
	if monster.active and not in_light:
		_draw_eyes(Vector2(0, -72), _alpha * (0.75 + 0.25 * sin(_time * 5.0)), 1.15)
		# A tune carries through walls: the notes show in the dark too.
		if monster.mood == MonsterSim.Mood.TUNE:
			_draw_trick()
	elif not monster.active and sleep_point != Vector2.INF:
		# Asleep: slow blinking in the attic.
		var open: float = 0.1 if sin(_time * 0.7) > 0.93 else 0.85
		_draw_eyes(sleep_point - position, open * (1.0 - _alpha), 0.9)


func _draw_body() -> void:
	var f: float = float(monster.body.face)
	var c := Color(monster.data.color, 0.92 * _alpha)
	var sway: float = 0.0 if monster.seen else sin(_time * 3.0) * 3.0
	# Tall, thin, bent: a shadow with too-long arms.
	draw_colored_polygon(PackedVector2Array([
		Vector2(-16, 0), Vector2(16, 0), Vector2(12 + sway, -60), Vector2(18 * f + sway, -86),
		Vector2(-2 * f + sway, -98), Vector2(-14 + sway, -64),
	]), c)
	draw_line(Vector2(10 * f + sway, -62), Vector2(34 * f, -24 + sway), c, 5.0)
	draw_line(Vector2(-8 * f + sway, -60), Vector2(-20 * f, -18 - sway), c, 5.0)
	_draw_eyes(Vector2(6 * f + sway, -80), _alpha, 1.0)


func _draw_eyes(at: Vector2, alpha: float, size: float) -> void:
	if alpha <= 0.01:
		return
	for dx: float in [-7.0, 7.0]:
		var p: Vector2 = at + Vector2(dx * size, 0)
		draw_circle(p, 9.0 * size, Color(EYE_COLOR, 0.12 * alpha))
		draw_circle(p, 3.2 * size, Color(EYE_COLOR, alpha))


## Trick marks: floating notes while it plays, speed streaks while it dashes.
func _draw_trick() -> void:
	var font: Font = ThemeDB.fallback_font
	match monster.mood:
		MonsterSim.Mood.TUNE:
			for i: int in 3:
				var t: float = fmod(_time * 0.8 + i / 3.0, 1.0)
				var p := Vector2(20.0 + sin(t * 6.0 + i) * 14.0, -100.0 - t * 60.0)
				draw_string(font, p, "♪", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(1.0, 0.8, 0.5, (1.0 - t) * _alpha))
		MonsterSim.Mood.DASH:
			var back: float = -float(monster.body.face)
			for i: int in 4:
				var y: float = -20.0 - i * 18.0
				draw_line(Vector2(back * 20.0, y), Vector2(back * (50.0 + i * 8.0), y), Color(1, 1, 1, 0.35 * _alpha), 2.0)
