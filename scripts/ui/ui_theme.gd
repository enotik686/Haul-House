class_name UiTheme
extends RefCounted
## The game's one UI theme ("cartoon suburbia"): a chunky rounded font, butter
## buttons with a thick ink border and a drop, indigo cards. GameManager puts
## it on the root window, so every screen, panel and popup gets it.

const INK := Color("1b1f3b")
const NIGHT := Color("2b3a7a")
const CARD := Color("1f2a5c")
const CARD_DEEP := Color("16204a")
const CREAM := Color("fff4dc")
const MUTE := Color("b7c0e6")
const BUTTER := Color("ffd96a")
const CORAL := Color("ff9e7a")
const MINT := Color("8fe3c0")
const LILAC := Color("c7b3ff")
const DANGER := Color("ff4f5e")

const FONT_PATH := "res://assets/fonts/Nunito.ttf"


static func font(weight: int = 800) -> Font:
	var f := FontVariation.new()
	f.base_font = load(FONT_PATH)
	f.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): weight}
	return f


## A rounded box with an ink border and a hard drop shadow below.
static func box(bg: Color, border: Color = INK, width: int = 3, radius: int = 14, drop: int = 4) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(width)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	if drop > 0:
		sb.shadow_color = Color(INK, 0.9)
		sb.shadow_size = 0
		sb.shadow_offset = Vector2(0, drop)
	sb.anti_aliasing = true
	return sb


static func build() -> Theme:
	var t := Theme.new()
	t.default_font = font(700)
	t.default_font_size = 18

	t.set_color(&"font_color", &"Label", CREAM)
	t.set_color(&"font_outline_color", &"Label", INK)

	# Buttons (and everything that looks like one).
	for type: StringName in [&"Button", &"OptionButton", &"MenuButton"]:
		t.set_font(&"font", type, font(800))
		t.set_stylebox(&"normal", type, box(BUTTER))
		t.set_stylebox(&"hover", type, box(BUTTER.lightened(0.25)))
		var pressed := box(CORAL, INK, 3, 14, 1)
		pressed.content_margin_top = 11
		pressed.content_margin_bottom = 5
		t.set_stylebox(&"pressed", type, pressed)
		t.set_stylebox(&"hover_pressed", type, pressed)
		t.set_stylebox(&"disabled", type, box(Color("5a6390"), Color("3a4270"), 3, 14, 2))
		var focus := box(Color(0, 0, 0, 0), CREAM, 3, 16, 0)
		focus.expand_margin_left = 3
		focus.expand_margin_right = 3
		focus.expand_margin_top = 3
		focus.expand_margin_bottom = 3
		t.set_stylebox(&"focus", type, focus)
		for c: StringName in [&"font_color", &"font_hover_color", &"font_pressed_color", &"font_hover_pressed_color", &"font_focus_color"]:
			t.set_color(c, type, INK)
		t.set_color(&"font_disabled_color", type, Color("aab2d8"))
	t.set_constant(&"h_separation", &"Button", 8)

	# Cards.
	var card := box(CARD, INK, 3, 20, 6)
	card.set_content_margin_all(18)
	t.set_stylebox(&"panel", &"PanelContainer", card)
	t.set_stylebox(&"panel", &"Panel", card)

	# Popups, tooltips, the option list.
	var pop := box(CARD_DEEP, INK, 3, 12, 4)
	pop.set_content_margin_all(8)
	t.set_stylebox(&"panel", &"PopupMenu", pop)
	t.set_stylebox(&"hover", &"PopupMenu", box(BUTTER, BUTTER, 0, 8, 0))
	t.set_color(&"font_color", &"PopupMenu", CREAM)
	t.set_color(&"font_hover_color", &"PopupMenu", INK)
	t.set_color(&"font_disabled_color", &"PopupMenu", Color("6f78a8"))
	t.set_font(&"font", &"PopupMenu", font(700))
	var tip := box(CREAM, INK, 2, 8, 3)
	tip.set_content_margin_all(8)
	t.set_stylebox(&"panel", &"TooltipPanel", tip)
	t.set_color(&"font_color", &"TooltipLabel", INK)

	# Sliders and bars.
	var track := box(CARD_DEEP, INK, 2, 8, 0)
	track.content_margin_top = 4
	track.content_margin_bottom = 4
	t.set_stylebox(&"slider", &"HSlider", track)
	var fill := box(MINT, INK, 2, 8, 0)
	fill.content_margin_top = 4
	fill.content_margin_bottom = 4
	t.set_stylebox(&"grabber_area", &"HSlider", fill)
	t.set_stylebox(&"grabber_area_highlight", &"HSlider", fill)
	t.set_stylebox(&"background", &"ProgressBar", track)
	t.set_stylebox(&"fill", &"ProgressBar", fill)
	t.set_color(&"font_color", &"ProgressBar", INK)

	# Scroll bars: a slim butter thumb.
	for sb_type: StringName in [&"VScrollBar", &"HScrollBar"]:
		var lane := box(Color(CARD_DEEP, 0.6), Color(0, 0, 0, 0), 0, 6, 0)
		lane.set_content_margin_all(4)
		t.set_stylebox(&"scroll", sb_type, lane)
		for g: StringName in [&"grabber", &"grabber_highlight", &"grabber_pressed"]:
			var thumb := box(BUTTER if g != &"grabber" else Color(BUTTER, 0.7), INK, 2, 6, 0)
			thumb.set_content_margin_all(3)
			t.set_stylebox(g, sb_type, thumb)

	# Text fields.
	var field := box(CARD_DEEP, INK, 2, 10, 0)
	t.set_stylebox(&"normal", &"LineEdit", field)
	t.set_stylebox(&"focus", &"LineEdit", box(CARD_DEEP, BUTTER, 2, 10, 0))
	t.set_color(&"font_color", &"LineEdit", CREAM)
	# Switches: a pill with a knob, drawn here (no image files).
	for st: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed", &"disabled", &"focus"]:
		t.set_stylebox(st, &"CheckButton", StyleBoxEmpty.new())
	for s: Array in [[&"checked", true, false], [&"checked_mirrored", true, false], [&"unchecked", false, false], [&"unchecked_mirrored", false, false], [&"checked_disabled", true, true], [&"unchecked_disabled", false, true]]:
		t.set_icon(s[0], &"CheckButton", switch_icon(s[1], s[2]))
	t.set_color(&"font_color", &"CheckBox", CREAM)
	t.set_color(&"font_hover_color", &"CheckBox", BUTTER)
	t.set_color(&"font_pressed_color", &"CheckBox", CREAM)
	t.set_color(&"font_focus_color", &"CheckBox", BUTTER)
	return t



