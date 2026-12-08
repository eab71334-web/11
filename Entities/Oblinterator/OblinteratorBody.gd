extends ExtendedRigidBody2D

var default_grab_force_multiplier := 0.0
var shooting := false
var last_shot_frame := -1
var parent: Oblinterator = null

signal shooting_changed(new_value: bool)

@onready var stabilisers := [%StabiliserFront, %StabiliserBack]


func _ready():
	super._ready()
	RPC.register_method(self, "sync_shooting", RPC.RELIABLE)
	default_grab_force_multiplier = self.grab_force_multiplier
	parent = get_parent()

	if ArenaContext.hosting:
		self.grab_release.connect(_on_release)
		self.grab.connect(_on_grab)


func _local_physics_process(_delta):
	super._local_physics_process(_delta)
	var current_frame = Engine.get_physics_frames()
	self.grab_force_multiplier = 0.25 if shooting else default_grab_force_multiplier
	if shooting and last_shot_frame < current_frame - 1:
		sync_shooting(false)


func action_pressed(_hands):
	var character = _hands[0].parent
	character.action_prompt.disable_trigger(parent.shoot_prompt)


func action_held(_hands):
	var current_frame = Engine.get_physics_frames()
	last_shot_frame = current_frame

	if not shooting and not parent.cooldown:
		sync_shooting(true)


func sync_shooting(_shooting: bool):
	RPC.call_rpc_clients(self, "sync_shooting", [_shooting])
	shooting = _shooting
	emit_signal("shooting_changed", shooting)


func _on_release(_character: Character, _hand: Hand):
	if not held_by_anyone():
		for stabiliser in stabilisers:
			stabiliser.disabled = true


func _on_grab(_character: Character, _hand: Hand):
	for stabiliser in stabilisers:
		stabiliser.disabled = false
