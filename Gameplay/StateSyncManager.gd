extends Node

class_name StateSyncManager

const MAX_STATES_PER_PACKET := 100

const MIN_BUFFER_TIME_MS := 50.0
const MAX_BUFFER_TIME_MS := 100.0
# Wi-Fi / phone hotspots have uneven delays: phones may buffer longer so movement stays smooth
const MAX_BUFFER_TIME_MOBILE_MS := 220.0

const ENCODED_POS_PRECISION := 0.1
const ENCODED_ROT_PRECISION := 0.2

const ENCODED_PATH_BITS := 24
const ENCODED_POS_BITS := 18  # This gives us a maximum value of ~13,000 in either direction, with a precision of 0.1 pixels
const ENCODED_ROT_BITS := 12  # This is enough to express positive and negative rotation with a precision of 0.2 degrees
const ENCODED_STATE_BITS := [
	ENCODED_PATH_BITS, ENCODED_POS_BITS, ENCODED_POS_BITS, ENCODED_ROT_BITS
]

const ENCODED_POS_MAX_VALUE := 2 ** ENCODED_POS_BITS - 1

# We send everything as unsigned integers, so we add these values during encoding to always make it
# positive and subtract by the same amount to get back to the original value (which can be negative)
const ENCODED_POS_POSITIVE_OFFSET := 2 ** (ENCODED_POS_BITS - 1)
const ENCODED_ROT_POSITIVE_OFFSET := 2 ** (ENCODED_ROT_BITS - 1)

static var buffer_time := MIN_BUFFER_TIME_MS

var states := []

var path_root := ""
var node_path_map := {}
var node_state_map := {}
var node_register_queue := []
var start_time := -1
var start_time_set := false

var sync_time := -1
var sync_time_frame := -1
var most_recent_received_time := -1


func _ready():
	RPC.register_method(
		self, "sync_state", RPC.UNRELIABLE, RPC.AUTHORITY, RPC.CHANNEL_STATE_SYNC_MANAGER
	)


func _process(delta):
	if not RPC.is_server():
		adjust_buffer(delta)


func _physics_process(_delta):
	if RPC.is_server() and states.size():
		var server_time = Time.get_ticks_msec() - start_time
		if not start_time_set:
			start_time_set = true
			start_time = Time.get_ticks_msec()
			server_time = 0

		while states.size() > 0:
			# TODO: Compare the size here to what eventually gets sent in SteamNetwork._rpc
			RPC.call_rpc_clients(
				self,
				"sync_state",
				[encode_states(states.slice(0, MAX_STATES_PER_PACKET)), server_time]
			)
			states = states.slice(MAX_STATES_PER_PACKET)


static func max_buffer_time() -> float:
	return MAX_BUFFER_TIME_MOBILE_MS if Build.is_mobile else MAX_BUFFER_TIME_MS


func adjust_buffer(delta):
	if not start_time_set:
		return

	var delay = get_delay()
	if delay < 0:
		# We're missing updates from the server, grow buffer
		buffer_time = min(
			max_buffer_time(), buffer_time + (max_buffer_time() - MIN_BUFFER_TIME_MS) * 2 * delta
		)
	elif delay > buffer_time:
		# Catch up to the server if we're too far behind
		start_time -= (delta * 1000) * 0.1

	# Slowly shrink buffer
	buffer_time = max(
		MIN_BUFFER_TIME_MS, buffer_time - ((max_buffer_time() - MIN_BUFFER_TIME_MS) * 0.1 * delta)
	)


func register_node(node: Node):
	if not path_root:
		node_register_queue.append(node)
		return

	var path_hash = get_path_hash(node)
	if node_path_map.has(path_hash) and is_instance_valid(node_path_map[path_hash]):
		assert(
			false,
			(
				"Hash collision on node path %s and %s"
				% [node.get_path(), node_path_map[path_hash].get_path()]
			)
		)

	node_path_map[path_hash] = node
	return path_hash


func flush_node_register_queue():
	for node in node_register_queue:
		register_node(node)
	node_register_queue = []


func clear_nodes():
	path_root = ""
	node_path_map.clear()


func set_node_path_root(path: String):
	path_root = path
	if path:
		flush_node_register_queue()


func register_state(node_hash: int, pos: Vector2, rot: float):
	assert(path_root != "", "Path root not set")
	assert(node_path_map.has(node_hash), "Node not registered")

	states.append([node_hash, pos, rot])


func get_path_hash(node: Node):
	var path = str(node.get_path())
	assert(
		path.begins_with(path_root),
		"Node path %s does not begin with path root %s" % [path, path_root]
	)
	var short_path = path.replace(path_root, "")
	return short_path.hash() & ((1 << ENCODED_PATH_BITS) - 1)