## A switch picture: a rounded pill (mint when on) with a cream knob.
static func switch_icon(on: bool, disabled: bool) -> ImageTexture:
	var w: int = 64
	var h: int = 34
	var img := Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
	var r: float = h * 0.5 - 1.0
	var pill: Color = (MINT if on else Color("3a4270"))
	if disabled:
		pill = Color(pill, 0.4)
	var knob_x: float = (w - h * 0.5) if on else h * 0.5
	for y: int in h:
		for x: int in w:
			var p := Vector2(x + 0.5, y + 0.5)
			# Distance to the pill (a capsule between the two end centres).
			var cx: float = clampf(p.x, h * 0.5, w - h * 0.5)
			var d: float = p.distance_to(Vector2(cx, h * 0.5)) - r
			var c := Color(0, 0, 0, 0)
			if d < 0.5:
				c = INK
				c.a = clampf(0.5 - d, 0.0, 1.0)
			if d < -2.5:
				c = INK.lerp(pill, clampf(-2.5 - d, 0.0, 1.0))
			var kd: float = p.distance_to(Vector2(knob_x, h * 0.5)) - (r - 5.0)
			if kd < 0.5:
				c = c.lerp(CREAM if not disabled else Color("8f96bb"), clampf(0.5 - kd, 0.0, 1.0))
			img.set_pixel(x, y, c)
	return ImageTexture.create_from_image(img)

## A section heading: small caps in the muted colour.
static func heading(text: String) -> Label:
	var l := Label.new()
	l.text = text.to_upper()
	l.add_theme_font_override(&"font", font(900))
	l.add_theme_font_size_override(&"font_size", 14)
	l.add_theme_color_override(&"font_color", MUTE)
	return l


