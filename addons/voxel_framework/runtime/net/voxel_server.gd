class_name VoxelServer
extends Node
## Authoritative network server hosting one or more `VoxelWorld`s ("worlds"), each with its
## own observers, chunk streaming, edit journal/revision and game-ready state. It knows nothing
## about session menus or solo/host/dedicated modes: a game embeds it in any process and decides
## how players join. It answers the pack-hash handshake, streams chunks per player on request
## (throttled), validates and broadcasts voxel edits with a per-world revision/journal
## (replayed when the server reloads a chunk), relays player states/events and supports
## switching a player's active world (`world_switch` / `switch_peer_world`). An embedded game
## may register an optional co-located local player (`LOCAL_PLAYER_ID`, no network peer) with
## `register_local_player` / `set_local_player_state`. Assigning `world` and calling `start()`
## registers that world under `default_world_id` ("default").

signal started(port: int)
signal stopped
signal peer_joined(peer_id: int, info: Dictionary)
signal peer_left(peer_id: int)
signal peer_rejected(peer_id: int, reason: String)
signal player_state_updated(peer_id: int, state: Dictionary)
signal event_received(event_name: String, data: Variant, sender_peer: int)
signal message_received(peer_id: int, kind: String, data: Variant)
signal chunk_sent(peer_id: int, coord: Vector3i)
signal edit_intent_received(peer_id: int, edits: Array)
signal game_ready(meta: Dictionary)
signal peer_world_changed(peer_id: int, from_world_id: String, to_world_id: String)
signal notice(text: String)

const PROTOCOL_VERSION := 1
## Reserved player-table id for an optional local (non-network) player embedded in the server.
const LOCAL_PLAYER_ID := 1
const MAX_PENDING_CHUNKS := 512
const MAX_EDITS_PER_INTENT := 512
const AUTH_TIMEOUT_MS := 10000
const REJECT_DELAY_MS := 350

## Primary/default world (backward compatible single-world API).
var world: VoxelWorld
var default_world_id: String = "default"
## Default spawn per world id; the default world falls back to `default_spawn`.
var default_spawns: Dictionary = {}
var port: int = 7777
var max_clients: int = 16
var pack_hash: String = ""
var require_pack_match: bool = true
var protocol_version: int = PROTOCOL_VERSION
var server_name: String = "Voxel Server"
var default_spawn: Vector3 = Vector3(8.5, 16.0, 8.5)
var chunks_per_tick: int = 4
var allow_remote_interest: bool = true
## When true (default), the server owns player state: client `player_state` packets and
## `hello.position` hints are ignored; the game pushes simulation results through
## `set_player_state` (and `set_local_player_state` for a co-located player). Set false only
## for legacy client-authoritative transport.
var server_authoritative_players: bool = true
var auto_apply_client_edits: bool = true
## Optional Callable(peer_id, edits) -> bool/Array to veto/filter client edit intents.
var edit_validator: Callable = Callable()
## Optional Callable(peer_id, event_name, data) -> bool to veto client event broadcasts.
var event_policy: Callable = Callable()
## Optional Callable(peer_id, from_world_id, to_world_id, payload) -> bool to authorize world switches.
var world_switch_validator: Callable = Callable()

var _running: bool = false
var _channel: VoxelNetworkChannel
var _peer: ENetMultiplayerPeer
var _tree: SceneTree
## Registered worlds: world_id -> VoxelWorld (read-only map for diagnostics).
var worlds: Dictionary = {}
## world_id -> {world, journal, revision, replaying, game_ready, game_ready_meta}
var _world_states: Dictionary = {}
var _players: Dictionary = {}
var _peer_world: Dictionary = {}
var _authenticated: Dictionary = {}
var _pending_queues: Dictionary = {}
var _pending_sets: Dictionary = {}
var _pending_ages: Dictionary = {}
var _pending_connected_at: Dictionary = {}
var _pending_reject: Dictionary = {}
var _local_player_registered: bool = false
var _local_player_world_id: String = "default"
var _local_player_state: Dictionary = {}
var _chunks_sent: int = 0
var _edits_broadcast: int = 0
var _rejections: Dictionary = {}
var _process_order_seen: bool = false


func _ready() -> void:
	set_process(true)


# ---------------------------------------------------------------------------
# World registry
# ---------------------------------------------------------------------------

func register_world(world_id: String, p_world: VoxelWorld) -> bool:
	if world_id.strip_edges() == "" or world_id.contains("|") or p_world == null:
		return false
	var clean_id := world_id.strip_edges()
	if _world_states.has(clean_id):
		var existing_state: Dictionary = _world_states[clean_id]
		if existing_state.get("world") == p_world:
			return true
		_disconnect_world_signals(clean_id, existing_state.get("world"))
		var old_world: VoxelWorld = existing_state.get("world")
		if old_world != null:
			for peer_id in _players:
				old_world.remove_stream_observer(int(peer_id))
		_world_states.erase(clean_id)
		worlds.erase(clean_id)
	var state := {
		"world": p_world,
		"journal": {},
		"revision": 0,
		"replaying": false,
		"game_ready": false,
		"game_ready_meta": {},
	}
	_world_states[clean_id] = state
	worlds[clean_id] = p_world
	if world == null and _world_states.size() == 1:
		world = p_world
		default_world_id = clean_id
		_local_player_world_id = clean_id
	if _running:
		_connect_world_signals(clean_id, p_world)
	return true


func unregister_world(world_id: String) -> bool:
	var wid := world_id.strip_edges()
	if not _world_states.has(wid):
		return false
	var state: Dictionary = _world_states[wid]
	var p_world: VoxelWorld = state.get("world")
	_disconnect_world_signals(wid, p_world)
	if p_world != null:
		for peer_id in _players:
			p_world.remove_stream_observer(int(peer_id))
	for peer_id in _players.keys():
		if str(_peer_world.get(int(peer_id), default_world_id)) == wid:
			_peer_world.erase(int(peer_id))
	_world_states.erase(wid)
	worlds.erase(wid)
	if wid == default_world_id:
		world = null
		if not _world_states.is_empty():
			var first_id := str(_world_states.keys()[0])
			default_world_id = first_id
			world = _world_states[first_id].get("world")
		else:
			default_world_id = "default"
	return true


