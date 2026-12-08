extends Node

class_name Spring

const FPS = 60
const REST_THRESHOLD = 0.01

var start: Variant = 0.0
var value: Variant = 0.0
var target: Variant = 1.0
var stiffness: Variant = 170
var damping: Variant = 25
var synced := false

var animated_node: Node = null
var animated_prop: NodePath

var auto_destroy := false

var velocity: Variant = 0.0
var elapsed_time := 0.0
var frame := 0
var is_completed := false

signal completed


func _init(params: Dictionary = {}):
	RPC.register_method(self, "set_target", RPC.RELIABLE)
	RPC.register_method(self, "skip_to", RPC.RELIABLE)
	RPC.register_method(self, "add_velocity", RPC.RELIABLE)

	start = params.get("start", start)
	target = params.get("target", target)
	stiffness = params.get("stiffness", stiffness)
	damping = params.get("damping", damping)
	elapsed_time = -params.get("delay", 0.0)
	synced = params.get("synced", synced)

	animated_node = params.get("animated_node", animated_node)
	animated_prop = NodePath(params.get("animated_prop", animated_prop))

	auto_destroy = params.get("auto_destroy", auto_destroy)

	velocity = (
		params.get(
			"start_velocity", Vector2.ZERO as Variant if start is Vector2 else 0.0 as Variant
		)
		* FPS
	)
	set_value(start)

	if params.has("add_to"):
		params["add_to"].add_child(self, true)


func _process(delta: float):
	elapsed_time += delta

	if elapsed_time > 0.0:
		var previous_frame = frame
		frame = int(floor(elapsed_time * FPS))
		if not is_completed:
			for _i in range(0, frame - previous_frame):
				process_fixed()


func process_fixed():
	var displacement = target - value
	if _is_zero_approx(displacement) and _is_zero_approx(velocity):
		skip_to(target)
	else:
		var acceleration = stiffness * displacement - velocity * damping

		velocity += acceleration / FPS
		set_value(value + velocity / FPS)


func set_target(new_target: Variant):
	if self.synced:
		RPC.call_rpc_clients(self, "set_target", [new_target])
	target = new_target
	set_is_completed(false)


func add_velocity(added_velocity: Variant):
	if self.synced:
		RPC.call_rpc_clients(self, "add_velocity", [added_velocity])
	velocity += added_velocity * FPS
	set_is_completed(false)


func skip_to(new_value: Variant):
	if self.synced:
		RPC.call_rpc_clients(self, "skip_to", [new_value])
	set_value(new_value)
	target = new_value
	velocity = Vector2.ZERO as Variant if velocity is Vector2 else 0.0
	if not is_completed:
		set_is_completed(true)


func get_value():
	return value


func set_value(new_value: Variant):
	value = new_value
	update_animated_node()


func set_is_completed(new_value: bool):
	is_completed = new_value
	if is_completed:
		emit_signal("completed")
		if auto_destroy:
			queue_free()


func update_animated_node():
	if not (is_instance_valid(animated_node) and animated_prop):
		return

	animated_node.set_indexed(animated_prop, value)


func _is_zero_approx(val: Variant):
	if val is Vector2:
		return abs(val.x) < REST_THRESHOLD and abs(val.y) < REST_THRESHOLD

	return abs(val) < REST_THRESHOLD


static func fade_out(node: Node, property_override: Dictionary = {}):
	var props = {
		start = 1.0,
		target = 0.0,
		animated_prop = "modulate:a",
		animated_node = node,
		stiffness = 100,
		damping = 10
	}

	props.merge(property_override, true)

	var spring = Spring.new(props)
	node.get_parent().add_child(spring, true)

	return spring
