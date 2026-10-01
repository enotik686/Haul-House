class_name ScreenLabels
extends Control
## Crisp floating text. The diorama's tilt-shift blur (and the 3D outline)
## smears every Label3D off the focus plane, so names, speech, hints, pings and
## popups are drawn here instead: each billboard Label3D under `root` is
## mirrored by a 2D Label at its projected position (same text, colour, alpha,
## outline; size from its world height and the distance) and the 3D one is made
## invisible. Labels on walls (not billboards) stay in the scene. A Label3D with
## the meta "keep_3d" is left alone.

## How often (s) the scene is searched for new labels.
const SCAN_EVERY: float = 0.25
const MIN_PX: int = 12
const MAX_PX: int = 56

var root: Node
var _scan: float = 0.0
## Label3D -> Label
var _pairs: Dictionary = {}


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	if root == null or not is_instance_valid(root):
		return
	_scan -= delta
	if _scan <= 0.0:
		_scan = SCAN_EVERY
		for n: Node in root.find_children("*", "Label3D", true, false):
			var l3: Label3D = n
			if l3.billboard == BaseMaterial3D.BILLBOARD_DISABLED or l3.has_meta(&"keep_3d") or _pairs.has(l3):
				continue
			var l := Label.new()
			l.mouse_filter = Control.MOUSE_FILTER_IGNORE
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			add_child(l)
			_pairs[l3] = l
	var cam: Camera3D = get_viewport().get_camera_3d()
	var vp_h: float = get_viewport_rect().size.y
	for l3: Variant in _pairs.keys():
		var l: Label = _pairs[l3]
		if not is_instance_valid(l3):
			l.queue_free()
			_pairs.erase(l3)
			continue
		var src: Label3D = l3
		src.transparency = 1.0
		var p: Vector3 = src.global_position
		var shown: bool = cam != null and src.is_visible_in_tree() and not src.text.is_empty() and not cam.is_position_behind(p)
		l.visible = shown
		if not shown:
			continue
		var dist: float = maxf(0.1, cam.global_position.distance_to(p))
		var world_per_px: float = 2.0 * dist * tan(deg_to_rad(cam.fov) * 0.5) / vp_h
		var px: int = clampi(roundi(src.font_size * src.pixel_size / world_per_px), MIN_PX, MAX_PX)
		var scale_k: float = float(px) / maxf(1.0, float(src.font_size))
		l.text = src.text
		l.add_theme_font_size_override(&"font_size", px)
		l.add_theme_font_override(&"font", src.font if src.font != null else UiTheme.font(800))
		l.add_theme_color_override(&"font_color", src.modulate)
		l.add_theme_constant_override(&"outline_size", maxi(4, roundi(src.outline_size * scale_k)))
		l.add_theme_color_override(&"font_outline_color", Color(0.03, 0.03, 0.08, src.modulate.a * 0.9))
		if src.autowrap_mode != TextServer.AUTOWRAP_OFF and src.width > 0.0:
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			l.custom_minimum_size.x = src.width * src.pixel_size / world_per_px
		else:
			l.autowrap_mode = TextServer.AUTOWRAP_OFF
			l.custom_minimum_size.x = 0.0
		l.reset_size()
		l.position = (cam.unproject_position(p) - l.size * 0.5).round()