func has_world(world_id: String) -> bool:
	return _world_states.has(world_id)


func get_world_ids() -> Array:
	var ids: Array = _world_states.keys()
	ids.sort()
	return ids


func get_world(world_id: String = "") -> VoxelWorld:
	if world_id == "":
		return world
	var state: Dictionary = _world_states.get(world_id, {})
	return state.get("world") if not state.is_empty() else null


func set_world_spawn(world_id: String, spawn: Vector3) -> bool:
	if not _world_states.has(world_id) and world != null and world_id == default_world_id:
		_ensure_default_world_registered()
	if not _world_states.has(world_id):
		return false
	default_spawns[world_id] = spawn
	return true


func get_world_spawn(world_id: String = "") -> Vector3:
	var wid := _resolve_world_id(world_id)
	return _world_spawn(wid)


## Public world descriptor `{id, seed, chunk_size, voxel_size, view_distance,
## vertical_radius, spawn}` for world-selection UIs / catalogues.
func get_world_info(world_id: String = "", spawn_override = null) -> Dictionary:
	return _world_info(_resolve_world_id(world_id), spawn_override)


func get_world_infos() -> Array:
	var result: Array = []
	for wid_variant in get_world_ids():
		result.append(_world_info(str(wid_variant)))
	return result


func _resolve_world_id(world_id: String = "") -> String:
	return world_id if world_id != "" else default_world_id


func _state(world_id: String = "") -> Dictionary:
	return _world_states.get(_resolve_world_id(world_id), {})


func _state_world(world_id: String = "") -> VoxelWorld:
	var state := _state(world_id)
	return state.get("world") if not state.is_empty() else null


func _world_spawn(world_id: String) -> Vector3:
	if default_spawns.has(world_id):
		var spawn_variant = default_spawns[world_id]
		if spawn_variant is Vector3:
			return spawn_variant
	return default_spawn


func _world_info(world_id: String, spawn_override = null) -> Dictionary:
	var p_world := _state_world(world_id)
	var spawn: Vector3 = spawn_override if spawn_override is Vector3 else _world_spawn(world_id)
	if p_world == null:
		return {"id": world_id, "spawn": spawn}
	return {
		"id": world_id,
		"seed": p_world.get_seed(),
		"chunk_size": p_world.get_chunk_size(),
		"voxel_size": p_world.get_voxel_size(),
		"view_distance": p_world.get_view_distance(),
		"vertical_radius": p_world.get_vertical_radius(),
		"spawn": spawn,
	}


func _connect_world_signals(world_id: String, p_world: VoxelWorld) -> void:
	if p_world == null:
		return
	var chunk_callable := Callable(self, "_on_world_chunk_loaded").bind(world_id)
	if not p_world.chunk_loaded.is_connected(chunk_callable):
		p_world.chunk_loaded.connect(chunk_callable)
	var edits_callable := Callable(self, "_on_world_edits_applied").bind(world_id)
	if not p_world.edits_applied.is_connected(edits_callable):
		p_world.edits_applied.connect(edits_callable)


func _disconnect_world_signals(world_id: String, p_world: VoxelWorld) -> void:
	if p_world == null:
		return
	var chunk_callable := Callable(self, "_on_world_chunk_loaded").bind(world_id)
	if p_world.chunk_loaded.is_connected(chunk_callable):
		p_world.chunk_loaded.disconnect(chunk_callable)
	var edits_callable := Callable(self, "_on_world_edits_applied").bind(world_id)
	if p_world.edits_applied.is_connected(edits_callable):
		p_world.edits_applied.disconnect(edits_callable)


func _ensure_default_world_registered() -> bool:
	if world == null and _world_states.is_empty():
		return false
	if world == null:
		if _world_states.has(default_world_id):
			world = _world_states[default_world_id].get("world")
		else:
			var first_id := str(_world_states.keys()[0])
			default_world_id = first_id
			world = _world_states[first_id].get("world")
	if world != null and _world_states.has(default_world_id) and _world_states[default_world_id].get("world") == world:
		return true
	if world != null:
		if _world_states.has(default_world_id):
			var old_state: Dictionary = _world_states[default_world_id]
			_disconnect_world_signals(default_world_id, old_state.get("world"))
		_world_states[default_world_id] = {
			"world": world,
			"journal": {},
			"revision": 0,
			"replaying": false,
			"game_ready": false,
			"game_ready_meta": {},
		}
		worlds[default_world_id] = world
	return true


func _reset_world_state(state: Dictionary) -> void:
	state["journal"] = {}
	state["revision"] = 0
	state["replaying"] = false
	state["game_ready"] = false
	state["game_ready_meta"] = {}


