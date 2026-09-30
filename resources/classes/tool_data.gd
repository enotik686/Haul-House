class_name ToolData
extends Resource
## A tool a mover brings into the house. Every tool has an upside and a price in
## noise or speed. Multipliers are 1.0 = no change.

@export var id: StringName = &""
@export var display_name: String = ""
@export var description: String = ""
@export var icon: Texture2D
## Placeholder look on the van rack and in hands until icons exist.
@export var color: Color = Color(0.8, 0.8, 0.85)
@export var shop_price: int = 100

@export_group("Effects")
@export var speed_mul: float = 1.0
@export var step_noise_mul: float = 1.0
@export var drag_noise_mul: float = 1.0
@export var light_radius_mul: float = 1.0
@export var grip_break_mul: float = 1.0
## Speed multiplier on stairs (a cart does not climb well).
@export var stairs_speed_mul: float = 1.0
## Radio: your voice reaches every player in the house, walls or not...
## Rope: an item let go at a throw window goes down on the rope, slowly,
## quietly and in one piece.
@export var rope: bool = false
@export var voice_everywhere: bool = false
## ...but the monster hears it more (x MonsterData.voice_noise_per_sec, and a
## minimum for monsters that normally ignore voice).
@export var voice_noise_mul: float = 1.0
@export var voice_noise_min_per_sec: float = 0.0


## Effects of several tools at once: multipliers multiply, a radio is a radio,
## the strongest voice-noise minimum counts. Returns null for no tools.
static func combine(tools: Array[ToolData]) -> ToolData:
	if tools.is_empty():
		return null
	if tools.size() == 1:
		return tools[0]
	var t := ToolData.new()
	var ids: PackedStringArray = []
	for x: ToolData in tools:
		ids.append(String(x.id))
		t.speed_mul *= x.speed_mul
		t.step_noise_mul *= x.step_noise_mul
		t.drag_noise_mul *= x.drag_noise_mul
		t.light_radius_mul *= x.light_radius_mul
		t.grip_break_mul *= x.grip_break_mul
		t.stairs_speed_mul *= x.stairs_speed_mul
		t.voice_everywhere = t.voice_everywhere or x.voice_everywhere
		t.rope = t.rope or x.rope
		t.voice_noise_mul *= x.voice_noise_mul
		t.voice_noise_min_per_sec = maxf(t.voice_noise_min_per_sec, x.voice_noise_min_per_sec)
	t.id = StringName("+".join(ids))
	t.display_name = " + ".join(ids)
	return t
