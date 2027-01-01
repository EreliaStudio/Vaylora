class_name VoxelClient
extends Node
## Multiplayer client for a `VoxelWorld` supplied by the authoritative server. Performs the pack-hash handshake,
## applies streamed chunk volumes (`supply_chunk_volume`), requests missing chunks, buffers
## and applies authoritative edit broadcasts (also for unloaded chunks via `chunk_loaded`),
## relays player states/events, and (by default) registers remote players as extra stream
## observers so chunks stream around every visible player. Connects to any `VoxelServer` endpoint
## (`host:port`) regardless of how the game chose to run that server process.

signal joined(info: Dictionary)
signal rejected(info: Dictionary)
signal disconnected(reason: String)
signal connection_failed
signal players_changed(players: Dictionary)
signal player_joined(info: Dictionary)
signal player_left(peer_id: int)
signal player_updated(info: Dictionary)
## Authoritative state of this client's own player, pushed by the server (used for
## prediction reconciliation: compare with the locally predicted player, correct if needed).
signal local_player_state_updated(state: Dictionary)
signal game_ready(meta: Dictionary)
signal event_received(event_name: String, data: Variant, sender_peer: int)
signal message_received(kind: String, data: Variant)
signal chunk_received(coord: Vector3i)
signal edit_received(edits: Array, revision: int)
signal edit_requested(edits: Array)
signal server_message(kind: String, payload: Variant)
## Emitted when the server switches this client to another world (portal/game logic).
signal world_changed(info: Dictionary)
signal world_switch_rejected(reason: String, data: Dictionary)

const PROTOCOL_VERSION := 1
const MAX_PENDING_REQUESTS := 2048

var world: VoxelWorld
var pack_hash: String = ""
var player_name: String = "Player"
var protocol_version: int = PROTOCOL_VERSION
## Extra fields merged into the hello payload (position, skin, party, capabilities...).
var join_data: Dictionary = {}
var auto_remote_observers: bool = true

var _running: bool = false
var _joining: bool = false
var _joined_flag: bool = false
var _channel: VoxelNetworkChannel
var _peer: ENetMultiplayerPeer
var _tree: SceneTree
var _host: String = "127.0.0.1"
var _port: int = 7777
var _local_peer_id: int = 0
var _welcome: Dictionary = {}
var _spawn: Vector3 = Vector3.ZERO
var _players: Dictionary = {}
var _pending_requests: Array = []
var _pending_set: Dictionary = {}
var _edit_buffer: Dictionary = {}
var _last_revision: int = 0
var _server_game_ready: bool = false
var _world_bound: bool = false
var _remote_observer_ids: Dictionary = {}
var _local_player_state: Dictionary = {}
var _chunks_received: int = 0
var _edits_received: int = 0
var _requests_sent: int = 0
var _rejected_info: Dictionary = {}
var _active_world_id: String = "default"
var _known_worlds: Array = []
var _world_infos: Array = []


func _ready() -> void:
	set_process(true)


## Starts connecting to `host:port`. `p_pack_hash` is checked by the server (defaults to the
## current `pack_hash` property). Options: name, join_data, pack_hash.
func start(host: String, port: int, p_options: Dictionary = {}) -> bool:
	if _running:
		stop()
	_tree = get_tree()
	if _tree == null:
		return false
	_host = host
	_port = port
	player_name = str(p_options.get("name", player_name))
	if p_options.has("pack_hash"):
		pack_hash = str(p_options["pack_hash"])
	if p_options.has("join_data") and p_options["join_data"] is Dictionary:
		join_data = (p_options["join_data"] as Dictionary).duplicate(true)
	_bind_world()
	_channel = VoxelNetworkChannel.ensure(_tree)
	if not _channel.s2c_received.is_connected(_on_s2c):
		_channel.s2c_received.connect(_on_s2c)
	_peer = ENetMultiplayerPeer.new()
	var err := _peer.create_client(_host, _port)
	if err != OK:
		_peer = null
		_unbind_world()
		connection_failed.emit()
		return false
	var api := _channel.get_multiplayer()
	api.set_multiplayer_peer(_peer)
	if not api.connected_to_server.is_connected(_on_connected_to_server):
		api.connected_to_server.connect(_on_connected_to_server)
	if not api.connection_failed.is_connected(_on_connection_failed):
		api.connection_failed.connect(_on_connection_failed)
	if not api.server_disconnected.is_connected(_on_server_disconnected):
		api.server_disconnected.connect(_on_server_disconnected)
	_running = true
	_joining = true
	_joined_flag = false
	_local_peer_id = 0
	_welcome = {}
	_players.clear()
	_local_player_state = {}
	_pending_requests.clear()
	_pending_set.clear()
	_edit_buffer.clear()
	_last_revision = 0
	_server_game_ready = false
	_rejected_info = {}
	_active_world_id = str(join_data.get("world_id", "default"))
	_known_worlds = []
	_world_infos = []
	_chunks_received = 0
	_edits_received = 0
	_requests_sent = 0
	_queue_existing_wanted()
	return true


