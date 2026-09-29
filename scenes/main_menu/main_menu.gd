extends Control
## Placeholder main menu: pick a house and a tool, then play solo (with Bob) or
## go to the lobby to play with friends.

@onready var _title: Label = %Title
@onready var _subtitle: Label = %Subtitle
@onready var _play: Button = %PlayButton
@onready var _net: Button = %NetButton
@onready var _quit: Button = %QuitButton
@onready var _money: Label = %MoneyLabel

var _house_pick: OptionButton
var _tool_pick: OptionButton
var _info: Label


func _ready() -> void:
	_title.text = tr("Грузчики")
	_subtitle.text = tr("Вывезите всё до рассвета. Тихо!")
	_play.text = tr("Играть")
	_net.text = tr("Игра с друзьями")
	_quit.text = tr("Выход")
	_money.text = tr("Касса: $%d") % SaveManager.data.money
	_build_picks()
	_play.pressed.connect(_on_play_pressed)
	_net.pressed.connect(GameManager.go_to_lobby)
	_quit.pressed.connect(_on_quit_pressed)
	_refresh()
	(_quit if _play.disabled else _play).grab_focus()


func _build_picks() -> void:
	var col: VBoxContainer = _play.get_parent() as VBoxContainer
	var at: int = _play.get_index()
	var catalog: Catalog = GameManager.catalog
	_house_pick = OptionButton.new()
	for h: HouseData in catalog.houses:
		var best: int = SaveManager.data.best_scores.get(h.id, 0)
		var label: String = tr(h.display_name)
		if best > 0:
			label += "   " + tr("рекорд $%d") % best
		_house_pick.add_item(label)
	_house_pick.select(maxi(0, catalog.houses.find(GameManager.selected_house)))
	_house_pick.item_selected.connect(func(i: int) -> void:
		GameManager.selected_house = catalog.houses[i]
		_refresh())
	col.add_child(_house_pick)
	col.move_child(_house_pick, at)

	_tool_pick = OptionButton.new()
	_tool_pick.add_item(tr("Без инструмента"))
	for t: ToolData in catalog.tools:
		_tool_pick.add_item(tr(t.display_name))
	_tool_pick.select(catalog.tools.find(GameManager.selected_tool) + 1)
	_tool_pick.item_selected.connect(func(i: int) -> void:
		GameManager.selected_tool = catalog.tools[i - 1] if i > 0 else null
		_refresh())
	col.add_child(_tool_pick)
	col.move_child(_tool_pick, at + 1)

	_info = Label.new()
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_info.custom_minimum_size = Vector2(360, 0)
	_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_info.add_theme_color_override(&"font_color", Color(0.58, 0.63, 0.75))
	_info.add_theme_font_size_override(&"font_size", 13)
	col.add_child(_info)
	col.move_child(_info, at + 2)


func _refresh() -> void:
	var h: HouseData = GameManager.selected_house
	_play.disabled = h == null or h.scene == null
	var lines: PackedStringArray = []
	if h != null and not h.rule_text.is_empty():
		lines.append(tr(h.rule_text))
	var t: ToolData = GameManager.selected_tool
	if t != null:
		lines.append(tr(t.display_name) + ": " + tr(t.description))
	_info.text = "\n".join(lines)


func _on_play_pressed() -> void:
	GameManager.start_shift(GameManager.selected_house)


func _on_quit_pressed() -> void:
	get_tree().quit()
