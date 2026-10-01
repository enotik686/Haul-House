class_name WardrobeScreen
extends Control
## "Персонаж": the character screen as a full-screen overlay (main menu and
## garage). A big mirror with the figure (drag to spin), the slot tabs (look,
## hat, glasses, top, bottom) and a card per piece: hover to try it on, click to
## buy (if needed) and wear. Looks only. Player 2 is the second player on one
## screen. Everything goes through Company; saved on every change.

signal closed

const SLOT_NAMES: Dictionary[StringName, String] = {
	&"look": "Внешность", &"hat": "Головной убор", &"glasses": "Очки", &"top": "Верх", &"bottom": "Низ",
}
const TAB_ORDER: Array[StringName] = [&"look", &"hat", &"glasses", &"top", &"bottom"]

var _company: Company
var _second: bool = false
var _slot: StringName = &"look"
var _mirror: OutfitPreview
var _grid: GridContainer
var _tabs: HBoxContainer
var _who: HBoxContainer
var _money: Label
var _done: Button


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_company = SaveManager.company()
	# Its own screen: the night backdrop over whatever was behind, darkened.
	var bg := ColorRect.new()
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var sky := ShaderMaterial.new()
	sky.shader = load("res://assets/shaders/menu_background.gdshader")
	bg.material = sky
	bg.resized.connect(func() -> void: sky.set_shader_parameter("aspect", bg.size.x / maxf(bg.size.y, 1.0)))
	add_child(bg)
	var dim := ColorRect.new()
	dim.color = Color(UiTheme.CARD_DEEP, 0.45)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	# The glass panels blur a fresh copy of this backdrop, not the screen behind.
	var copy := BackBufferCopy.new()
	copy.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
	add_child(copy)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 28)
	add_child(margin)
	var root := VBoxContainer.new()
	root.add_theme_constant_override(&"separation", 16)
	margin.add_child(root)

	var top := HBoxContainer.new()
	root.add_child(top)
	var title := UiTheme.title(tr("Персонаж"), 44)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)
	_money = UiTheme.title("", 26, UiTheme.MINT)
	top.add_child(_money)

	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override(&"separation", 24)
	root.add_child(body)

	# The mirror.
	var left := PanelContainer.new()
	UiTheme.glass(left)
	body.add_child(left)
	var lcol := VBoxContainer.new()
	lcol.add_theme_constant_override(&"separation", 12)
	left.add_child(lcol)
	_mirror = OutfitPreview.new()
	_mirror.showcase = true
	_mirror.auto_spin = false
	_mirror.custom_minimum_size = Vector2(300, 340)
	_mirror.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lcol.add_child(_mirror)
	var hint := Label.new()
	hint.text = tr("Потяни мышью, чтобы повернуть")
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_color_override(&"font_color", UiTheme.MUTE)
	hint.add_theme_font_size_override(&"font_size", 14)
	lcol.add_child(hint)
	_who = HBoxContainer.new()
	_who.alignment = BoxContainer.ALIGNMENT_CENTER
	_who.add_theme_constant_override(&"separation", 8)
	lcol.add_child(_who)

	# Slots and pieces.
	var right := PanelContainer.new()
	UiTheme.glass(right)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(right)
	var rcol := VBoxContainer.new()
	rcol.add_theme_constant_override(&"separation", 14)
	right.add_child(rcol)
	_tabs = HBoxContainer.new()
	_tabs.add_theme_constant_override(&"separation", 8)
	rcol.add_child(_tabs)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	rcol.add_child(scroll)
	_grid = GridContainer.new()
	_grid.columns = 3
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.add_theme_constant_override(&"h_separation", 12)
	_grid.add_theme_constant_override(&"v_separation", 12)
	scroll.add_child(_grid)

	var bottom := HBoxContainer.new()
	bottom.alignment = BoxContainer.ALIGNMENT_END
	root.add_child(bottom)
	_done = Button.new()
	_done.text = tr("Готово")
	_done.custom_minimum_size = Vector2(220, 0)
	UiTheme.menu_button(_done, true, 22)
	_done.pressed.connect(_close)
	bottom.add_child(_done)
	_refresh()
	_done.grab_focus.call_deferred()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel") or event.is_action_pressed(&"pause"):
		get_viewport().set_input_as_handled()
		_close()


func _close() -> void:
	closed.emit()
	queue_free()


func _wearing() -> Dictionary[StringName, StringName]:
	return _company.save.outfit_p2 if _second else _company.save.outfit


