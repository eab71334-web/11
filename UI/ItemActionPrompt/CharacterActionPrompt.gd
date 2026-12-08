class_name CharacterActionPrompt

extends Node2D

const OFFSET = Vector2(0, -60)
const APPEAR_COOLDOWN_MS = 500
const BASE_SCALE = 0.75

@export var item_rigid_body: ExtendedRigidBody2D = null
@export var verb = "Use"

@onready var container := %Container as CanvasGroup
@onready var disappear_timer := %DisappearTimer as Timer
@onready var label := %Label as Label
@onready var control_prompt := %ControlPrompt as ControlPrompt
@onready var opacity_spring = (
	Spring
	. new(
		{
			add_to = self,
			start = 0.0,
			target = 0.0,
			stiffness = 350,
			damping = 35,
		}
	)
)
@onready var scale_spring = Spring.new(
	{add_to = self, start = Vector2.ZERO, target = Vector2.ZERO, stiffness = 350}
)

var character: Character
var active := false
var action_prompts_enabled := true
var last_appear_time := -INF
var trigger_key

static var global_appear_count := 0


func _ready():
	character = get_parent()

	trigger_key = get_trigger_key()

	Settings.user_prefs.preferences_saved.connect(_on_preferences_saved)

	RPC.register_method(self, "appear", RPC.RELIABLE)
	RPC.register_method(self, "disappear", RPC.RELIABLE)

	ZIndex.set_layer(self, ZIndex.ITEM_CONTROL_PROMPT)

	disappear_timer.timeout.connect(disappear)
	label.text = verb

	set_enabled(Settings.user_prefs.show_action_prompts)


func set_text(text: String):
	verb = text
	label.text = text


func _process(_delta):
	var camera = get_viewport().get_camera_2d()
	self.global_position = character.body.global_position + OFFSET
	self.global_rotation = 0
	self.scale = scale_spring.get_value() / min(2.5, camera.zoom.x) * BASE_SCALE
	container.modulate.a = opacity_spring.get_value()


func _physics_process(_delta):
	if active and is_instance_valid(item_rigid_body):
		for character in item_rigid_body.get_holding_characters():
			if character.input.is_action_just_pressed("ACTION"):
				disappear()


func _on_release(_character, _hand):
	if not active:
		return

	if item_rigid_body.get_holding_characters().size() == 0:
		disappear()


func get_trigger_key():
	return str(self.character.player_index)


func trigger(action_trigger: ActionTrigger):
	var slot = (
		ArenaContext
		. match_data
		. player_slots
		. filter(func(s): return s.player_index == character.player_index)
		. pop_front()
	)

	if not action_trigger.can_trigger(trigger_key):
		return

	action_trigger.trigger(trigger_key)

	if slot and slot.player_steam_id == Steam.getSteamID():
		appear(action_trigger.text, action_trigger.action)
	elif ArenaContext.hosting and slot:
		RPC.call_rpc_id(
			self, slot.player_steam_id, "appear", [action_trigger.text, action_trigger.action]
		)
	# For when you run indivudal levels
	else:
		appear(action_trigger.text, action_trigger.action)


func disable_trigger(action_trigger: ActionTrigger):
	action_trigger.disable_for_key(trigger_key)
	disappear()


func appear(text: String = "", action: String = ""):
	if not Settings.user_prefs.show_action_prompts:
		return

	if text.length() > 0:
		set_text(text)

	if action.length() > 0:
		control_prompt.action = action
		# fix icon?

	container.show()
	control_prompt.set_input_type(InputManager.get_player_input(character.player_index).input_type)
	last_appear_time = Time.get_ticks_msec()
	global_appear_count += 1
	active = true
	opacity_spring.set_target(1.0)
	scale_spring.skip_to(Vector2.ZERO)
	scale_spring.set_target(Vector2.ONE)

	disappear_timer.start()


func disappear():
	var slot = (
		ArenaContext
		. match_data
		. player_slots
		. filter(func(s): return s.player_index == character.player_index)
		. pop_front()
	)

	if ArenaContext.hosting and slot and slot.player_steam_id != Steam.getSteamID():
		RPC.call_rpc_id(self, slot.player_steam_id, "disappear", [])

	active = false
	opacity_spring.set_target(0.0)


func set_enabled(enabled: bool):
	if enabled:
		container.show()
	else:
		container.hide()

	action_prompts_enabled = enabled


func _on_preferences_saved():
	set_enabled(Settings.user_prefs.show_action_prompts)


# Utility node that triggers an action prompt
# when a character grabs the defined rigid body
class GrabActionTriggerContainer:
	extends Node
	@export var rigid_body: ExtendedRigidBody2D
	@export var reset_on_release = true
	var trigger: ActionTrigger

	# This is a list of triggers that can be reset when the character releases the item
	var reset_triggers = []

	func _ready():
		if is_instance_valid(rigid_body):
			rigid_body.grab.connect(_on_grab)
			rigid_body.grab_release.connect(_on_grab_release)

	func _on_grab(character: Character, _hand):
		character.action_prompt.trigger(trigger)

	func _on_grab_release(character: Character, _hand):
		character.action_prompt.disappear()

		# Let's show the prompt again if the character grabs the same type of item again
		if reset_on_release:
			for _trigger in reset_triggers:
				_trigger.reset_trigger(character.action_prompt.trigger_key)

	func _init(opts):
		trigger = opts.get("trigger", null)
		assert(trigger != null, "Trigger is required")
		rigid_body = opts.get("rigid_body", null)
		reset_triggers = opts.get("reset_triggers", [trigger])


class ActionTrigger:
	signal triggered(key: String)

	@export var text: String
	@export var action: String = "ACTION"
	@export var max_count = 5
	@export var disabled = false
	@export var max_resets = 3

	var count = 0
	var last_trigger_time = -INF

	var key_registry = {}

	func disable():
		disabled = true

	func disable_for_key(key: String):
		if key not in key_registry:
			register_key(key)

		key_registry[key].disabled = true

	func trigger(key: String):
		if not can_trigger(key):
			return

		triggered.emit(key)
		last_trigger_time = Time.get_ticks_msec()

		if key not in key_registry:
			register_key(key)

		key_registry[key].count += 1
		key_registry[key].last_trigger_time = last_trigger_time

		count += 1

	func register_key(key: String):
		key_registry[key] = {}
		key_registry[key].count = 0
		key_registry[key].disabled = false
		key_registry[key].last_trigger_time = -INF
		key_registry[key].num_resets = 0

	func reset_trigger(key: String):
		if key not in key_registry:
			register_key(key)

		if key_registry[key].last_trigger_time == -INF:
			return

		# We only reset keys that can't trigger. But this feels wonky as we
		# check last_trigger_time here.
		if can_trigger(key):
			return

		if key_registry[key].num_resets > max_resets:
			return

		key_registry[key].count = 0
		key_registry[key].last_trigger_time = -INF
		key_registry[key].num_resets += 1
		key_registry[key].disabled = false

		count = 0
		last_trigger_time = -INF

	func can_trigger(key: String):
		if disabled:
			return false

		if key not in key_registry:
			register_key(key)

		if key_registry[key].disabled:
			return false

		if key_registry[key].count >= max_count:
			return false

		return (Time.get_ticks_msec() - key_registry[key].last_trigger_time) > APPEAR_COOLDOWN_MS

	func _init(opts = {}):
		text = opts.get("text", "")
		action = opts.get("action", "ACTION")
		# source = opts.get("source", null)
