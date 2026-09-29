extends Control
## Placeholder main menu. "Play" is disabled until the house scene exists (Phase 2).

const FIRST_HOUSE: HouseData = preload("res://resources/houses/family_house.tres")

@onready var _title: Label = %Title
@onready var _subtitle: Label = %Subtitle
@onready var _play: Button = %PlayButton
@onready var _quit: Button = %QuitButton
@onready var _money: Label = %MoneyLabel


func _ready() -> void:
	_title.text = tr("Грузчики")
	_subtitle.text = tr("Вывезите всё до рассвета. Тихо!")
	_play.text = tr("Играть")
	_quit.text = tr("Выход")
	_money.text = tr("Касса: $%d") % SaveManager.data.money
	_play.disabled = FIRST_HOUSE.scene == null
	_play.pressed.connect(_on_play_pressed)
	_quit.pressed.connect(_on_quit_pressed)
	(_quit if _play.disabled else _play).grab_focus()


func _on_play_pressed() -> void:
	GameManager.start_shift(FIRST_HOUSE)


func _on_quit_pressed() -> void:
	get_tree().quit()