func start(p_port: int = 0, p_options: Dictionary = {}) -> bool:
	if _running:
		stop()
	if not _ensure_default_world_registered():
		notice.emit("VoxelServer.start: no world assigned")
		return false
	_local_player_world_id = default_world_id
	_tree = get_tree()
	if _tree == null:
		return false
	if p_port > 0:
		port = p_port
	port = int(p_options.get("port", port))
	max_clients = int(p_options.get("max_clients", max_clients))
	pack_hash = str(p_options.get("pack_hash", pack_hash))
	require_pack_match = bool(p_options.get("require_pack_match", require_pack_match))
	server_name = str(p_options.get("server_name", server_name))
	if p_options.has("default_spawn"):
		default_spawn = p_options["default_spawn"]
	if p_options.has("chunks_per_tick"):
		chunks_per_tick = maxi(1, int(p_options["chunks_per_tick"]))
	if p_options.has("allow_remote_interest"):
		allow_remote_interest = bool(p_options["allow_remote_interest"])
	_channel = VoxelNetworkChannel.ensure(_tree)
	if not _channel.c2s_received.is_connected(_on_c2s):
		_channel.c2s_received.connect(_on_c2s)
	_peer = ENetMultiplayerPeer.new()
	var err := _peer.create_server(port, max_clients)
	if err != OK:
		notice.emit("VoxelServer: ENet create_server failed on port %d (error %d)" % [port, err])
		_peer = null
		return false
	var api := _channel.get_multiplayer()
	api.set_multiplayer_peer(_peer)
	if not api.peer_connected.is_connected(_on_peer_connected):
		api.peer_connected.connect(_on_peer_connected)
	if not api.peer_disconnected.is_connected(_on_peer_disconnected):
		api.peer_disconnected.connect(_on_peer_disconnected)
	for world_id in _world_states:
		var state: Dictionary = _world_states[world_id]
		_reset_world_state(state)
		_connect_world_signals(str(world_id), state.get("world"))
	_players.clear()
	_peer_world.clear()
	_authenticated.clear()
	_pending_queues.clear()
	_pending_sets.clear()
	_pending_ages.clear()
	_pending_connected_at.clear()
	_pending_reject.clear()
	_local_player_registered = false
	_local_player_world_id = default_world_id
	_local_player_state = {}
	_chunks_sent = 0
	_edits_broadcast = 0
	_running = true
	started.emit(port)
	return true


func stop() -> void:
	if not _running:
		return
	_running = false
	if _tree != null:
		var api := _channel.get_multiplayer() if _channel != null else null
		if api != null:
			if api.peer_connected.is_connected(_on_peer_connected):
				api.peer_connected.disconnect(_on_peer_connected)
			if api.peer_disconnected.is_connected(_on_peer_disconnected):
				api.peer_disconnected.disconnect(_on_peer_disconnected)
			if api.has_multiplayer_peer():
				api.set_multiplayer_peer(null)
	if _channel != null and _channel.c2s_received.is_connected(_on_c2s):
		_channel.c2s_received.disconnect(_on_c2s)
	for world_id in _world_states:
		var state: Dictionary = _world_states[world_id]
		_disconnect_world_signals(str(world_id), state.get("world"))
		var p_world: VoxelWorld = state.get("world")
		if p_world != null:
			for peer_id in _players:
				p_world.remove_stream_observer(int(peer_id))
	if _peer != null:
		_peer.close()
		_peer = null
	_players.clear()
	_peer_world.clear()
	_authenticated.clear()
	_pending_queues.clear()
	_pending_sets.clear()
	_pending_ages.clear()
	_pending_connected_at.clear()
	_pending_reject.clear()
	stopped.emit()


func is_running() -> bool:
	return _running


func get_channels() -> VoxelNetworkChannel:
	return _channel


# ---------------------------------------------------------------------------
# Public session helpers
# ---------------------------------------------------------------------------

## Registers an optional local player embedded in this server process (table id
## `LOCAL_PLAYER_ID`, not a network peer). Remote players receive its state like any other
## player; the game is responsible for streaming its world (e.g. world local observer 0).
func register_local_player(state: Dictionary = {}) -> void:
	_local_player_registered = true
	var info := state.duplicate(true)
	info["id"] = LOCAL_PLAYER_ID
	if not info.has("name") or str(info["name"]) == "":
		info["name"] = "Player"
	var requested_world := str(info.get("world_id", default_world_id))
	if _world_states.has(requested_world):
		_local_player_world_id = requested_world
	else:
		info["world_id"] = _local_player_world_id
	if not info.has("position"):
		var local_world := _state_world(_local_player_world_id)
		info["position"] = local_world.get_stream_center() if local_world != null else Vector3.ZERO
	info["world_id"] = _local_player_world_id
	_local_player_state = info
	_players[LOCAL_PLAYER_ID] = info
	_peer_world[LOCAL_PLAYER_ID] = _local_player_world_id


func set_local_player_state(state: Dictionary) -> void:
	if not _running:
		return
	if not _local_player_registered:
		var info := state.duplicate(true)
		if not info.has("name"):
			info["name"] = "Player"
		register_local_player(info)
	else:
		var changed := false
		var info: Dictionary = _players.get(LOCAL_PLAYER_ID, {})
		for key in state:
			if key == "id" or key == "world_id":
				continue
			var value = state[key]
			if not info.has(key) or info[key] != value:
				info[key] = value
				changed = true
		info["world_id"] = _local_player_world_id
		_players[LOCAL_PLAYER_ID] = info
		_local_player_state = info
		if not changed:
			return
	broadcast("player_state", _players[LOCAL_PLAYER_ID], LOCAL_PLAYER_ID)


func get_local_player_world_id() -> String:
	return _local_player_world_id


## Marks the authoritative game state ready for a world and notifies its players; late
## joiners of that world receive it in their welcome payload.
func mark_game_ready(meta: Dictionary = {}, world_id: String = "") -> void:
	var wid := _resolve_world_id(world_id)
	var state := _state(wid)
	if state.is_empty():
		return
	state["game_ready"] = true
	state["game_ready_meta"] = meta.duplicate(true)
	if _running:
		_broadcast_world(wid, "game_ready", state["game_ready_meta"])
	game_ready.emit(meta)


func is_game_ready(world_id: String = "") -> bool:
	return bool(_state(world_id).get("game_ready", false))


func get_game_ready_meta(world_id: String = "") -> Dictionary:
	var state := _state(world_id)
	return (state.get("game_ready_meta", {}) as Dictionary).duplicate(true)


func get_players(world_id: String = "") -> Dictionary:
	if world_id == "":
		return _players.duplicate(true)
	var result: Dictionary = {}
	for id in _players:
		if str((_players[id] as Dictionary).get("world_id", default_world_id)) == world_id:
			result[id] = (_players[id] as Dictionary).duplicate(true)
	return result