func _tint() -> Color:
	return House.PLAYER_COLORS[1 if _second else 0]


func _refresh() -> void:
	_money.text = tr("Касса: $%d") % _company.save.money
	_mirror.refresh(_wearing(), _tint())
	for c: Node in _who.get_children():
		c.queue_free()
	for i: int in 2:
		var b := Button.new()
		b.text = tr("Игрок %d") % (i + 1)
		b.tooltip_text = tr("Второй игрок — для игры вдвоём на одном экране") if i == 1 else ""
		UiTheme.menu_button(b, _second == (i == 1), 16)
		b.pressed.connect(func() -> void:
			_second = i == 1
			_refresh())
		_who.add_child(b)
	for c: Node in _tabs.get_children():
		c.queue_free()
	for slot: StringName in TAB_ORDER:
		var t := Button.new()
		t.text = tr(SLOT_NAMES[slot])
		UiTheme.menu_button(t, slot == _slot, 17)
		t.pressed.connect(func() -> void:
			_slot = slot
			_refresh())
		_tabs.add_child(t)
	for c: Node in _grid.get_children():
		c.queue_free()
	var wearing: Dictionary[StringName, StringName] = _wearing()
	for c: CosmeticData in _company.cosmetics_for(_slot):
		_grid.add_child(_card(c, wearing.get(_slot, &"") == c.id))


## One piece: its colour as a swatch and border, the name, and what a click does.
func _card(c: CosmeticData, worn: bool) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(200, 80)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var col: Color = _tint() if c.player_tint else c.color
	var owned: bool = _company.owns_cosmetic(c.id)
	var sb := UiTheme.box(Color(UiTheme.CARD_DEEP, 0.9), col, 4, 16, 4)
	sb.content_margin_left = 56
	var hover := sb.duplicate() as StyleBoxFlat
	hover.bg_color = Color(UiTheme.NIGHT, 0.95)
	var worn_sb := UiTheme.box(Color(col, 0.35), UiTheme.BUTTER, 4, 16, 4)
	worn_sb.content_margin_left = 56
	for s: StringName in [&"normal", &"focus", &"disabled"]:
		b.add_theme_stylebox_override(s, worn_sb if worn else sb)
	b.add_theme_stylebox_override(&"hover", worn_sb if worn else hover)
	b.add_theme_stylebox_override(&"pressed", worn_sb)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var locked: bool = _company.rank_locked(c)
	var price: String = tr("Надето") if worn else tr("Есть") if owned else (tr("🔒 звание: %s") % tr(Journal.RANKS[c.min_rank]) if locked else "$%d" % c.price)
	b.text = tr(c.display_name) + "\n" + price
	for k: StringName in [&"font_color", &"font_hover_color", &"font_focus_color", &"font_pressed_color", &"font_disabled_color"]:
		b.add_theme_color_override(k, UiTheme.BUTTER if worn else UiTheme.CREAM)
	# The swatch: the piece's two colours.
	var sw := Panel.new()
	var ssb := UiTheme.box(col, UiTheme.INK, 3, 12, 0)
	sw.add_theme_stylebox_override(&"panel", ssb)
	sw.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sw.position = Vector2(12, 22)
	sw.size = Vector2(34, 34)
	b.add_child(sw)
	var dot := Panel.new()
	dot.add_theme_stylebox_override(&"panel", UiTheme.box(c.color2, UiTheme.INK, 2, 8, 0))
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dot.position = Vector2(20, 18)
	dot.size = Vector2(16, 16)
	sw.add_child(dot)
	var affordable: bool = owned or (_company.save.money >= c.price and not locked)
	if not affordable:
		b.modulate = Color(1, 1, 1, 0.55)
		b.tooltip_text = tr("Откроется со званием «%s»") % tr(Journal.RANKS[c.min_rank]) if locked else tr("Не хватает денег")
	# Hover = try it on in the mirror.
	b.mouse_entered.connect(func() -> void:
		var trial: Dictionary[StringName, StringName] = _wearing().duplicate()
		trial[c.kind] = c.id
		_mirror.refresh(trial, _tint()))
	b.mouse_exited.connect(func() -> void: _mirror.refresh(_wearing(), _tint()))
	b.pressed.connect(func() -> void:
		if worn or not affordable:
			return
		if _company.buy_or_wear(c, _second):
			SaveManager.save_game()
		_refresh())
	return b
