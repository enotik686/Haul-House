extends Node
## Thin wrapper over GodotSteam (Phase 6). Every call is a no-op when the
## Steam singleton or client is absent, so the editor and tests run without Steam.

var available: bool = false


func _ready() -> void:
	available = Engine.has_singleton("Steam")


func unlock_achievement(_id: String) -> void:
	if not available:
		return


func set_rich_presence(_key: String, _value: String) -> void:
	if not available:
		return


func on_save_written(_path: String) -> void:
	if not available:
		return