func encode_states(states_to_encode: Array):
	var values = []
	var bit_sizes = []
	for i in states_to_encode.size():
		var state = states_to_encode[i]
		values.append(state[0])
		(
			values
			. append(
				clamp(
					int(round(state[1].x / ENCODED_POS_PRECISION)) + ENCODED_POS_POSITIVE_OFFSET,
					0,
					ENCODED_POS_MAX_VALUE,
				)
			)
		)
		(
			values
			. append(
				clamp(
					int(round(state[1].y / ENCODED_POS_PRECISION)) + ENCODED_POS_POSITIVE_OFFSET,
					0,
					ENCODED_POS_MAX_VALUE,
				)
			)
		)
		values.append(
			int(round(rad_to_deg(state[2]) / ENCODED_ROT_PRECISION)) + ENCODED_ROT_POSITIVE_OFFSET
		)

		bit_sizes.append_array([32, 18, 18, 12])

	return bit_pack_byte_array(values, ENCODED_STATE_BITS)


func decode_states(states_to_decode: Array):
	var decoded_states = bit_unpack_byte_array(states_to_decode, ENCODED_STATE_BITS)
	var values = []
	var i = 0
	while i < decoded_states.size():
		values.append(
			[
				decoded_states[i],
				Vector2(
					(decoded_states[i + 1] - ENCODED_POS_POSITIVE_OFFSET) * ENCODED_POS_PRECISION,
					(decoded_states[i + 2] - ENCODED_POS_POSITIVE_OFFSET) * ENCODED_POS_PRECISION
				),
				deg_to_rad(
					(decoded_states[i + 3] - ENCODED_ROT_POSITIVE_OFFSET) * ENCODED_ROT_PRECISION
				)
			]
		)
		i += 4

	return values


func sync_state(encoded_states: PackedByteArray, time: int):
	most_recent_received_time = max(most_recent_received_time, time)
	if not start_time_set:
		start_time = Time.get_ticks_msec() - time
		start_time_set = true

	var new_states = decode_states(encoded_states)

	for state in new_states:
		if not node_state_map.has(state[0]):
			node_state_map[state[0]] = []

		node_state_map[state[0]].append(state.slice(1) + [time])


func get_current_state(node_hash: int):
	var current_time = get_sync_time()
	if current_time < 0:
		return null

	# Stop extrapolating if we're missing too many updates
	if get_delay() < 0:
		return null

	if not node_state_map.has(node_hash):
		return null

	var node_states = node_state_map[node_hash]
	if not node_states.size():
		return null

	var closest_state_before = null
	var closest_state_after = null

	# State is [pos, rot, time]
	for state in node_states:
		var delta = state[2] - current_time
		var abs_delta = abs(delta)
		if delta < 0:
			if not closest_state_before or abs_delta < abs(closest_state_before[2] - current_time):
				closest_state_before = state
		else:
			if not closest_state_after or abs_delta < abs(closest_state_after[2] - current_time):
				closest_state_after = state

	if not closest_state_after:
		if not closest_state_before or node_states.size() < 2:
			return null

		node_states.sort_custom(func(a, b): return a[-1] < b[-1])

		# Extrapolate based on the last two states
		closest_state_before = node_states[-2]
		closest_state_after = node_states[-1]

	if not (closest_state_before and closest_state_after):
		return null

	var lerp_point = (
		(current_time - closest_state_before[-1])
		/ float(closest_state_after[-1] - closest_state_before[-1])
	)

	if node_states.size() > 3:
		node_state_map[node_hash] = node_states.filter(
			func(state): return state[-1] >= closest_state_before[2]
		)

	return [
		lerp(closest_state_before[0], closest_state_after[0], lerp_point),
		lerp_angle(closest_state_before[1], closest_state_after[1], lerp_point),
		lerp(closest_state_before[2], closest_state_after[2], lerp_point)
	]


func get_sync_time():
	# var frame = Engine.get_physics_frames()
	# if frame != sync_time_frame:
	# 	sync_time = Time.get_ticks_msec() - start_time - BUFFER_TIME_MS
	# 	sync_time_frame = frame

	# return sync_time
	return Time.get_ticks_msec() - start_time - buffer_time


func get_delay():
	return most_recent_received_time - get_sync_time()


func bit_pack_byte_array(values: Array, bit_sizes: Array) -> PackedByteArray:
	var arr = PackedByteArray()
	var current_byte = 0
	var current_bit = 0
	for i in values.size():
		var value = values[i]
		var bit_size = bit_sizes[i % bit_sizes.size()]
		for j in bit_size:
			var value_bit = (value >> (bit_size - j - 1)) & 1
			current_byte |= value_bit << (7 - current_bit)
			current_bit += 1
			if current_bit == 8:
				arr.append(current_byte)
				current_byte = 0
				current_bit = 0

	if current_bit > 0:
		arr.append(current_byte)

	return arr


func bit_unpack_byte_array(arr: PackedByteArray, bit_sizes: Array) -> Array:
	var values = []
	var current_byte = 0
	var current_bit = 0
	var i = 0
	while i < arr.size():
		var value = 0
		var bit_size = bit_sizes[values.size() % bit_sizes.size()]
		for j in bit_size:
			if current_bit == 0:
				current_byte = arr[i]
				i += 1
			value <<= 1
			value |= (current_byte >> (7 - current_bit)) & 1
			current_bit += 1
			if current_bit == 8:
				current_bit = 0
		values.append(value)

	return values