## A big title with a thick ink outline.
static func title(text: String, size: int, color: Color = BUTTER) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override(&"font", font(900))
	l.add_theme_font_size_override(&"font_size", size)
	l.add_theme_color_override(&"font_color", color)
	l.add_theme_constant_override(&"outline_size", maxi(6, size / 6))
	l.add_theme_color_override(&"font_outline_color", INK)
	return l


## A card (PanelContainer) holding a column; returns the column.
static func card(parent: Control, heading_text: String = "", bg: Color = CARD) -> VBoxContainer:
	var p := PanelContainer.new()
	if bg != CARD:
		var sb := box(bg, INK, 3, 20, 6)
		sb.set_content_margin_all(18)
		p.add_theme_stylebox_override(&"panel", sb)
	parent.add_child(p)
	var col := VBoxContainer.new()
	col.add_theme_constant_override(&"separation", 10)
	p.add_child(col)
	if not heading_text.is_empty():
		col.add_child(heading(heading_text))
	return col


## A button in a given fill colour (the theme's butter is the default).
static func tint_button(b: Button, bg: Color) -> void:
	b.add_theme_stylebox_override(&"normal", box(bg))
	b.add_theme_stylebox_override(&"hover", box(bg.lightened(0.25)))


## Menu buttons (as in Please Stay Dead): dark glass with a butter rim that
## lights up on hover / focus; the primary one is a big filled call to action.
static func menu_button(b: Button, primary: bool = false, font_size: int = 20) -> void:
	var bg: Color = BUTTER if primary else Color(CARD_DEEP, 0.78)
	var rim: Color = INK if primary else Color(BUTTER, 0.55)
	var normal := box(bg, rim, 3 if primary else 2, 16, 5 if primary else 0)
	normal.content_margin_top = 10
	normal.content_margin_bottom = 10
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = bg.lightened(0.2) if primary else Color(NIGHT, 0.9)
	hover.border_color = INK if primary else BUTTER
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = CORAL if primary else Color(CARD_DEEP, 0.95)
	pressed.shadow_offset = Vector2(0, 1)
	var focus := box(Color(0, 0, 0, 0), CREAM, 3, 18, 0)
	focus.set_expand_margin_all(3)
	for s: Array in [[&"normal", normal], [&"hover", hover], [&"pressed", pressed], [&"hover_pressed", pressed], [&"focus", focus]]:
		b.add_theme_stylebox_override(s[0], s[1])
	var dis := normal.duplicate() as StyleBoxFlat
	dis.bg_color = Color(bg, 0.35)
	dis.border_color = Color(rim, 0.25)
	b.add_theme_stylebox_override(&"disabled", dis)
	b.add_theme_font_size_override(&"font_size", font_size)
	b.add_theme_font_override(&"font", font(900 if primary else 800))
	var text: Color = INK if primary else CREAM
	for c: StringName in [&"font_color", &"font_focus_color", &"font_pressed_color", &"font_hover_pressed_color"]:
		b.add_theme_color_override(c, text)
	b.add_theme_color_override(&"font_hover_color", INK if primary else BUTTER)
	b.add_theme_color_override(&"font_disabled_color", Color(MUTE, 0.45))


## A plain text link (bottom of the menu).
static func link_button(b: Button) -> void:
	b.flat = true
	b.add_theme_font_size_override(&"font_size", 16)
	b.add_theme_color_override(&"font_color", MUTE)
	for c: StringName in [&"font_hover_color", &"font_focus_color", &"font_pressed_color"]:
		b.add_theme_color_override(c, BUTTER)


## Frosted glass under a panel: the screen behind blurred, tinted indigo.
static func glass(p: PanelContainer, margin: int = 18) -> void:
	var sb := box(Color(CARD_DEEP, 0.55), Color(BUTTER, 0.35), 2, 18, 0)
	sb.set_content_margin_all(margin)
	p.add_theme_stylebox_override(&"panel", sb)
	var m := ShaderMaterial.new()
	m.shader = load("res://assets/shaders/backdrop_blur.gdshader")
	p.material = m