func get_player(peer_id: int) -> Dictionary:
	return (_players.get(peer_id, {}) as Dictionary).duplicate(true)


func get_peer_ids() -> Array:
	var ids: Array = []
	for id in _players:
		ids.append(int(id))
	return ids


func get_peer_world_id(peer_id: int) -> String:
	if _peer_world.has(peer_id):
		return str(_peer_world[peer_id])
	if _players.has(peer_id):
		return str((_players[peer_id] as Dictionary).get("world_id", default_world_id))
	return default_world_id


func get_peer_chunks(peer_id: int) -> Array:
	var p_world := _state_world(get_peer_world_id(peer_id))
	return p_world.get_observer_chunks(peer_id) if p_world != null else []


func get_revision(world_id: String = "") -> int:
	return int(_state(world_id).get("revision", 0))


## Drops the edit journal/revision of a world, e.g. after the game reloads its content pack.
func reset_journal(world_id: String = "") -> void:
	var state := _state(world_id)
	if state.is_empty():
		return
	state["journal"] = {}
	state["revision"] = 0


func _journal_size(state: Dictionary) -> int:
	var count := 0
	var journal: Dictionary = state.get("journal", {})
	for coord in journal:
		count += (journal[coord] as Dictionary).size()
	return count


## Exports every authoritative edit of a world as JSON-friendly entries
## `{cell: [x, y, z], id, turns, flip}`, in deterministic chunk/cell order.
func export_journal_edits(world_id: String = "") -> Array:
	var state := _state(world_id)
	if state.is_empty():
		return []
	var journal: Dictionary = state.get("journal", {})
	var result: Array = []
	var coords: Array = journal.keys()
	coords.sort_custom(func(a: Vector3i, b: Vector3i) -> bool:
		if a.x != b.x: return a.x < b.x
		if a.y != b.y: return a.y < b.y
		return a.z < b.z
	)
	for coord in coords:
		var cells: Array = (journal[coord] as Dictionary).keys()
		cells.sort_custom(func(a: Vector3i, b: Vector3i) -> bool:
			if a.x != b.x: return a.x < b.x
			if a.y != b.y: return a.y < b.y
			return a.z < b.z
		)
		for cell in cells:
			var edit: Dictionary = journal[coord][cell]
			var c: Vector3i = cell
			result.append({"cell": [c.x, c.y, c.z], "id": int(edit.get("id", 0)), "turns": int(edit.get("turns", 0)), "flip": bool(edit.get("flip", false))})
	return result


## Restores a saved edit journal for a world silently: no revision bump and no broadcast.
## Chunks already loaded are updated immediately; future chunk loads replay the journal.
func import_journal_edits(edits: Array, revision: int = 0, world_id: String = "") -> int:
	var wid := _resolve_world_id(world_id)
	var state := _state(wid)
	if state.is_empty():
		return 0
	var p_world: VoxelWorld = state.get("world")
	var chunk_size := p_world.get_chunk_size() if p_world != null else 16
	var journal: Dictionary = state.get("journal", {})
	var count := 0
	for variant in edits:
		if not (variant is Dictionary):
			continue
		var edit: Dictionary = variant
		if not edit.has("id"):
			continue
		var cell := Vector3i.ZERO
		var cell_value = edit.get("cell")
		if cell_value is Vector3i:
			cell = cell_value
		elif cell_value is Array and cell_value.size() >= 3:
			cell = Vector3i(int(cell_value[0]), int(cell_value[1]), int(cell_value[2]))
		else:
			continue
		var id := int(edit.get("id", 0))
		if id < 0:
			continue
		var clean := {"cell": cell, "id": id, "turns": 0 if id == 0 else posmod(int(edit.get("turns", 0)), 4), "flip": false if id == 0 else bool(edit.get("flip", false))}
		var coord := _chunk_coord_for(cell, chunk_size)
		if not journal.has(coord):
			journal[coord] = {}
		(journal[coord] as Dictionary)[cell] = clean
		count += 1
	if revision > int(state.get("revision", 0)):
		state["revision"] = revision
	if p_world != null:
		state["replaying"] = true
		for coord in journal.keys():
			if p_world.is_chunk_loaded(coord):
				var chunk_edits: Array = []
				for cell in journal[coord]:
					chunk_edits.append((journal[coord][cell] as Dictionary).duplicate(true))
				p_world.apply_voxel_edits(chunk_edits)
		state["replaying"] = false
	return count


func get_journal_edit_count(world_id: String = "") -> int:
	return _journal_size(_state(world_id))


func get_chunk_journal(coord: Vector3i, world_id: String = "") -> Array:
	var result: Array = []
	var journal: Dictionary = _state(world_id).get("journal", {})
	if journal.has(coord):
		for cell in journal[coord]:
			result.append((journal[coord][cell] as Dictionary).duplicate(true))
	return result


func get_stats() -> Dictionary:
	var default_state := _state(default_world_id)
	var world_stats: Dictionary = {}
	for world_id in _world_states:
		var state: Dictionary = _world_states[world_id]
		world_stats[str(world_id)] = {
			"revision": int(state.get("revision", 0)),
			"journal_edits": _journal_size(state),
			"game_ready": bool(state.get("game_ready", false)),
			"players": get_players(str(world_id)).size(),
			"observers": _state_world(str(world_id)).get_stats().get("stream_observers", 0) if _state_world(str(world_id)) != null else 0,
		}
	return {
		"running": _running,
		"port": port,
		"pack_hash": pack_hash,
		"authenticated_peers": _authenticated.size(),
		"players": _players.size(),
		"world_id": default_world_id,
		"worlds": _world_states.size(),
		"world_ids": get_world_ids(),
		"world_stats": world_stats,
		"revision": int(default_state.get("revision", 0)),
		"journal_edits": _journal_size(default_state),
		"chunks_sent": _chunks_sent,
		"edits_broadcast": _edits_broadcast,
		"game_ready": bool(default_state.get("game_ready", false)),
	}