func stop(reason: String = "") -> void:
	if not _running:
		return
	var was_joined := _joined_flag
	_shutdown_transport()
	if was_joined and not reason.is_empty():
		disconnected.emit(reason)


func _shutdown_transport() -> void:
	_running = false
	_joining = false
	_joined_flag = false
	if _channel != null:
		if _channel.s2c_received.is_connected(_on_s2c):
			_channel.s2c_received.disconnect(_on_s2c)
		var api := _channel.get_multiplayer()
		if api != null:
			if api.connected_to_server.is_connected(_on_connected_to_server):
				api.connected_to_server.disconnect(_on_connected_to_server)
			if api.connection_failed.is_connected(_on_connection_failed):
				api.connection_failed.disconnect(_on_connection_failed)
			if api.server_disconnected.is_connected(_on_server_disconnected):
				api.server_disconnected.disconnect(_on_server_disconnected)
			if api.has_multiplayer_peer():
				api.set_multiplayer_peer(null)
	if _peer != null:
		_peer.close()
		_peer = null
	_remove_remote_observers()
	_unbind_world()
	_players.clear()
	_pending_requests.clear()
	_pending_set.clear()
	_edit_buffer.clear()
	_joined_flag = false
	_joining = false


func _bind_world() -> void:
	if _world_bound or world == null:
		return
	if not world.chunk_requested.is_connected(_on_chunk_requested):
		world.chunk_requested.connect(_on_chunk_requested)
	if not world.chunk_loaded.is_connected(_on_chunk_loaded):
		world.chunk_loaded.connect(_on_chunk_loaded)
	_world_bound = true


func _unbind_world() -> void:
	if not _world_bound or world == null:
		return
	if world.chunk_requested.is_connected(_on_chunk_requested):
		world.chunk_requested.disconnect(_on_chunk_requested)
	if world.chunk_loaded.is_connected(_on_chunk_loaded):
		world.chunk_loaded.disconnect(_on_chunk_loaded)
	_world_bound = false


# ---------------------------------------------------------------------------
# Queries
# ---------------------------------------------------------------------------

func is_running() -> bool:
	return _running


func is_joining() -> bool:
	return _joining


func is_joined() -> bool:
	return _joined_flag


func get_local_peer_id() -> int:
	return _local_peer_id


func get_welcome() -> Dictionary:
	return _welcome.duplicate(true)


func get_spawn() -> Vector3:
	return _spawn


func get_players() -> Dictionary:
	return _players.duplicate(true)


func get_player(peer_id: int) -> Dictionary:
	return (_players.get(peer_id, {}) as Dictionary).duplicate(true)


## Latest authoritative state sent by the server for this client's own player.
func get_local_player_state() -> Dictionary:
	return _local_player_state.duplicate(true)


func get_last_revision() -> int:
	return _last_revision


func get_rejected_info() -> Dictionary:
	return _rejected_info.duplicate(true)


func get_active_world_id() -> String:
	return _active_world_id


func get_known_worlds() -> Array:
	return _known_worlds.duplicate()


func get_world_infos() -> Array:
	return _world_infos.duplicate(true)


func get_world_info(world_id: String) -> Dictionary:
	for info_variant in _world_infos:
		if info_variant is Dictionary and str((info_variant as Dictionary).get("id", "")) == world_id:
			return (info_variant as Dictionary).duplicate(true)
	return {}


func get_pending_requests() -> int:
	return _pending_requests.size()


func get_stats() -> Dictionary:
	return {
		"running": _running,
		"joining": _joining,
		"joined": _joined_flag,
		"local_peer_id": _local_peer_id,
		"players": _players.size(),
		"chunks_received": _chunks_received,
		"edits_received": _edits_received,
		"requests_sent": _requests_sent,
		"pending_requests": _pending_requests.size(),
		"revision": _last_revision,
		"game_ready": _server_game_ready,
		"world_id": _active_world_id,
		"worlds": _known_worlds.size(),
	}


