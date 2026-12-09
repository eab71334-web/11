extends Node

enum TransferMode { RELIABLE, UNRELIABLE, UNRELIABLE_ORDERED }
enum RPCMode { AUTHORITY, ANY_PEER }
enum RPCProvider { GODOT_RPC, STEAMWORKS_RPC }

const UNRELIABLE := TransferMode.UNRELIABLE
const UNRELIABLE_ORDERED := TransferMode.UNRELIABLE_ORDERED
const RELIABLE := TransferMode.RELIABLE

const AUTHORITY := RPCMode.AUTHORITY
const ANY_PEER := RPCMode.ANY_PEER

const GODOT_RPC := RPCProvider.GODOT_RPC
const STEAMWORKS_RPC := RPCProvider.STEAMWORKS_RPC

const DEBUG_ARTIFICIAL_PING = 0
const DEBUG_PACKET_LOSS_RATIO = 0.0

const PING_SAMPLE_COUNT = 5

const CHANNEL_DEFAULT = 0
const CHANNEL_STATE_SYNC_MANAGER = 10
const CHANNEL_PLAYER_INPUT_VECTORS = 11
const CHANNEL_PLAYER_INPUT_BUTTONS = 12

var provider: BaseProvider = null
var host_id := -1
var ping_counter := -1
var last_ping_time := -1
var ping_samples: Array = []

var method_register_queue: Array[Array] = []

var scene_cache := {}
var synced_add_child_queue := {}

var unique_child_id := 0

signal ping_updated(ms: int)


func _ready():
	register_method(self, "ping", UNRELIABLE, ANY_PEER)
	register_method(self, "pong", UNRELIABLE, AUTHORITY)
	register_method(self, "_synced_add_child_clients", RELIABLE)
	get_tree().node_added.connect(_on_node_added)


func _call_rpc(node: Node, method: StringName, args: Array[Variant] = [], id: Variant = null):
	if not provider:
		return

	# Godot networking is only used for direct IP games; offline there is nobody to call
	if provider is GodotProvider and not DirectNet.active:
		return

	if DEBUG_ARTIFICIAL_PING > 0:
		await Timeout.seconds(DEBUG_ARTIFICIAL_PING / 1000.0 / 2.0)

	if DEBUG_PACKET_LOSS_RATIO > 0.0 and randf() < DEBUG_PACKET_LOSS_RATIO:
		return

	if id == null:
		provider.call_rpc(node, method, args)
	else:
		provider.call_rpc_id(node, id, method, args)


func call_rpc(node: Node, method: StringName, args: Array[Variant] = []):
	_call_rpc(node, method, args)


func call_rpc_id(node: Node, id: int, method: StringName, args: Array[Variant] = []):
	_call_rpc(node, method, args, id)


func call_rpc_host(node: Node, method: StringName, args: Array[Variant] = []):
	call_rpc_id(node, host_id, method, args)


func call_rpc_clients(node: Node, method: StringName, args: Array[Variant] = []):
	if self.is_server():
		call_rpc(node, method, args)


func is_server():
	if not provider:
		return true

	return provider.is_server()


func register_method(
	node: Node,
	method: StringName,
	transfer_mode: TransferMode,
	rpc_mode: RPCMode = AUTHORITY,
	channel := CHANNEL_DEFAULT
):
	if provider:
		provider.register_method(node, method, transfer_mode, rpc_mode, channel)
	else:
		method_register_queue.append([node, method, transfer_mode, rpc_mode, channel])


func flush_method_register_queue():
	for params in method_register_queue:
		register_method(params[0], params[1], params[2], params[3], params[4])

	method_register_queue.clear()


func initialize_provider(provider_type: RPCProvider):
	if provider_type == GODOT_RPC:
		self.provider = GodotProvider.new()
	elif provider_type == STEAMWORKS_RPC:
		self.provider = SteamworksProvider.new()

	flush_method_register_queue()


func synced_add_child(parent: Node, child: Node, additional_props := []):
	parent.add_child(child, true)
	var synced_props = {
		global_position = child.global_position, global_rotation = child.global_rotation
	}

	for prop in additional_props:
		synced_props[prop] = child[prop]

	(
		RPC
		. call_rpc_clients(
			self,
			"_synced_add_child_clients",
			[
				parent.get_path(),
				child.name,
				child.scene_file_path,
				synced_props,
			]
		)
	)


func clear_synced_add_child_queue():
	synced_add_child_queue.clear()


func _synced_add_child_clients(
	parent_path: String, child_name: String, child_scene_file_path: String, child_props: Dictionary
):
	var has_parent = has_node(parent_path)

	if not has_parent:
		var queue = synced_add_child_queue.get(parent_path, [])
		synced_add_child_queue[parent_path] = (
			queue + [[parent_path, child_name, child_scene_file_path, child_props]]
		)
		return

	var parent = get_node(parent_path)
	var child_scene = null
	if scene_cache.has(child_scene_file_path):
		child_scene = scene_cache[child_scene_file_path]
	else:
		child_scene = load(child_scene_file_path)
		scene_cache[child_scene_file_path] = child_scene

	var child = child_scene.instantiate()
	child.name = child_name
	# if child is ExtendedRigidBody2D:
	# 	child.hide_until_first_sync = true

	for key in child_props.keys():
		if key != "global_position":
			child[key] = child_props[key]
	parent.add_child(child, true)
	if child_props.has("global_position"):
		child.global_position = child_props["global_position"]


func _on_node_added(node: Node):
	# if String(node.get_path()).ends_with("ItemSpawnPoint"):
	if synced_add_child_queue.has(String(node.get_path())):
		for params in synced_add_child_queue[String(node.get_path())]:
			_synced_add_child_clients(params[0], params[1], params[2], params[3])
		synced_add_child_queue.erase(node.get_path())


func start_ping_measurement():
	if not self.is_server():
		send_ping()


func send_ping():
	if RPC.get_host_id() == -1:
		return

	ping_counter += 1
	last_ping_time = Time.get_ticks_msec()
	call_rpc_host(self, "ping", [provider.get_peer_id(), ping_counter])
	await Timeout.seconds(1.0)
	send_ping()


func ping(peer_id: int, count: int):
	call_rpc_id(self, peer_id, "pong", [count])


func pong(count: int):
	# Response delayed more than 1 second, ignore
	if count != ping_counter:
		return
	register_ping(Time.get_ticks_msec() - last_ping_time)
	ping_updated.emit(get_ping_ms())


func register_ping(ms: int):
	ping_samples = (ping_samples + [ms]).slice(-PING_SAMPLE_COUNT)


# Average ping in milliseconds
func get_ping_ms():
	if ping_samples.size() == 0:
		return 0
	return ping_samples.reduce(func(acc, x): return acc + x, 0) / ping_samples.size()


func set_host_id(id: int):
	host_id = id


func get_host_id():
	return host_id


func get_peer_id():
	if provider:
		return provider.get_peer_id()

	return -1


func get_peers():
	if provider:
		return provider.get_peers()

	return []


func get_unique_child_id():
	unique_child_id += 1
	return unique_child_id
