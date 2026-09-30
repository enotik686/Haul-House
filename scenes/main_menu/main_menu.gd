extends Control
## Main menu: pick how the crew plays (solo with Bob, two on one screen,
## online through Steam), the credits, quit. Every mode goes through the
## garage hub; online opens a friends-only Steam lobby there.

@onready var _title: Label = %Title
@onready var _subtitle: Label = %Subtitle
@onready var _buttons: VBoxContainer = %Buttons
@onready var _money: Label = %MoneyLabel
var _settings: SettingsPanel


func _ready() -> void:
	_title.text = tr("Грузчики")
	_subtitle.text = tr("Вывезите всё до рассвета. Тихо!")
	var save: SaveData = SaveManager.data
	_money.text = tr("Касса: $%d") % save.money + "   ·   " + tr("Неделя %d") % save.week
	var solo := _button(tr("Соло с Бобом"), tr("Ты и бот Боб. Боб ходит медленно."))
	solo.pressed.connect(func() -> void: _play(GameManager.Mode.SOLO))
	var couch := _button(tr("Вдвоём на одном экране"), tr("Второй игрок: стрелки или второй геймпад"))
	couch.pressed.connect(func() -> void: _play(GameManager.Mode.LOCAL))
	var online := _button(tr("Онлайн — Steam (1–4)"), tr("Только друзья Steam: приглашение или «Присоединиться»"))
	online.pressed.connect(GameManager.start_online)
	if not SteamService.available:
		online.disabled = true
		online.tooltip_text = tr("Нужен запущенный Steam")
	if GameManager.demo:
		_subtitle.text += "   " + tr("ДЕМО")
		var wish := _button(tr("В список желаемого ★"), tr("Полная игра: больше домов, монстров и случайные адреса"))
		wish.pressed.connect(SteamService.open_store_page)
	var settings := _button(tr("Настройки"), "")
	settings.pressed.connect(func() -> void: _settings.open())
	var credits := _button(tr("Авторы"), "")
	credits.pressed.connect(GameManager.go_to_credits)
	var quit := _button(tr("Выход"), "")
	quit.pressed.connect(func() -> void: get_tree().quit())
	_settings = SettingsPanel.new()
	_settings.visible = false
	_settings.closed.connect(func() -> void: settings.grab_focus())
	add_child(_settings)
	solo.grab_focus()


func _play(mode: GameManager.Mode) -> void:
	GameManager.mode = mode
	GameManager.go_to_garage()


func _button(text: String, hint: String) -> Button:
	var b := Button.new()
	b.text = text
	b.tooltip_text = hint
	b.custom_minimum_size = Vector2(0, 48)
	_buttons.add_child(b)
	return b