# ---------------------------------------------------------------------------
# Client actions
# ---------------------------------------------------------------------------

## Sends edit intents to the server. The client world is only mutated when the authoritative
## `chunk_edits` broadcast comes back (no client-side prediction by design).
func request_edits(edits: Array) -> bool:
	if not _joined_flag or edits.is_empty():
		return false
	var normalized: Array = []
	for variant in edits:
		if not (variant is Dictionary):
			continue
		var edit: Dictionary = variant
		if not edit.has("cell") or not edit.has("id"):
			continue
		normalized.append({
			"cell": edit["cell"],
			"id": int(edit["id"]),
			"turns": posmod(int(edit.get("turns", 0)), 4),
			"flip": bool(edit.get("flip", false)),
		})
	if normalized.is_empty():
		return false
	VoxelNetworkChannel.send_to_server(_channel, "edit_intent", {"edits": normalized}, true)
	edit_requested.emit(normalized.duplicate(true))
	return true


## Convenience for one voxel edit (same fields as `VoxelWorld.set_voxel_oriented`).
func request_voxel_edit(cell: Vector3i, id: int, turns: int = 0, flip: bool = false) -> bool:
	return request_edits([{"cell": cell, "id": id, "turns": turns, "flip": flip}])


## Sends the local player state. Unreliable-ordered by default (movement at 20 Hz);
## pass `reliable = true` for critical transitions (respawn, teleport, save snapshots).
## Sends a client-authored player state (legacy/client-authoritative games; ignored by
## default because `VoxelServer.server_authoritative_players` is true). Unreliable-ordered
## by default.
func send_player_state(state: Dictionary, reliable: bool = false) -> bool:
	if not _joined_flag:
		return false
	VoxelNetworkChannel.send_to_server(_channel, "player_state", state, reliable)
	return true


func send_event(event_name: String, data: Variant = null) -> bool:
	if not _joined_flag or event_name.is_empty():
		return false
	VoxelNetworkChannel.send_to_server(_channel, "event", {"name": event_name, "data": data}, true)
	return true


## Sends a custom application message to the server (`message_received` signal). Reliable by
## default; pass `reliable = false` for high-frequency state such as movement inputs.
func send_message(kind: String, data: Variant = null, reliable: bool = true) -> bool:
	if not _joined_flag or kind.is_empty():
		return false
	VoxelNetworkChannel.send_to_server(_channel, "message", {"kind": kind, "data": data}, reliable)
	return true


## Requests an authoritative switch to another registered world (optionally at a given
## position; otherwise the target world's spawn is used). The server answers with
## `world_changed` or `world_switch_rejected`.
func request_world_switch(world_id: String, position = null) -> bool:
	if not _joined_flag or world_id == "":
		return false
	var payload: Dictionary = {"world_id": world_id}
	if position is Vector3:
		payload["position"] = position
	VoxelNetworkChannel.send_to_server(_channel, "world_switch", payload, true)
	return true


# ---------------------------------------------------------------------------
# Transport / handshake callbacks
# ---------------------------------------------------------------------------

func _on_connected_to_server() -> void:
	if not _running:
		return
	var hello := join_data.duplicate(true)
	hello["protocol"] = protocol_version
	hello["pack_hash"] = pack_hash
	hello["name"] = player_name
	if not hello.has("position") and world != null and world.get_local_observer_enabled():
		# Local stream center is the best initial guess; the authoritative spawn comes back in
		# the welcome payload.
		hello["position"] = world.get_stream_center()
	VoxelNetworkChannel.send_to_server(_channel, "hello", hello, true)


func _on_connection_failed() -> void:
	if not _running:
		return
	_shutdown_transport()
	connection_failed.emit()


func _on_server_disconnected() -> void:
	if not _running:
		return
	var was_joined := _joined_flag
	_shutdown_transport()
	if was_joined:
		disconnected.emit("server_disconnected")


