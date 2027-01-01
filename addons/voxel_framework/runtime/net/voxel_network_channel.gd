class_name VoxelNetworkChannel
extends Node
## Fixed-path RPC relay shared by `VoxelServer` and `VoxelClient`.
## Every process puts this node under `/root/VoxelNetworkChannel` so Godot's high-level RPC
## node paths match on both sides. It only relays typed messages between the transport and the
## session layer: `_c2s` / `_c2s_fast` go client -> server (any_peer), `_s2c` / `_s2c_fast`
## go server -> client (authority). Reliable messages (handshake, chunks, edits, events,
## players join/leave) use the default reliable channel; player transforms use the
## unreliable-ordered fast channel.

const NODE_NAME := "VoxelNetworkChannel"
const CHANNEL_PATH := "/root/VoxelNetworkChannel"

signal c2s_received(peer_id: int, kind: String, payload: Variant)
signal s2c_received(kind: String, payload: Variant)


static func ensure(tree: SceneTree) -> VoxelNetworkChannel:
	var root_node := tree.root
	var existing := root_node.get_node_or_null(NODE_NAME)
	if existing is VoxelNetworkChannel:
		return existing as VoxelNetworkChannel
	if existing != null:
		root_node.remove_child(existing)
		existing.queue_free()
	var channel := VoxelNetworkChannel.new()
	channel.name = NODE_NAME
	root_node.add_child(channel)
	return channel


@rpc("any_peer", "call_remote", "reliable")
func _c2s(kind: String, payload: Variant) -> void:
	c2s_received.emit(multiplayer.get_remote_sender_id(), kind, payload)


@rpc("any_peer", "call_remote", "unreliable_ordered")
func _c2s_fast(kind: String, payload: Variant) -> void:
	c2s_received.emit(multiplayer.get_remote_sender_id(), kind, payload)


@rpc("authority", "call_remote", "reliable")
func _s2c(kind: String, payload: Variant) -> void:
	s2c_received.emit(kind, payload)


@rpc("authority", "call_remote", "unreliable_ordered")
func _s2c_fast(kind: String, payload: Variant) -> void:
	s2c_received.emit(kind, payload)


static func send_to_server(channel: VoxelNetworkChannel, kind: String, payload: Variant, reliable: bool = true) -> int:
	if channel == null:
		return ERR_UNCONFIGURED
	if reliable:
		return channel.rpc_id(1, "_c2s", kind, payload)
	return channel.rpc_id(1, "_c2s_fast", kind, payload)


static func send_to_peer(channel: VoxelNetworkChannel, peer_id: int, kind: String, payload: Variant, reliable: bool = true) -> int:
	if channel == null or peer_id <= 1:
		return ERR_INVALID_PARAMETER
	if reliable:
		return channel.rpc_id(peer_id, "_s2c", kind, payload)
	return channel.rpc_id(peer_id, "_s2c_fast", kind, payload)
