extends Control
## Placeholder main menu: into the garage (solo with Bob), play with friends, quit.

@onready var _title: Label = %Title
@onready var _subtitle: Label = %Subtitle
@onready var _play: Button = %PlayButton
@onready var _net: Button = %NetButton
@onready var _quit: Button = %QuitButton
@onready var _money: Label = %MoneyLabel


func _ready() -> void:
	_title.text = tr("Грузчики")
	_subtitle.text = tr("Вывезите всё до рассвета. Тихо!")
	_play.text = tr("Играть")
	_net.text = tr("Игра с друзьями")
	_quit.text = tr("Выход")
	var save: SaveData = SaveManager.data
	_money.text = tr("Касса: $%d") % save.money + "   ·   " + tr("Неделя %d") % save.week
	_play.pressed.connect(GameManager.go_to_garage)
	_net.pressed.connect(GameManager.go_to_lobby)
	_quit.pressed.connect(func() -> void: get_tree().quit())
	_play.grab_focus()
