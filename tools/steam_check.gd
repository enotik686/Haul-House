extends SceneTree
## Dev tool: checks that GodotSteam loads, Steam initializes, a friends-only
## lobby can be created and hosted over SteamMultiplayerPeer, and the save
## round-trips through Steam Cloud. Needs the Steam client and a window:
##   godot --path . -s res://tools/steam_check.gd
func _initialize() -> void:
	await process_frame
	var ss: Node = root.get_node(^"SteamService")
	print("singleton=", Engine.has_singleton("Steam"), " available=", ss.get(&"available"), " id=", ss.get(&"steam_id"), " name=", ss.call(&"player_name"))
	if ss.get(&"available"):
		var bus: Node = root.get_node(^"EventBus")
		ss.call(&"create_lobby")
		var t := 0.0
		var got: Array = []
		bus.steam_lobby_created.connect(func(id: int) -> void: got.append(id))
		bus.steam_lobby_failed.connect(func() -> void: got.append(-1))
		while got.is_empty() and t < 10.0:
			await process_frame
			t += 1.0 / 60.0
		print("lobby=", got, " members=", ss.call(&"lobby_members"), " net_online=", root.get_node(^"NetService").call(&"is_online"), " host=", root.get_node(^"NetService").call(&"is_host"))
		ss.call(&"on_save_written", "user://save.json")
		print("cloud_save_len=", (ss.call(&"read_cloud_save") as String).length())
		ss.call(&"leave_lobby")
	quit()
