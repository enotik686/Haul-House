extends SceneTree
## Headless test runner. Finds res://tests/test_*.gd, runs every test_* method
## and exits with code 1 on any failure.
##
## Run: godot --headless --path . -s res://tests/run_tests.gd

const TESTS_DIR: String = "res://tests"


## Game scripts whose parse error would otherwise make tests loop forever on
## half-loaded classes: checked first, the run stops at once if one is broken.
const CORE: PackedStringArray = ["res://scripts/carry.gd", "res://scripts/monster.gd", "res://scripts/house.gd",
	"res://scripts/bot.gd", "res://scripts/nav_graph.gd", "res://scripts/walk_surfaces.gd", "res://scripts/replay.gd",
	"res://scripts/net/net_shift.gd", "res://scripts/house_events.gd"]


func _initialize() -> void:
	for path: String in CORE:
		var s: GDScript = load(path) as GDScript
		if s == null or not s.can_instantiate():
			print("FAIL %s does not compile" % path)
			print("0 tests, 1 failures")
			quit(1)
			return
	var total: int = 0
	var failed: PackedStringArray = PackedStringArray()
	for file_name: String in _test_files():
		var script: GDScript = load(TESTS_DIR.path_join(file_name)) as GDScript
		if script == null or not script.can_instantiate():
			failed.append("%s: cannot load" % file_name)
			continue
		var case: TestCase = script.new() as TestCase
		if case == null:
			failed.append("%s: does not extend TestCase" % file_name)
			continue
		for method: Dictionary in script.get_script_method_list():
			var method_name: String = method["name"]
			if not method_name.begins_with("test_"):
				continue
			total += 1
			case.current_test = "%s::%s" % [file_name.get_basename(), method_name]
			var before: int = case.failures.size()
			case.call(method_name)
			print("%s %s" % ["ok  " if case.failures.size() == before else "FAIL", case.current_test])
		failed.append_array(case.failures)

	print("")
	for line: String in failed:
		printerr("  " + line)
	print("%d tests, %d failures" % [total, failed.size()])
	quit(1 if failed.size() > 0 else 0)


func _test_files() -> PackedStringArray:
	var result: PackedStringArray = PackedStringArray()
	for file_name: String in DirAccess.get_files_at(TESTS_DIR):
		if file_name.begins_with("test_") and file_name.ends_with(".gd") and file_name != "test_case.gd":
			result.append(file_name)
	result.sort()
	return result
