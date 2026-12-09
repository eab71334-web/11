extends Node2D
class_name PlayerInput

signal input_type_changed(input_type: InputManager.InputType)
signal input_mode_changed(input_mode: InputManager.InputMode)

const MAX_MOUSE_DISTANCE := 200.0
const MOUSE_VECTOR_DEADZONE = 0.15

var device_index := -1
var actions: Dictionary = {}
var input_type: InputManager.InputType = InputManager.InputType.CONTROLLER
var input_mode := InputManager.InputMode.LOCAL

# ---- Touch state ----
var _touch_lh_vector  := Vector2.ZERO
var _touch_rh_vector  := Vector2.ZERO
var _touch_pressed    := {}   # action -> bool (pressed)
# physics frame in which the press/release arrived (events land between
# physics frames, so "just" means: the first physics frame after that)
var _touch_press_frame := {}
var _touch_release_frame := {}


func set_touch_lh_vector(v: Vector2):
	_touch_lh_vector = v

func set_touch_rh_vector(v: Vector2):
	_touch_rh_vector = v

func touch_press(action: String):
	if _touch_pressed.get(action, false):
		return
	_touch_pressed[action] = true
	_touch_press_frame[action] = Engine.get_physics_frames()

func touch_release(action: String):
	if not _touch_pressed.get(action, false):
		return
	_touch_pressed[action] = false
	_touch_release_frame[action] = Engine.get_physics_frames()

func _touch_just_pressed(action: String) -> bool:
	return _touch_press_frame.get(action, -10) + 1 == Engine.get_physics_frames()

func _touch_just_released(action: String) -> bool:
	return _touch_release_frame.get(action, -10) + 1 == Engine.get_physics_frames()

var relative_mouse_position := Vector2.ZERO

var synced_input_vectors: Dictionary = {
	"LH_MOVE": Vector2.ZERO,
	"RH_MOVE": Vector2.ZERO,
}
var synced_mouse_vector: Vector2 = Vector2.ZERO

var synced_actions_base := {
	"LH_GRAB": false,
	"RH_GRAB": false,
	"JUMP": false,
	"ACTION": false,
}

var synced_actions_pressed := synced_actions_base.duplicate()
var synced_actions_just_pressed := synced_actions_base.duplicate()
var synced_actions_just_released := synced_actions_base.duplicate()

var is_vibrating_continuously := false


func _init(_device_index: int, _input_type := input_type):
	self.process_physics_priority = -1
	self.device_index = _device_index
	self.input_type = _input_type


func _ready():
	RPC.register_method(
		self, "sync_input_vectors", RPC.UNRELIABLE, RPC.ANY_PEER, RPC.CHANNEL_PLAYER_INPUT_VECTORS
	)
	RPC.register_method(
		self, "sync_mouse_vector", RPC.UNRELIABLE, RPC.ANY_PEER, RPC.CHANNEL_PLAYER_INPUT_VECTORS
	)

	# TODO: See if UNRELIABLE works well enough here
	RPC.register_method(
		self, "sync_buttons_pressed", RPC.RELIABLE, RPC.ANY_PEER, RPC.CHANNEL_PLAYER_INPUT_BUTTONS
	)
	RPC.register_method(
		self, "sync_buttons_released", RPC.RELIABLE, RPC.ANY_PEER, RPC.CHANNEL_PLAYER_INPUT_BUTTONS
	)


func _physics_process(_delta):
	if self.input_mode == InputManager.InputMode.SYNCED_OUT:
		if is_keyboard_mouse():
			RPC.call_rpc_host(self, "sync_mouse_vector", [get_mouse_vector()])
		else:
			RPC.call_rpc_host(
				self, "sync_input_vectors", [get_vector("LH_MOVE"), get_vector("RH_MOVE")]
			)

		var just_pressed_actions: Array[String] = []
		var just_released_actions: Array[String] = []
		for action in synced_actions_base.keys():
			if is_action_just_pressed(action):
				just_pressed_actions.append(action)
			elif is_action_just_released(action):
				just_released_actions.append(action)

		if just_pressed_actions.size() > 0:
			RPC.call_rpc_host(self, "sync_buttons_pressed", [",".join(just_pressed_actions)])
		if just_released_actions.size() > 0:
			RPC.call_rpc_host(self, "sync_buttons_released", [",".join(just_released_actions)])


func _input(input: InputEvent):
	if (not self.input_active()) or self.input_type != InputManager.InputType.KEYBOARD_MOUSE:
		return

	if input is InputEventMouseMotion:
		relative_mouse_position = (relative_mouse_position + input.relative).limit_length(
			MAX_MOUSE_DISTANCE
		)


func sync_input_vectors(lh_move_vector: Vector2, rh_move_vector: Vector2):
	set_input_type(InputManager.InputType.CONTROLLER)
	synced_input_vectors["LH_MOVE"] = lh_move_vector
	synced_input_vectors["RH_MOVE"] = rh_move_vector


func sync_mouse_vector(mouse_vector: Vector2):
	set_input_type(InputManager.InputType.KEYBOARD_MOUSE)
	synced_mouse_vector = mouse_vector


func sync_buttons_pressed(button_string: String):
	# We don't know when exactly this will be called, so we wait one frame first to make sure
	# the just pressed action is active for a whole physics frame.
	await get_tree().physics_frame

	var buttons = button_string.split(",")
	for button in buttons:
		synced_actions_just_pressed[button] = true
		synced_actions_pressed[button] = true

	await get_tree().physics_frame
	for button in buttons:
		synced_actions_just_pressed[button] = false


