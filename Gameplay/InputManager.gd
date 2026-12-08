extends Node

var player_inputs: Array[PlayerInput] = []
var stored_input_modes: Array[InputMode] = []
var player_input_map := {}
var actions := {}
var focus_only := false

enum InputType {
	CONTROLLER,
	KEYBOARD_MOUSE,
	TOUCH,
}

enum InputMode {
	DISABLED,
	LOCAL,
	SYNCED_OUT,
	SYNCED_IN,
}


func _ready():
	for i in 4:
		setup_device_actions(i)
		var input = PlayerInput.new(i)
		add_child(input, true)
		player_inputs.append(input)

	setup_keyboard_mouse_actions()


func setup_device_actions(device_index: int):
	var suffix = get_action_suffix(device_index)
	# Find all controller inputs, and add new actions that are device-specific
	for base_action in get_filtered_actions():
		actions[base_action + suffix] = base_action
		# Ensure the action hasn't already been added in another scene.
		if not base_action.ends_with(suffix):
			duplicate_action(base_action, device_index)


func duplicate_action(base_action: String, device_index: int):
	var new_action = base_action + get_action_suffix(device_index)
	var events = InputMap.action_get_events(base_action)

	for event in events:
		var controller_event := event is InputEventJoypadButton or event is InputEventJoypadMotion

		if controller_event:
			var new_event = event.duplicate()
			new_event.device = device_index
			if InputMap.has_action(new_action):
				InputMap.action_add_event(new_action, new_event)
			else:
				var base_deadzone = InputMap.action_get_deadzone(base_action)
				InputMap.add_action(new_action, base_deadzone)
				InputMap.action_add_event(new_action, new_event)


func setup_keyboard_mouse_actions():
	var suffix = get_action_suffix("keyboard_mouse")

	for base_action in get_filtered_actions():
		var events = InputMap.action_get_events(base_action)
		var new_action = base_action + suffix
		actions[new_action] = base_action

		for event in events:
			var keyboard_mouse_event := (
				event is InputEventKey
				or event is InputEventMouseButton
				or event is InputEventMouseMotion
			)

			if keyboard_mouse_event:
				var new_event = event.duplicate()
				if InputMap.has_action(new_action):
					InputMap.action_add_event(new_action, new_event)
				else:
					var base_deadzone = InputMap.action_get_deadzone(base_action)
					InputMap.add_action(new_action, base_deadzone)
					InputMap.action_add_event(new_action, new_event)


func disable_all_local_inputs():
	if stored_input_modes.size():
		return

	stored_input_modes.clear()

	for input in player_inputs:
		stored_input_modes.append(input.input_mode)
		if input.is_local():
			input.set_input_mode(InputMode.DISABLED)


func restore_all_inputs():
	if not stored_input_modes.size():
		return

	for i in player_inputs.size():
		var input = player_inputs[i]
		input.set_input_mode(stored_input_modes[i])

	stored_input_modes.clear()


func set_focus_only(_focus_only: bool):
	self.focus_only = _focus_only


# Skip all predefined actions starting with ui
func get_filtered_actions():
	return InputMap.get_actions().filter(
		func(action: String): return not (action.begins_with("ui") or actions.has(action))
	)


func get_action_suffix(index: Variant):
	return "_d_%s" % index


func get_player_inputs():
	return player_inputs


func get_player_input(player_index: int):
	return player_inputs[player_index]


func reset():
	player_input_map.clear()
	for input in player_inputs:
		input.reset()
