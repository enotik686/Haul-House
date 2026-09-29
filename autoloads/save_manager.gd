extends Node
## Loads and writes the single progression file. JSON, versioned via SaveData.

const SAVE_PATH: String = "user://save.json"

var data: SaveData = SaveData.new()
## Week report of the last recorded shift (see Company.record_shift).
var last_report: Dictionary = {}


func _ready() -> void:
	load_game()


func load_game() -> void:
	var text: String = ""
	if FileAccess.file_exists(SAVE_PATH):
		text = FileAccess.get_file_as_string(SAVE_PATH)
	else:
		# New PC or reinstall: take the Steam Cloud copy if there is one.
		text = SteamService.read_cloud_save()
	if text.is_empty():
		data = SaveData.new()
		return
	var parsed: Variant = JSON.parse_string(text)
	if parsed is Dictionary:
		data = SaveData.from_dict(parsed)
	else:
		push_warning("Save file is corrupt, starting fresh: " + SAVE_PATH)
		data = SaveData.new()


func save_game() -> void:
	var file: FileAccess = FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if file == null:
		push_error("Cannot write save: %s" % error_string(FileAccess.get_open_error()))
		return
	file.store_string(JSON.stringify(data.to_dict(), "\t"))
	# Steam Cloud sync hook, no-op without Steam.
	SteamService.on_save_written(SAVE_PATH)


## The company view of the save (week, rent, shop).
func company() -> Company:
	return Company.new(data, GameManager.catalog)


## Books a shift: money, best score, the week and its rent. Keeps the report.
func record_shift(result: ShiftResult) -> void:
	last_report = company().record_shift(result)
	save_game()