func sync_buttons_released(button_string: String):
	# We don't know when exactly this will be called, so we wait one frame first to make sure
	# the just pressed action is active for a whole physics frame.
	await get_tree().physics_frame

	var buttons = button_string.split(",")
	for button in buttons:
		synced_actions_just_released[button] = true
		synced_actions_pressed[button] = false

	await get_tree().physics_frame
	for button in buttons:
		synced_actions_just_released[button] = false


func is_action_just_pressed(action: String):
	if self.input_mode == InputManager.InputMode.SYNCED_IN:
		return synced_actions_just_pressed[action]

	if is_touch():
		return _touch_just_pressed(action)

	if not input_active():
		return false

	var suffixed = get_suffixed_action(action)
	return Input.is_action_just_pressed(suffixed) and Input.is_action_pressed(suffixed)


func is_action_pressed(action: String):
	if self.input_mode == InputManager.InputMode.SYNCED_IN:
		return synced_actions_pressed[action]

	if is_touch():
		return _touch_pressed.get(action, false)

	if not input_active():
		return false

	return Input.is_action_pressed(get_suffixed_action(action))


func is_action_just_released(action: String):
	if self.input_mode == InputManager.InputMode.SYNCED_IN:
		return synced_actions_just_released[action]

	if is_touch():
		return _touch_just_released(action)

	if not input_active():
		return false

	var suffixed = get_suffixed_action(action)
	return Input.is_action_just_released(suffixed) and not Input.is_action_pressed(suffixed)


func get_vector(
	action_base: String,
):
	if self.input_mode == InputManager.InputMode.SYNCED_IN:
		return synced_input_vectors[action_base]

	if is_touch():
		return _touch_lh_vector if action_base == "LH_MOVE" else _touch_rh_vector

	if not input_active():
		return Vector2.ZERO

	return Input.get_vector(
		get_suffixed_action("%s_%s" % [action_base, "LEFT"]),
		get_suffixed_action("%s_%s" % [action_base, "RIGHT"]),
		get_suffixed_action("%s_%s" % [action_base, "UP"]),
		get_suffixed_action("%s_%s" % [action_base, "DOWN"])
	)


func get_mouse_vector():
	if self.input_mode == InputManager.InputMode.SYNCED_IN:
		return synced_mouse_vector

	var vector = relative_mouse_position / MAX_MOUSE_DISTANCE
	if vector.length() < MOUSE_VECTOR_DEADZONE:
		return Vector2.ZERO

	return vector


func set_input_type(type: InputManager.InputType):
	if self.input_type == type:
		return

	if type == InputManager.InputType.KEYBOARD_MOUSE:
		self.reset_mouse_position()
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	elif type == InputManager.InputType.CONTROLLER:
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	elif type == InputManager.InputType.TOUCH:
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

	self.input_type = type
	input_type_changed.emit(type)


func set_input_mode(mode: InputManager.InputMode):
	if self.input_mode == mode:
		return

	if (
		mode == InputManager.InputMode.DISABLED
		and self.is_local()
		and self.input_type == InputManager.InputType.KEYBOARD_MOUSE
	):
		self.reset_mouse_position()
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

	elif (
		(mode == InputManager.InputMode.LOCAL or mode == InputManager.InputMode.SYNCED_OUT)
		and self.input_mode == InputManager.InputMode.DISABLED
		and self.input_type == InputManager.InputType.KEYBOARD_MOUSE
	):
		self.reset_mouse_position()
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)

	self.input_mode = mode
	input_mode_changed.emit(mode)


func set_device_index(_device_index: int):
	self.device_index = _device_index


func get_suffixed_action(action: String):
	return (
		action
		+ InputManager.get_action_suffix(str(device_index) if is_controller() else "keyboard_mouse")
	)


func is_keyboard_mouse():
	return input_type == InputManager.InputType.KEYBOARD_MOUSE


func is_controller():
	return input_type == InputManager.InputType.CONTROLLER


func is_touch():
	return input_type == InputManager.InputType.TOUCH


func input_active():
	if input_mode == InputManager.InputMode.DISABLED:
		return false

	if InputManager.focus_only:
		return get_window().has_focus()

	return true


func is_local():
	return (
		input_mode == InputManager.InputMode.LOCAL
		or input_mode == InputManager.InputMode.SYNCED_OUT
	)


func start_joy_vibration(weak_magnitude: float, strong_magnitude: float, duration: float = 0):
	if not is_controller():
		return

	if not Settings.user_prefs.controller_vibration:
		return

	Input.start_joy_vibration(device_index, weak_magnitude, strong_magnitude, duration)


# Keep calling this function to keep the controller vibrating
func start_continuous_joy_vibration(weak_magnitude: float, strong_magnitude: float):
	if not is_controller():
		return

	if is_vibrating_continuously:
		return

	is_vibrating_continuously = true
	start_joy_vibration(weak_magnitude, strong_magnitude, .5)

	await Timeout.seconds(0.2)

	is_vibrating_continuously = false


func stop_joy_vibration():
	if not is_controller():
		return

	is_vibrating_continuously = false
	Input.stop_joy_vibration(device_index)


func reset_mouse_position():
	relative_mouse_position = Vector2.ZERO


func reset():
	self.set_input_mode(InputManager.InputMode.LOCAL)
	if is_touch():
		return
	self.set_input_type(InputManager.InputType.CONTROLLER)
