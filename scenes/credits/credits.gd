extends Control
## Credits ("Авторы"): everyone whose work is in the game, from
## resources/credits.json (sections of {name, author, license, url}). Every
## third-party asset added to the game gets a line there.

const CREDITS_PATH: String = "res://resources/credits.json"
const COL_INK := Color(0.93, 0.95, 0.97)
const COL_MUTE := Color(0.58, 0.63, 0.75)
const COL_LAMP := Color(1.0, 0.71, 0.27)

@onready var _col: VBoxContainer = %Column


func _ready() -> void:
	_col.add_child(_label(tr("Авторы"), 40, COL_LAMP))
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(CREDITS_PATH))
	var sections: Array = (data as Dictionary).get("sections", []) if data is Dictionary else []
	for s: Dictionary in sections:
		_col.add_child(_label(tr(String(s.get("title", ""))), 22, COL_LAMP))
		for e: Dictionary in s.get("entries", []):
			var line: String = String(e.get("name", ""))
			if not String(e.get("author", "")).is_empty():
				line += " — " + String(e["author"])
			_col.add_child(_label(line, 17, COL_INK))
			var small: PackedStringArray = []
			if not String(e.get("license", "")).is_empty():
				small.append(String(e["license"]))
			if not String(e.get("url", "")).is_empty():
				small.append(String(e["url"]))
			if not small.is_empty():
				_col.add_child(_label("   ".join(small), 13, COL_MUTE))
	var back := Button.new()
	back.text = tr("Назад")
	back.custom_minimum_size = Vector2(220, 44)
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	back.pressed.connect(GameManager.go_to_menu)
	_col.add_child(back)
	back.grab_focus.call_deferred()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel"):
		GameManager.go_to_menu()


func _label(text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override(&"font_size", size)
	l.add_theme_color_override(&"font_color", color)
	return l
