extends Node
## Multiplayer transport behind one API: ENet (host/join by address, used for
## the local two-client test) or Steam P2P via GodotSteam's SteamMultiplayerPeer
## inside a Steam lobby (host_steam / join_steam).
##
## Every message goes through one pair of RPCs and, on arrival, waits in a
## queue for `latency_ms` (+- `jitter_ms`) before delivery. That simulates a
## real connection on one PC. Reliable messages from one sender keep their
## order; unreliable ones may overtake each other, like real packets.
##
## Lifecycle goes out on EventBus (net_*); data arrives via `received`.

signal received(from: int, kind: StringName, data: Variant)

const DEFAULT_PORT: int = 24680
const MAX_CLIENTS: int = 3

## Artificial one-way delay added to every received message.
var latency_ms: float = 0.0
var jitter_ms: float = 0.0

var _queue: Array[Array] = []
## sender id -> deliver time (usec) of its last reliable message
var _last_reliable: Dictionary[int, int] = {}
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	multiplayer.peer_connected.connect(func(id: int) -> void: EventBus.net_peer_joined.emit(id))
	multiplayer.peer_disconnected.connect(func(id: int) -> void: EventBus.net_peer_left.emit(id))
	multiplayer.connected_to_server.connect(func() -> void: EventBus.net_connected.emit())
	multiplayer.connection_failed.connect(_on_failed)
	multiplayer.server_disconnected.connect(_on_server_gone)


func host(port: int = DEFAULT_PORT) -> Error:
	close()
	var peer := ENetMultiplayerPeer.new()
	var err: Error = peer.create_server(port, MAX_CLIENTS)
	if err == OK:
		multiplayer.multiplayer_peer = peer
	return err


## Hosts over Steam P2P inside an existing Steam lobby (we own it).
func host_steam(lobby_id: int) -> Error:
	return _steam_peer(&"host_with_lobby", lobby_id)


## Joins the owner of a Steam lobby we are a member of.
func join_steam(lobby_id: int) -> Error:
	return _steam_peer(&"connect_to_lobby", lobby_id)


func _steam_peer(method: StringName, lobby_id: int) -> Error:
	close()
	if not ClassDB.class_exists(&"SteamMultiplayerPeer") or not SteamService.available:
		return ERR_UNAVAILABLE
	# Created dynamically: no script depends on the GodotSteam extension.
	var peer: MultiplayerPeer = ClassDB.instantiate(&"SteamMultiplayerPeer")
	var err: Error = peer.call(method, lobby_id)
	if err == OK:
		multiplayer.multiplayer_peer = peer
	return err


func join(address: String, port: int = DEFAULT_PORT) -> Error:
	close()
	var peer := ENetMultiplayerPeer.new()
	var err: Error = peer.create_client(address, port)
	if err == OK:
		multiplayer.multiplayer_peer = peer
	return err


func close() -> void:
	if multiplayer.multiplayer_peer != null and not multiplayer.multiplayer_peer is OfflineMultiplayerPeer:
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	_queue.clear()
	_last_reliable.clear()


func is_online() -> bool:
	var p: MultiplayerPeer = multiplayer.multiplayer_peer
	return p != null and not p is OfflineMultiplayerPeer \
		and p.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED


func is_host() -> bool:
	return is_online() and multiplayer.is_server()


func my_id() -> int:
	return multiplayer.get_unique_id()


## All peers in the session, host first, then clients by id.
func peer_ids() -> PackedInt32Array:
	if not is_online():
		return PackedInt32Array()
	# The host is always id 1, the smallest, so sorting puts it first.
	var all: Array = Array(multiplayer.get_peers())
	all.append(my_id())
	all.sort()
	return PackedInt32Array(all)


## Sends to one peer, or to everyone else when `to` is 0.
func send(to: int, kind: StringName, data: Variant, reliable: bool) -> void:
	if not is_online():
		return
	if to == 0:
		if reliable:
			_recv_reliable.rpc(kind, data)
		else:
			_recv_unreliable.rpc(kind, data)
	elif reliable:
		_recv_reliable.rpc_id(to, kind, data)
	else:
		_recv_unreliable.rpc_id(to, kind, data)


## Seconds on a monotonic clock, for timestamps in messages.
func now() -> float:
	return Time.get_ticks_usec() / 1000000.0


@rpc("any_peer", "call_remote", "reliable")
func _recv_reliable(kind: StringName, data: Variant) -> void:
	_enqueue(multiplayer.get_remote_sender_id(), kind, data, true)


@rpc("any_peer", "call_remote", "unreliable")
func _recv_unreliable(kind: StringName, data: Variant) -> void:
	_enqueue(multiplayer.get_remote_sender_id(), kind, data, false)


func _enqueue(from: int, kind: StringName, data: Variant, reliable: bool) -> void:
	var delay_us: int = roundi(maxf(0.0, latency_ms + _rng.randf_range(-jitter_ms, jitter_ms)) * 1000.0)
	var at: int = Time.get_ticks_usec() + delay_us
	if reliable:
		# Reliable delivery is ordered: never before the previous one.
		at = maxi(at, _last_reliable.get(from, 0))
		_last_reliable[from] = at
	_queue.append([at, from, kind, data])


func _process(_delta: float) -> void:
	if _queue.is_empty():
		return
	var t: int = Time.get_ticks_usec()
	var due: Array[Array] = []
	var keep: Array[Array] = []
	for q: Array in _queue:
		if q[0] <= t:
			due.append(q)
		else:
			keep.append(q)
	if due.is_empty():
		return
	_queue = keep
	due.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for q: Array in due:
		received.emit(q[1], q[2], q[3])


func _on_failed() -> void:
	close()
	EventBus.net_failed.emit()


func _on_server_gone() -> void:
	close()
	EventBus.net_closed.emit()