## Broadcasts an arbitrary message to authenticated clients (kind "message" on the wire).
func broadcast_message(kind: String, data: Variant = null, except_peer: int = 0) -> void:
	broadcast("message", {"kind": kind, "data": data}, except_peer)


## Broadcasts a game event to clients and emits `event_received` locally too.
func broadcast_event(event_name: String, data: Variant = null, sender_peer: int = 0) -> void:
	if _running and not event_name.is_empty():
		broadcast("event", {"name": event_name, "data": data, "sender": sender_peer}, 0)
	event_received.emit(event_name, data, sender_peer)


func broadcast(kind: String, payload: Variant, except_peer: int = 0, reliable: bool = true) -> void:
	if not _running or _channel == null:
		return
	for peer_id in _authenticated:
		if int(peer_id) == LOCAL_PLAYER_ID or int(peer_id) == except_peer:
			continue
		VoxelNetworkChannel.send_to_peer(_channel, int(peer_id), kind, payload, reliable)


func _broadcast_world(world_id: String, kind: String, payload: Variant, except_peer: int = 0) -> void:
	if not _running or _channel == null:
		return
	for peer_id in _authenticated:
		if int(peer_id) == LOCAL_PLAYER_ID or int(peer_id) == except_peer:
			continue
		if get_peer_world_id(int(peer_id)) == world_id:
			VoxelNetworkChannel.send_to_peer(_channel, int(peer_id), kind, payload, true)


func send_to(peer_id: int, kind: String, payload: Variant, reliable: bool = true) -> bool:
	if not _running or not _authenticated.has(peer_id) or peer_id == LOCAL_PLAYER_ID:
		return false
	return VoxelNetworkChannel.send_to_peer(_channel, peer_id, kind, payload, reliable) == OK


## Applies edits server-side on a world (journals + broadcasts through `edits_applied`).
func apply_edits(edits: Array, world_id: String = "") -> int:
	var p_world := _state_world(world_id)
	if p_world == null:
		return 0
	return p_world.apply_voxel_edits(edits)


func disconnect_peer(peer_id: int, reason: String = "kicked") -> void:
	if _pending_reject.has(peer_id):
		return
	_pending_reject[peer_id] = {
		"deadline": Time.get_ticks_msec() + REJECT_DELAY_MS,
		"reason": reason,
	}


## Switches a peer to another registered world (server-driven or portal/game logic). Returns
## true when the switch happened; the client receives `world_changed` with config, journal,
## spawn/position and players and starts requesting chunks of the new world.
func switch_peer_world(peer_id: int, world_id: String, position = null) -> bool:
	if not _world_states.has(world_id):
		return false
	if peer_id != LOCAL_PLAYER_ID and not _players.has(peer_id):
		return false
	var payload: Dictionary = {}
	if position is Vector3:
		payload["position"] = position
	return _apply_world_switch(peer_id, world_id, payload)


func _clear_peer_pending(peer_id: int) -> void:
	if _pending_queues.has(peer_id):
		(_pending_queues[peer_id] as Array).clear()
	if _pending_sets.has(peer_id):
		(_pending_sets[peer_id] as Dictionary).clear()
	for key in _pending_ages.keys():
		if str(key).begins_with("%d:" % peer_id):
			_pending_ages.erase(key)


func _apply_world_switch(peer_id: int, target_world_id: String, payload: Dictionary) -> bool:
	if not _world_states.has(target_world_id):
		return false
	var old_world_id := get_peer_world_id(peer_id)
	var old_world := _state_world(old_world_id)
	var pos: Vector3 = _world_spawn(target_world_id)
	if payload.get("position") is Vector3:
		pos = payload["position"]
	if peer_id == LOCAL_PLAYER_ID:
		_local_player_world_id = target_world_id
		_peer_world[LOCAL_PLAYER_ID] = target_world_id
		var local_info: Dictionary = (_players.get(LOCAL_PLAYER_ID, {}) as Dictionary).duplicate(true)
		local_info["world_id"] = target_world_id
		local_info["position"] = pos
		_players[LOCAL_PLAYER_ID] = local_info
		_local_player_state = local_info
		broadcast("player_state", local_info, LOCAL_PLAYER_ID)
		peer_world_changed.emit(LOCAL_PLAYER_ID, old_world_id, target_world_id)
		return true
	if old_world != null:
		old_world.remove_stream_observer(peer_id)
	_clear_peer_pending(peer_id)
	_peer_world[peer_id] = target_world_id
	var new_world := _state_world(target_world_id)
	var new_state: Dictionary = _world_states[target_world_id]
	var info: Dictionary = (_players.get(peer_id, {}) as Dictionary).duplicate(true)
	info["world_id"] = target_world_id
	info["position"] = pos
	info["id"] = peer_id
	_players[peer_id] = info
	if new_world != null:
		new_world.set_stream_observer(peer_id, pos, -1, -1, 0)
	var existing: Array = []
	for id in _players:
		if int(id) != peer_id:
			existing.append((_players[id] as Dictionary).duplicate(true))
	var change_payload := {
		"world_id": target_world_id,
		"world": _world_info(target_world_id, pos),
		"worlds": get_world_ids(),
		"world_infos": get_world_infos(),
		"position": pos,
		"revision": int(new_state.get("revision", 0)),
		"game_ready": bool(new_state.get("game_ready", false)),
		"game_ready_meta": (new_state.get("game_ready_meta", {}) as Dictionary).duplicate(true),
		"players": existing,
		"edits": export_journal_edits(target_world_id),
	}
	VoxelNetworkChannel.send_to_peer(_channel, peer_id, "world_changed", change_payload, true)
	broadcast("player_state", info, peer_id)
	peer_world_changed.emit(peer_id, old_world_id, target_world_id)
	player_state_updated.emit(peer_id, info.duplicate(true))
	return true