func _on_s2c(kind: String, payload: Variant) -> void:
	if not _running:
		return
	server_message.emit(kind, payload)
	match kind:
		"welcome":
			if payload is Dictionary and not _joined_flag:
				_handle_welcome(payload)
		"reject":
			if payload is Dictionary:
				_rejected_info = payload.duplicate(true)
				_shutdown_transport()
				rejected.emit(_rejected_info)
		"chunk":
			if _joined_flag and payload is Dictionary:
				_handle_chunk(payload)
		"chunk_edits":
			if _joined_flag and payload is Dictionary:
				_handle_chunk_edits(payload)
		"player_joined":
			if _joined_flag and payload is Dictionary:
				_add_remote_player(payload)
		"player_left":
			if _joined_flag and payload is Dictionary:
				_remove_remote_player(int(payload.get("id", 0)))
		"player_state":
			if _joined_flag and payload is Dictionary:
				var state_payload: Dictionary = payload
				if int(state_payload.get("id", 0)) == _local_peer_id:
					_local_player_state = state_payload.duplicate(true)
					local_player_state_updated.emit(state_payload.duplicate(true))
				else:
					_update_remote_player(state_payload)
		"event":
			if _joined_flag and payload is Dictionary:
				event_received.emit(str(payload.get("name", "")), payload.get("data"), int(payload.get("sender", 0)))
		"game_ready":
			if _joined_flag:
				_server_game_ready = true
				var meta: Dictionary = payload if payload is Dictionary else {}
				game_ready.emit(meta.duplicate(true))
		"world_changed":
			if _joined_flag and payload is Dictionary:
				_handle_world_changed(payload)
		"world_switch_rejected":
			if _joined_flag and payload is Dictionary:
				world_switch_rejected.emit(str(payload.get("reason", "rejected")), payload.duplicate(true))
		"message":
			if _joined_flag and payload is Dictionary:
				message_received.emit(str(payload.get("kind", "")), payload.get("data"))
		_:
			if _joined_flag:
				message_received.emit(kind, payload)


func _handle_welcome(payload: Dictionary) -> void:
	if int(payload.get("protocol", 0)) != protocol_version:
		_rejected_info = {"reason": "protocol_mismatch"}
		_shutdown_transport()
		rejected.emit(_rejected_info)
		return
	_welcome = payload.duplicate(true)
	_joined_flag = true
	_joining = false
	_local_peer_id = int(payload.get("peer_id", 0))
	_active_world_id = str(payload.get("world_id", "default"))
	var worlds_list = payload.get("worlds", [])
	_known_worlds = worlds_list.duplicate() if worlds_list is Array else [_active_world_id]
	var infos_list = payload.get("world_infos", [])
	_world_infos = infos_list.duplicate(true) if infos_list is Array else []
	_last_revision = int(payload.get("revision", 0))
	var world_info: Dictionary = payload.get("world", {})
	_apply_world_config(world_info)
	var existing = payload.get("players", [])
	_players.clear()
	if existing is Array:
		for info_variant in existing:
			if info_variant is Dictionary:
				var info: Dictionary = info_variant
				var id := int(info.get("id", 0))
				if id > 0 and id != _local_peer_id:
					_players[id] = info.duplicate(true)
	elif existing is Dictionary:
		for id in existing:
			if int(id) != _local_peer_id and existing[id] is Dictionary:
				_players[int(id)] = (existing[id] as Dictionary).duplicate(true)
	_sync_remote_observers()
	joined.emit(_welcome.duplicate(true))
	players_changed.emit(_players.duplicate(true))
	if bool(payload.get("game_ready", false)):
		_server_game_ready = true
		var meta: Dictionary = payload.get("game_ready_meta", {})
		game_ready.emit(meta.duplicate(true))


func _apply_world_config(world_info: Dictionary) -> void:
	if world_info.has("spawn") and world_info["spawn"] is Vector3:
		_spawn = world_info["spawn"]
	if world == null:
		return
	if world_info.has("seed"):
		world.set_seed(int(world_info["seed"]))
	if world_info.has("chunk_size"):
		world.set_chunk_size(int(world_info["chunk_size"]))
	if world_info.has("voxel_size"):
		world.set_voxel_size(float(world_info["voxel_size"]))
	if world_info.has("view_distance"):
		world.set_view_distance(int(world_info["view_distance"]))
	if world_info.has("vertical_radius"):
		world.set_vertical_radius(int(world_info["vertical_radius"]))


