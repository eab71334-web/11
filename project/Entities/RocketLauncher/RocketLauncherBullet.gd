extends ExtendedRigidBody2D
class_name RocketLauncherBullet

const CONSTANT_FORCE = 100.0
const EXPLOSION_POWER = 50
const TARGET_ANGLE_CHANGE_SPEED = 1.0

var shooter_player_index: int = -1
var color: Color = Color("#426572")
var shooting_rocket_launcher_path: NodePath
var shooting_rocket_launcher: ExtendedRigidBody2D = null

@onready var target_spring: Spring = Spring.new(
	{add_to = self, start = Vector2.ZERO, target = Vector2.ZERO, damping = 100}
)
@onready var back_thruster_particles: GPUParticles2D = $%BackThrusterParticles
@onready var sprite: Sprite2D = $Sprite2D
@onready var hit_area: Area2D = $HitArea
@onready var thrust_audio = $ThrustAudio as AudioStreamPlayer2D


func _ready():
	super._ready()
	RPC.register_method(self, "set_shooter", RPC.RELIABLE)

	ZIndex.set_layer(self, ZIndex.WEAPON, 1)
	self.modulate = color

	if shooting_rocket_launcher_path and has_node(shooting_rocket_launcher_path):
		shooting_rocket_launcher = get_node(shooting_rocket_launcher_path)

	ArenaContext.particle_canvas.register_particle_system(self, "back_thruster_particles")
	ArenaContext.background_shadow_canvas.add_shadow_node(sprite)
	thrust_audio.play()

	self.left_game_bounds.connect(func(_edge): self.destroy())

	if ArenaContext.hosting:
		self.hit_area.body_entered.connect(_on_hit)
		self.health_component.receive_damage.connect(_on_receive_damage)


func _local_physics_process(delta):
	super._local_physics_process(delta)

	self.global_rotation = self.linear_velocity.angle()
	update_lock_on_target()
	adjust_force()


func get_lock_on_node():
	if not is_instance_valid(shooting_rocket_launcher):
		return null

	return shooting_rocket_launcher.lock_on_node


func get_lock_on_offset():
	if not is_instance_valid(shooting_rocket_launcher):
		return Vector2.ZERO

	return shooting_rocket_launcher.lock_on_offset


func adjust_force():
	var springed_target = target_spring.get_value()
	var dot = self.linear_velocity.normalized().dot(self.constant_force.normalized())
	var force_multiplier = max((-dot + 2.0) * 3.5, 1.0)
	var compensated_target = springed_target - self.global_position

	if get_lock_on_node():
		force_multiplier *= 7.5

	if compensated_target.length() > 250 and dot < 0.6:
		compensated_target -= linear_velocity

	self.constant_force = (
		Vector2.RIGHT.rotated(compensated_target.angle()) * CONSTANT_FORCE * force_multiplier
	)


func update_lock_on_target():
	var lock_on_node = get_lock_on_node()
	var lock_on_offset = get_lock_on_offset()
	if not lock_on_node:
		return

	target_spring.set_target(lock_on_node.global_position + lock_on_offset)


func set_target(target: Vector2):
	var lock_on_node = get_lock_on_node()

	if lock_on_node:
		return

	if target_spring.get_value() == Vector2.ZERO:
		target_spring.skip_to(target)
	else:
		target_spring.set_target(target)


func lock_on(target_node: Node2D, target_offset: Vector2):
	target_spring.skip_to(target_node.global_position + target_offset)

	Audio.play_fx(
		Audio.sfx.ROCKET_LOCK_ON, {volume_db = -10, global_position = global_position, sync = true}
	)


func deflect(deflecting_character: Character):
	if shooter_player_index != deflecting_character.player_index:
		var target_character = ArenaContext.arena.get_character_by_index(shooter_player_index)
		set_shooter(deflecting_character.player_index)
		if target_character:
			lock_on(target_character.body, Vector2.ZERO)
			shooting_rocket_launcher.sync_lock_on(target_character.body.get_path(), Vector2.ZERO)


func apply_action_throw(impulse: Vector2, thrower: Character):
	super.apply_action_throw(impulse, thrower)
	if thrower.player_index != shooter_player_index:
		var target_character = ArenaContext.arena.get_character_by_index(shooter_player_index)
		set_shooter(thrower.player_index)
		if target_character:
			lock_on(target_character.body, Vector2.ZERO)
			shooting_rocket_launcher.sync_lock_on(target_character.body.get_path(), Vector2.ZERO)


func set_shooter(player_index: int):
	RPC.call_rpc_clients(self, "set_shooter", [player_index])
	shooter_player_index = player_index
	var character = ArenaContext.arena.get_character_by_index(player_index)
	if character:
		color = character.initial_player_color
		self.modulate = color


func destroy():
	super.destroy()
	ArenaContext.particle_canvas.unregister_particle_system(self, "back_thruster_particles")
	ArenaContext.background_shadow_canvas.remove_shadow_node(sprite)


func explode():
	health_component.receive_damage.disconnect(_on_receive_damage)

	var shooter = ArenaContext.arena.get_character_by_index(shooter_player_index)
	ArenaContext.explosion_manager.explode_at(
		{
			position = global_position,
			radius = 150 * 2,
			power = EXPLOSION_POWER,
			source_object = self,
			source_character = shooter,
			immune_characters = [shooter] if shooter else [],
			shade = color.lightened(0.55)
		}
	)
	self.destroy()


func _on_hit(node: Node2D):
	if node == shooting_rocket_launcher or node == self:
		return

	if (
		(node is CharacterBody and node.parent.player_index == shooter_player_index)
		or self.held_by_anyone()
	):
		return

	if node is ExtendedRigidBody2D and node.node_owner.has_method("apply_rocket_hit"):
		var should_hit = node.node_owner.apply_rocket_hit(self)
		if not should_hit:
			return

	explode()


func _on_receive_damage(damage: DamageEntity):
	if (
		damage.source_character
		and shooter_player_index > -1
		and damage.source_character.player_index != shooter_player_index
	):
		self.deflect(damage.source_character)
	else:
		self.explode()
