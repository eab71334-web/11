extends ExtendedRigidBody2D
class_name GrenadeLauncherBullet

const EXPLOSION_POWER = 50

var shooter_player_index: int = -1
var color: Color = Color("#426572")
var rotation_locked := true
var auto_detonate := false

@onready var sprite: Sprite2D = $Sprite2D
@onready var auto_detonate_timer: Timer = $AutoDetonateTimer


func _ready():
	super._ready()
	RPC.register_method(self, "set_shooter", RPC.RELIABLE)

	ZIndex.set_layer(self, ZIndex.WEAPON, 1)
	self.modulate = color

	ArenaContext.background_shadow_canvas.add_shadow_node(sprite)

	impact_sound = Audio.get_fx_source(Audio.sfx.METALLIC_CLINK_SHORT)
	impact_force_threshold = 150.0

	if ArenaContext.hosting:
		health_component.receive_damage.connect(_on_receive_damage)
		self.lock_rotation = true
		self.receive_impact.connect(_on_impact)
		if auto_detonate:
			auto_detonate_timer.start()
			auto_detonate_timer.timeout.connect(detonate)


func _local_physics_process(delta):
	super._local_physics_process(delta)

	# Make the bullet rotate along its trajectory, until it hits something
	if rotation_locked:
		self.global_rotation = self.linear_velocity.angle()


func _on_impact(_impacts):
	if rotation_locked:
		rotation_locked = false
		await Timeout.next_physics_frame()
		self.lock_rotation = false
		await Timeout.next_physics_frame()
		self.apply_torque_impulse(1000 * sign(self.linear_velocity.x))


func apply_action_throw(impulse: Vector2, thrower: Character):
	super.apply_action_throw(impulse, thrower)
	set_shooter(thrower.player_index)

	await Timeout.seconds(0.5)
	self.detonate()


func set_shooter(player_index: int):
	RPC.call_rpc_clients(self, "set_shooter", [player_index])
	shooter_player_index = player_index
	var character = ArenaContext.arena.get_character_by_index(player_index)
	if character:
		color = character.initial_player_color
		self.modulate = color


func detonate():
	var shooter = ArenaContext.arena.get_character_by_index(shooter_player_index)
	ArenaContext.explosion_manager.explode_at(
		{
			position = global_position,
			radius = 150,
			power = EXPLOSION_POWER,
			source_object = self,
			source_character = shooter,
			immune_characters = [shooter] if shooter else [],
			shade = color.lightened(0.55)
		}
	)
	self.destroy()


func destroy():
	super.destroy()
	ArenaContext.background_shadow_canvas.remove_shadow_node(sprite)


func _on_receive_damage(damage: DamageEntity):
	if damage.source_character and shooter_player_index > -1:
		if damage.source_character.player_index != shooter_player_index:
			set_shooter(damage.source_character.player_index)
		await Timeout.seconds(0.5)
		self.detonate()
	else:
		await Timeout.seconds(0.1)
		self.detonate()