func _handle_world_changed(payload: Dictionary) -> void:
	_active_world_id = str(payload.get("world_id", "default"))
	var worlds_list = payload.get("worlds", [])
	if worlds_list is Array:
		_known_worlds = (worlds_list as Array).duplicate()
	var infos_list = payload.get("world_infos", [])
	if infos_list is Array:
		_world_infos = (infos_list as Array).duplicate(true)
	var world_info: Dictionary = payload.get("world", {})
	_pending_requests.clear()
	_pending_set.clear()
	_edit_buffer.clear()
	_last_revision = int(payload.get("revision", 0))
	_server_game_ready = bool(payload.get("game_ready", false))
	_apply_world_config(world_info)
	_local_player_state = {}
	if world != null:
		world.set_stream_center(_spawn)
		world.reload_content()
	var existing = payload.get("players", [])
	_players.clear()
	if existing is Array:
		for info_variant in existing:
			if info_variant is Dictionary:
				var info: Dictionary = info_variant
				var id := int(info.get("id", 0))
				if id > 0 and id != _local_peer_id:
					_players[id] = info.duplicate(true)
	elif existing is Dictionary:
		for id in existing:
			if int(id) != _local_peer_id and existing[id] is Dictionary:
				_players[int(id)] = (existing[id] as Dictionary).duplicate(true)
	_sync_remote_observers()
	_buffer_world_journal(payload.get("edits", []))
	_welcome["world_id"] = _active_world_id
	_welcome["world"] = world_info.duplicate(true)
	_welcome["worlds"] = _known_worlds.duplicate()
	_welcome["world_infos"] = _world_infos.duplicate(true)
	_welcome["revision"] = _last_revision
	_welcome["game_ready"] = _server_game_ready
	_welcome["game_ready_meta"] = (payload.get("game_ready_meta", {}) as Dictionary).duplicate(true)
	world_changed.emit(payload.duplicate(true))
	players_changed.emit(_players.duplicate(true))
	if _server_game_ready:
		var meta: Dictionary = payload.get("game_ready_meta", {})
		game_ready.emit(meta.duplicate(true))


func _buffer_world_journal(source) -> void:
	if not (source is Array) or world == null:
		return
	var chunk_size := world.get_chunk_size()
	for variant in source:
		if not (variant is Dictionary):
			continue
		var edit: Dictionary = variant
		if not edit.has("id"):
			continue
		var cell := Vector3i.ZERO
		var cell_value = edit.get("cell", null)
		if cell_value is Vector3i:
			cell = cell_value
		elif cell_value is Array and cell_value.size() >= 3:
			cell = Vector3i(int(cell_value[0]), int(cell_value[1]), int(cell_value[2]))
		else:
			continue
		var clean := {
			"cell": cell,
			"id": int(edit["id"]),
			"turns": posmod(int(edit.get("turns", 0)), 4),
			"flip": bool(edit.get("flip", false)),
		}
		var coord := Vector3i(floori(float(cell.x) / float(chunk_size)), floori(float(cell.y) / float(chunk_size)), floori(float(cell.z) / float(chunk_size)))
		if not _edit_buffer.has(coord):
			_edit_buffer[coord] = []
		(_edit_buffer[coord] as Array).append(clean)


func _process(_delta: float) -> void:
	if not _running or not _joined_flag:
		return
	var sent := 0
	while not _pending_requests.is_empty() and sent < 256:
		var coord: Vector3i = _pending_requests.pop_front()
		_pending_set.erase(coord)
		VoxelNetworkChannel.send_to_server(_channel, "chunk_request", {"coord": coord, "world_id": _active_world_id}, true)
		_requests_sent += 1
		sent += 1


# ---------------------------------------------------------------------------
# Chunk streaming
# ---------------------------------------------------------------------------

func _on_chunk_requested(coord: Vector3i) -> void:
	if not _running:
		return
	_enqueue_request(coord)


func _enqueue_request(coord: Vector3i) -> void:
	if _pending_set.has(coord) or _pending_requests.has(coord):
		return
	if _pending_requests.size() >= MAX_PENDING_REQUESTS:
		return
	_pending_set[coord] = true
	_pending_requests.append(coord)


## The world may already have computed its wanted chunks before the client was attached (or
## across a stop/start cycle). Queue every wanted chunk that is not loaded so the server
## receives those requests as soon as the handshake completes.
func _queue_existing_wanted() -> void:
	if world == null:
		return
	for coord in world.get_wanted_chunks():
		if not world.is_chunk_loaded(coord):
			_enqueue_request(coord)


func _on_chunk_loaded(coord: Vector3i) -> void:
	if _edit_buffer.has(coord):
		var edits: Array = _edit_buffer[coord]
		_edit_buffer.erase(coord)
		if not edits.is_empty() and world != null:
			world.apply_voxel_edits(edits)


