extends Control

class_name ControlPrompt

@export var action := "JUMP"
@export var input_type: InputManager.InputType = InputManager.InputType.CONTROLLER
@export var disabled := false
@export var input_index := 0

# TODO: Figure this out if these will be remappable in the future
@onready var sprite_overrides = {
	"LH_MOVE": {"controller": [$LeftStick], "keyboard": [$Mouse]},
	"RH_MOVE": {"controller": [$RightStick], "keyboard": [$Mouse]},
	"LH_GRAB": {"controller": [$LT], "keyboard": [$LeftClick, $LeftClick]},
	"RH_GRAB": {"controller": [$RT], "keyboard": [$RightClick, $RightClick]},
}
@onready var key_icon := %KeyIcon as Control
@onready var key_text := %KeyText as Label

var key_style_overrides = {
	"4194305":
	{
		text = "Esc",
		font_size = 24,
	},
	"4194306": {text = "Tab", width = 96},
	"4194309": {text = "Enter", width = 154},
	"4194326": {text = "Ctrl", width = 132},
	"32": {text = "Space", width = 154},
}


func _ready():
	show_sprite()
	update_disabled_style()


func show_sprite():
	for child in get_children():
		child.hide()

	var events = InputMap.action_get_events(action).filter(
		func(event): return (
			event is InputEventJoypadButton
			if input_type == InputManager.InputType.CONTROLLER
			else (event is InputEventKey)
		)
	)
	var sprite = null
	if action in sprite_overrides:
		sprite = sprite_overrides[action][
			"controller" if input_type == InputManager.InputType.CONTROLLER else "keyboard"
		][input_index]

	if sprite == null and events.size() > 0:
		sprite = get_button_sprite(events[input_index])

	# Still no sprite, handle keyboard key when applicable
	if sprite == null and events.size() > 0 and input_type == InputManager.InputType.KEYBOARD_MOUSE:
		key_icon.show()

		var styles = key_style_overrides.get(str(events[input_index].physical_keycode), {})

		key_icon.size.x = styles.get("width", 70)
		self.custom_minimum_size.x = key_icon.size.x
		key_text.text = styles.get("text", events[input_index].as_text_physical_keycode())
		key_text.add_theme_font_size_override("font_size", styles.get("font_size", 36))

	if sprite:
		self.custom_minimum_size = sprite.texture.get_size() + Vector2.ONE
		sprite.show()


func get_button_sprite(event: InputEvent):
	var type = "controller" if event is InputEventJoypadButton else "keyboard"
	var button = event.button_index if type == "controller" else event.physical_keycode

	match [type, button]:
		["controller", 0]:
			return $A
		["controller", 1]:
			return $B
		["controller", 2]:
			return $X
		["controller", 3]:
			return $Y
		["controller", 4]:
			return $Select
		["controller", 7]:
			return $LB
		["controller", 8]:
			return $RB
		["controller", 7]:
			return $LB
		["controller", 8]:
			return $RB
		["controller", 6]:
			return $Start

	return null


func update_disabled_style():
	if disabled:
		self.modulate = Color(0.75, 0.75, 0.75)
	else:
		self.modulate = Color(1, 1, 1)


func disable():
	disabled = true
	update_disabled_style()


func enable():
	disabled = false
	update_disabled_style()


func set_input_type(type: InputManager.InputType):
	input_type = type
	show_sprite()