# ---------------------------------------------------------------------------
# Transport callbacks
# ---------------------------------------------------------------------------

func _on_peer_connected(peer_id: int) -> void:
	if not _running or peer_id == LOCAL_PLAYER_ID:
		return
	_pending_connected_at[peer_id] = Time.get_ticks_msec()


func _on_peer_disconnected(peer_id: int) -> void:
	if not _running:
		return
	var was_authenticated := _authenticated.has(peer_id)
	var peer_world_id := get_peer_world_id(peer_id)
	for world_id in _world_states:
		var p_world: VoxelWorld = _world_states[world_id].get("world")
		if p_world != null:
			p_world.remove_stream_observer(peer_id)
	_authenticated.erase(peer_id)
	_players.erase(peer_id)
	_peer_world.erase(peer_id)
	_clear_peer_pending(peer_id)
	_pending_queues.erase(peer_id)
	_pending_sets.erase(peer_id)
	_pending_connected_at.erase(peer_id)
	_pending_reject.erase(peer_id)
	_rejections.erase(peer_id)
	if was_authenticated:
		broadcast("player_left", {"id": peer_id, "world_id": peer_world_id})
		peer_left.emit(peer_id)


func _on_c2s(peer_id: int, kind: String, payload: Variant) -> void:
	if not _running or peer_id == LOCAL_PLAYER_ID:
		return
	match kind:
		"hello":
			if not _authenticated.has(peer_id):
				_handle_hello(peer_id, payload if payload is Dictionary else {})
		"chunk_request":
			if _authenticated.has(peer_id):
				_handle_chunk_request(peer_id, payload)
		"edit_intent":
			if _authenticated.has(peer_id):
				_handle_edit_intent(peer_id, payload)
		"player_state":
			if _authenticated.has(peer_id):
				_handle_player_state(peer_id, payload)
		"event":
			if _authenticated.has(peer_id):
				_handle_event_request(peer_id, payload)
		"world_switch":
			if _authenticated.has(peer_id):
				_handle_world_switch(peer_id, payload)
		"message":
			if _authenticated.has(peer_id) and payload is Dictionary:
				message_received.emit(peer_id, str(payload.get("kind", "")), payload.get("data"))
		_:
			if _authenticated.has(peer_id):
				message_received.emit(peer_id, kind, payload)


func _handle_hello(peer_id: int, payload: Dictionary) -> void:
	var client_protocol := int(payload.get("protocol", 0))
	if client_protocol != protocol_version:
		_reject(peer_id, "protocol_mismatch", {"server_protocol": protocol_version, "client_protocol": client_protocol})
		return
	if require_pack_match:
		var client_hash := str(payload.get("pack_hash", ""))
		if client_hash != pack_hash:
			_reject(peer_id, "pack_hash_mismatch", {"server_hash": pack_hash, "client_hash": client_hash})
			return
	if _authenticated.size() >= max_clients:
		_reject(peer_id, "server_full", {"max_clients": max_clients})
		return
	var requested_world := str(payload.get("world_id", default_world_id))
	if requested_world == "":
		requested_world = default_world_id
	if not _world_states.has(requested_world):
		_reject(peer_id, "unknown_world", {"world_id": requested_world, "worlds": get_world_ids()})
		return
	var info := payload.duplicate(true)
	info.erase("protocol")
	info.erase("pack_hash")
	info["id"] = peer_id
	var clean_name := str(info.get("name", "Player")).strip_edges()
	if clean_name.is_empty():
		clean_name = "Player %d" % peer_id
	info["name"] = clean_name.substr(0, 48)
	var position := _world_spawn(requested_world)
	if info.has("position") and not server_authoritative_players:
		var p = info["position"]
		if p is Vector3:
			position = p
	info["position"] = position
	if not info.has("yaw"):
		info["yaw"] = 0.0
	info["world_id"] = requested_world
	_players[peer_id] = info
	_authenticated[peer_id] = true
	_peer_world[peer_id] = requested_world
	_pending_queues[peer_id] = []
	_pending_sets[peer_id] = {}
	_pending_connected_at.erase(peer_id)
	var p_world := _state_world(requested_world)
	if p_world != null:
		p_world.set_stream_observer(peer_id, position, -1, -1, 0)
	var existing: Array = []
	for id in _players:
		if int(id) != peer_id:
			existing.append((_players[id] as Dictionary).duplicate(true))
	var state := _state(requested_world)
	var welcome := {
		"protocol": protocol_version,
		"peer_id": peer_id,
		"server_name": server_name,
		"pack_hash": pack_hash,
		"world_id": requested_world,
		"worlds": get_world_ids(),
		"world_infos": get_world_infos(),
		"world": _world_info(requested_world),
		"players": existing,
		"revision": int(state.get("revision", 0)),
		"game_ready": bool(state.get("game_ready", false)),
		"game_ready_meta": (state.get("game_ready_meta", {}) as Dictionary).duplicate(true),
	}
	VoxelNetworkChannel.send_to_peer(_channel, peer_id, "welcome", welcome, true)
	broadcast("player_joined", info, peer_id)
	peer_joined.emit(peer_id, info.duplicate(true))


func _reject(peer_id: int, reason: String, details: Dictionary = {}) -> void:
	var info := details.duplicate(true)
	info["reason"] = reason
	_rejections[peer_id] = info.duplicate(true)
	VoxelNetworkChannel.send_to_peer(_channel, peer_id, "reject", info, true)
	_pending_reject[peer_id] = {"deadline": Time.get_ticks_msec() + REJECT_DELAY_MS, "reason": reason}
	peer_rejected.emit(peer_id, reason)


