extends Node2D

const OFFSET = Vector2(0, -60)
const APPEAR_COOLDOWN_MS = 5000
const BASE_SCALE = 0.75
const MAX_APPEAR_TIMES = 5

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

var active := false
var last_appear_time := -INF
static var global_appear_count := 0


func _ready():
	RPC.register_method(self, "appear", RPC.RELIABLE)

	ZIndex.set_layer(self, ZIndex.ITEM_CONTROL_PROMPT)

	item_rigid_body.grab.connect(_on_grab)
	item_rigid_body.grab_release.connect(_on_release)
	disappear_timer.timeout.connect(disappear)
	label.text = verb


func _process(_delta):
	var camera = get_viewport().get_camera_2d()
	self.global_position = item_rigid_body.global_position + OFFSET
	self.global_rotation = 0
	self.scale = scale_spring.get_value() / min(2.5, camera.zoom.x) * BASE_SCALE
	container.modulate.a = opacity_spring.get_value()


func _physics_process(_delta):
	if active:
		for character in item_rigid_body.get_holding_characters():
			if character.input.is_action_just_pressed("ACTION"):
				disappear()


func _on_grab(character: Character, _hand):
	if active:
		return

	var slot = (
		ArenaContext
		. match_data
		. player_slots
		. filter(func(s): return s.player_index == character.player_index)
		. pop_front()
	)
	if not slot:
		return

	if slot.player_steam_id == Steam.getSteamID():
		appear(character.player_index)
	else:
		RPC.call_rpc_id(self, slot.player_steam_id, "appear", [character.player_index])


func _on_release(_character, _hand):
	if not active:
		return

	if item_rigid_body.get_holding_characters().size() == 0:
		disappear()


func appear(player_index: int):
	if global_appear_count >= MAX_APPEAR_TIMES:
		return

	if (Time.get_ticks_msec() - last_appear_time) < APPEAR_COOLDOWN_MS:
		return

	container.show()
	control_prompt.set_input_type(InputManager.get_player_input(player_index).input_type)
	last_appear_time = Time.get_ticks_msec()
	global_appear_count += 1
	active = true
	opacity_spring.set_target(1.0)
	scale_spring.skip_to(Vector2.ZERO)
	scale_spring.set_target(Vector2.ONE)

	disappear_timer.start()


func disappear():
	active = false
	opacity_spring.set_target(0.0)