func _handle_chunk(payload: Dictionary) -> void:
	if world == null:
		return
	var chunk_world := str(payload.get("world_id", ""))
	if chunk_world != "" and chunk_world != _active_world_id:
		return
	var coord_value = payload.get("coord", Vector3i.ZERO)
	if not (coord_value is Vector3i):
		return
	var coord: Vector3i = coord_value
	var ids: PackedInt32Array = payload.get("ids", PackedInt32Array())
	var orientations: PackedByteArray = payload.get("orientations", PackedByteArray())
	if world.supply_chunk_volume(coord, ids, orientations):
		_chunks_received += 1
		# Note: `_on_chunk_loaded` (triggered inside supply_chunk_volume) already replayed the
		# buffered edits for this chunk. If the chunk was supplied by other code later, the
		# same handler covers it.
		chunk_received.emit(coord)


func _handle_chunk_edits(payload: Dictionary) -> void:
	if world == null:
		return
	var edits_world := str(payload.get("world_id", ""))
	if edits_world != "" and edits_world != _active_world_id:
		return
	var revision := int(payload.get("revision", 0))
	if revision > _last_revision:
		_last_revision = revision
	var source = payload.get("edits", [])
	if not (source is Array):
		return
	var loaded_edits: Array = []
	var chunk_size := world.get_chunk_size()
	for variant in source:
		if not (variant is Dictionary):
			continue
		var edit: Dictionary = variant
		if not edit.has("cell") or not edit.has("id"):
			continue
		var cell: Vector3i = edit["cell"]
		var clean := {
			"cell": cell,
			"id": int(edit["id"]),
			"turns": posmod(int(edit.get("turns", 0)), 4),
			"flip": bool(edit.get("flip", false)),
		}
		var coord := Vector3i(floori(float(cell.x) / float(chunk_size)), floori(float(cell.y) / float(chunk_size)), floori(float(cell.z) / float(chunk_size)))
		if world.is_chunk_loaded(coord):
			loaded_edits.append(clean)
		else:
			if not _edit_buffer.has(coord):
				_edit_buffer[coord] = []
			(_edit_buffer[coord] as Array).append(clean)
	if not loaded_edits.is_empty():
		world.apply_voxel_edits(loaded_edits)
	_edits_received += loaded_edits.size()
	edit_received.emit(loaded_edits if not loaded_edits.is_empty() else (source as Array).duplicate(true), revision)


# ---------------------------------------------------------------------------
# Remote players + per-player streaming on the client
# ---------------------------------------------------------------------------

func _add_remote_player(info: Dictionary) -> void:
	var id := int(info.get("id", 0))
	if id <= 0 or id == _local_peer_id:
		return
	_players[id] = info.duplicate(true)
	_sync_remote_observers()
	player_joined.emit(info.duplicate(true))
	players_changed.emit(_players.duplicate(true))


func _remove_remote_player(id: int) -> void:
	if not _players.has(id):
		return
	_players.erase(id)
	if world != null and _remote_observer_ids.has(id):
		world.remove_stream_observer(id)
		_remote_observer_ids.erase(id)
		_remove_client_observer_if_shared(id)
	player_left.emit(id)
	players_changed.emit(_players.duplicate(true))


func _update_remote_player(info: Dictionary) -> void:
	var id := int(info.get("id", 0))
	if id <= 0 or id == _local_peer_id:
		return
	var merged: Dictionary = (_players.get(id, {}) as Dictionary).duplicate(true)
	for key in info:
		merged[key] = info[key]
	_players[id] = merged
	_sync_remote_observers()
	player_updated.emit(merged.duplicate(true))


func _sync_remote_observers() -> void:
	if world == null or not auto_remote_observers:
		return
	var valid: Dictionary = {}
	for id in _players:
		var peer_id := int(id)
		var info: Dictionary = _players[id]
		if peer_id == _local_peer_id:
			continue
		if str(info.get("world_id", "default")) != _active_world_id:
			continue
		if info.has("position") and info["position"] is Vector3:
			valid[peer_id] = true
			if not _remote_observer_ids.has(peer_id):
				world.set_stream_observer(peer_id, info["position"], -1, -1, 0)
	for existing in _remote_observer_ids.keys():
		if not valid.has(existing):
			world.remove_stream_observer(int(existing))
			_remote_observer_ids.erase(existing)
			_remove_client_observer_if_shared(int(existing))
	for peer_id in valid:
		_remote_observer_ids[int(peer_id)] = true


func _remove_client_observer_if_shared(peer_id: int) -> void:
	# Remote observers use the peer id as observer id; removing the observer is enough.
	pass


func _remove_remote_observers() -> void:
	if world != null:
		for id in _remote_observer_ids.keys():
			world.remove_stream_observer(int(id))
	_remote_observer_ids.clear()