func _handle_chunk_request(peer_id: int, payload: Variant) -> void:
	var coord := Vector3i.ZERO
	if payload is Vector3i:
		coord = payload
	elif payload is Dictionary and payload.get("coord") is Vector3i:
		var requested_world := str(payload.get("world_id", ""))
		if requested_world != "" and requested_world != get_peer_world_id(peer_id):
			return
		coord = payload["coord"]
	else:
		return
	if not _pending_sets.has(peer_id):
		return
	var set: Dictionary = _pending_sets[peer_id]
	if set.has(coord):
		return
	var queue: Array = _pending_queues[peer_id]
	if queue.size() >= MAX_PENDING_CHUNKS:
		return
	set[coord] = true
	queue.append(coord)
	_pending_ages["%d:%d:%d:%d" % [peer_id, coord.x, coord.y, coord.z]] = 0


func _handle_edit_intent(peer_id: int, payload: Variant) -> void:
	var edits: Array = []
	if payload is Array:
		edits = payload
	elif payload is Dictionary and payload.get("edits") is Array:
		edits = payload["edits"]
	else:
		return
	var normalized := _normalize_edits(edits, MAX_EDITS_PER_INTENT)
	if normalized.is_empty():
		return
	if edit_validator.is_valid():
		var verdict = edit_validator.call(peer_id, normalized)
		if verdict is bool and not verdict:
			return
		if verdict is Array:
			normalized = _normalize_edits(verdict, MAX_EDITS_PER_INTENT)
			if normalized.is_empty():
				return
	edit_intent_received.emit(peer_id, normalized.duplicate(true))
	if auto_apply_client_edits:
		var p_world := _state_world(get_peer_world_id(peer_id))
		if p_world != null:
			p_world.apply_voxel_edits(normalized)


## Pushes a server-owned player state (movement simulation, respawn, teleport...). Merges
## fields into the player table, moves their stream observer (except for the co-located
## `LOCAL_PLAYER_ID`, whose world streaming is managed by the game), optionally broadcasts
## `player_state` to every authenticated client (including the owner for reconciliation) and
## emits `player_state_updated`. Returns false for unknown/invalid players.
func set_player_state(peer_id: int, state: Dictionary, broadcast_state: bool = true, reliable: bool = false) -> bool:
	if not _running or not _players.has(peer_id):
		return false
	var active_world := get_peer_world_id(peer_id)
	var info: Dictionary = (_players[peer_id] as Dictionary).duplicate(true)
	for key in state:
		if key == "id" or key == "world_id":
			continue
		info[key] = state[key]
	info["id"] = peer_id
	info["world_id"] = active_world
	if info.has("position") and not (info["position"] is Vector3):
		info["position"] = (_players[peer_id] as Dictionary).get("position", _world_spawn(active_world))
	_players[peer_id] = info
	var position: Vector3 = info.get("position", _world_spawn(active_world))
	var p_world := _state_world(active_world)
	if p_world != null and peer_id != LOCAL_PLAYER_ID:
		p_world.set_stream_observer(peer_id, position, -1, -1, 0)
	if broadcast_state:
		broadcast("player_state", info, 0, reliable)
	player_state_updated.emit(peer_id, info.duplicate(true))
	return true


func _handle_player_state(peer_id: int, payload: Variant) -> void:
	if server_authoritative_players:
		return
	if not (payload is Dictionary):
		return
	var incoming: Dictionary = payload
	var active_world := get_peer_world_id(peer_id)
	var state: Dictionary = (_players.get(peer_id, {}) as Dictionary).duplicate(true)
	for key in incoming:
		if key == "id" or key == "world_id":
			continue
		state[key] = incoming[key]
	state["id"] = peer_id
	state["world_id"] = active_world
	if state.has("position") and not (state["position"] is Vector3):
		if _players.has(peer_id):
			state["position"] = (_players[peer_id] as Dictionary).get("position", _world_spawn(active_world))
		else:
			state["position"] = _world_spawn(active_world)
	var position: Vector3 = state.get("position", _world_spawn(active_world))
	_players[peer_id] = state
	var p_world := _state_world(active_world)
	if p_world != null:
		p_world.set_stream_observer(peer_id, position, -1, -1, 0)
	broadcast("player_state", state, peer_id)
	player_state_updated.emit(peer_id, state.duplicate(true))


func _handle_world_switch(peer_id: int, payload: Variant) -> void:
	var target_world := ""
	var switch_payload: Dictionary = {}
	if payload is String:
		target_world = payload
	elif payload is Dictionary:
		switch_payload = payload
		target_world = str(payload.get("world_id", ""))
	if target_world == "" or not _world_states.has(target_world):
		send_to(peer_id, "world_switch_rejected", {"reason": "unknown_world", "world_id": target_world, "worlds": get_world_ids()})
		return
	var old_world := get_peer_world_id(peer_id)
	if world_switch_validator.is_valid():
		var allowed = world_switch_validator.call(peer_id, old_world, target_world, switch_payload)
		if allowed is bool and not allowed:
			send_to(peer_id, "world_switch_rejected", {"reason": "forbidden", "world_id": target_world})
			return
	_apply_world_switch(peer_id, target_world, switch_payload)


func _handle_event_request(peer_id: int, payload: Variant) -> void:
	if not (payload is Dictionary):
		return
	var event_name := str(payload.get("name", "")).strip_edges()
	if event_name.is_empty():
		return
	var data = payload.get("data")
	if event_policy.is_valid():
		var verdict = event_policy.call(peer_id, event_name, data)
		if verdict is bool and not verdict:
			return
	broadcast_event(event_name, data, peer_id)


func _normalize_edits(source: Array, limit: int = MAX_EDITS_PER_INTENT) -> Array:
	var result: Array = []
	for variant in source:
		if result.size() >= limit:
			break
		if not (variant is Dictionary):
			continue
		var edit: Dictionary = variant
		if not edit.has("cell") or not edit.has("id"):
			continue
		var cell_value = edit["cell"]
		if not (cell_value is Vector3i):
			continue
		var id_value = edit.get("id")
		if not (id_value is int or id_value is float):
			continue
		var id := int(id_value)
		if id < 0:
			continue
		var turns := posmod(int(edit.get("turns", 0)), 4)
		var flip := bool(edit.get("flip", false))
		result.append({"cell": cell_value, "id": id, "turns": 0 if id == 0 else turns, "flip": false if id == 0 else flip})
	return result


# ---------------------------------------------------------------------------
# World callbacks: per-world replication + edit journal
# ---------------------------------------------------------------------------

func _chunk_coord_for(cell: Vector3i, chunk_size: int) -> Vector3i:
	return Vector3i(floori(float(cell.x) / float(chunk_size)), floori(float(cell.y) / float(chunk_size)), floori(float(cell.z) / float(chunk_size)))


func _on_world_edits_applied(edits: Array, world_id: String) -> void:
	if not _running:
		return
	var state := _state(world_id)
	if state.is_empty() or bool(state.get("replaying", false)):
		return
	var normalized := _normalize_edits(edits, 100000)
	if normalized.is_empty():
		return
	var p_world := _state_world(world_id)
	var chunk_size := p_world.get_chunk_size() if p_world != null else 16
	var journal: Dictionary = state.get("journal", {})
	for edit_variant in normalized:
		var edit: Dictionary = edit_variant
		var coord := _chunk_coord_for(edit["cell"], chunk_size)
		if not journal.has(coord):
			journal[coord] = {}
		(journal[coord] as Dictionary)[edit["cell"]] = edit
	var revision := int(state.get("revision", 0)) + 1
	state["revision"] = revision
	_edits_broadcast += normalized.size()
	_broadcast_world(world_id, "chunk_edits", {"world_id": world_id, "revision": revision, "edits": normalized})


func _on_world_chunk_loaded(coord: Vector3i, world_id: String) -> void:
	var state := _state(world_id)
	if state.is_empty():
		return
	var journal: Dictionary = state.get("journal", {})
	if not journal.has(coord):
		return
	var stored: Dictionary = journal[coord]
	if stored.is_empty():
		return
	var p_world := _state_world(world_id)
	if p_world == null:
		return
	var edits: Array = []
	for cell in stored:
		edits.append((stored[cell] as Dictionary).duplicate(true))
	state["replaying"] = true
	p_world.apply_voxel_edits(edits)
	state["replaying"] = false


# ---------------------------------------------------------------------------
# Per-frame chunk throttle + rejection/authentication timers
# ---------------------------------------------------------------------------

func _process(_delta: float) -> void:
	if not _running:
		return
	var now := Time.get_ticks_msec()
	for peer_id in _pending_reject.keys():
		var info: Dictionary = _pending_reject[peer_id]
		if now >= int(info.get("deadline", 0)):
			_pending_reject.erase(peer_id)
			if _peer != null:
				_peer.disconnect_peer(int(peer_id))
	for peer_id in _pending_connected_at.keys():
		if now - int(_pending_connected_at[peer_id]) > AUTH_TIMEOUT_MS:
			_pending_connected_at.erase(peer_id)
			if _peer != null:
				_peer.disconnect_peer(int(peer_id))
	if not _process_order_seen:
		_process_order_seen = true
	_drain_chunk_queues()


func _allowed_chunk(p_world: VoxelWorld, peer_id: int, coord: Vector3i, wanted: Dictionary) -> int:
	if p_world == null:
		return 0
	if allow_remote_interest:
		return 1 if wanted.has(coord) else 0
	for candidate in p_world.get_observer_chunks(peer_id):
		if candidate == coord:
			return 1
	return -1


func _drain_chunk_queues() -> void:
	var wanted_by_world: Dictionary = {}
	for peer_key in _pending_queues.keys():
		var peer_id := int(peer_key)
		if not _authenticated.has(peer_id) or peer_id == LOCAL_PLAYER_ID:
			continue
		var world_id := get_peer_world_id(peer_id)
		var state := _state(world_id)
		if state.is_empty():
			continue
		var p_world: VoxelWorld = state.get("world")
		if p_world == null:
			continue
		if not wanted_by_world.has(world_id):
			var wanted_map: Dictionary = {}
			for coord in p_world.get_wanted_chunks():
				wanted_map[coord] = true
			wanted_by_world[world_id] = wanted_map
		var wanted: Dictionary = wanted_by_world[world_id]
		var queue: Array = _pending_queues[peer_id]
		var set: Dictionary = _pending_sets[peer_id]
		var budget := chunks_per_tick
		var checked := queue.size()
		for _i in range(checked):
			if queue.is_empty():
				break
			var coord: Vector3i = queue.pop_front()
			var age_key := "%d:%d:%d:%d" % [peer_id, coord.x, coord.y, coord.z]
			var age := int(_pending_ages.get(age_key, 0)) + 1
			var allowed := _allowed_chunk(p_world, peer_id, coord, wanted)
			if allowed < 0:
				set.erase(coord)
				_pending_ages.erase(age_key)
				continue
			if allowed == 0 or not p_world.is_chunk_loaded(coord):
				if age > 600:
					set.erase(coord)
					_pending_ages.erase(age_key)
					continue
				_pending_ages[age_key] = age
				if not queue.has(coord):
					queue.append(coord)
				continue
			if budget <= 0:
				if not queue.has(coord):
					queue.append(coord)
				continue
			var packet: Dictionary = p_world.export_chunk_volume(coord)
			if not bool(packet.get("loaded", false)):
				_pending_ages[age_key] = age
				if not queue.has(coord):
					queue.append(coord)
				continue
			packet["coord"] = coord
			packet["world_id"] = world_id
			packet["revision"] = int(state.get("revision", 0))
			VoxelNetworkChannel.send_to_peer(_channel, peer_id, "chunk", packet, true)
			set.erase(coord)
			_pending_ages.erase(age_key)
			budget -= 1
			_chunks_sent += 1
			chunk_sent.emit(peer_id, coord)
