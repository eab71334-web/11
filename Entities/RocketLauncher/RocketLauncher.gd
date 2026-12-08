extends ExtendedRigidBody2D

class_name RocketLauncher

var BulletScene = preload("res://Entities/RocketLauncher/RocketLauncherBullet.tscn")

var default_angular_damp := 0.0
var default_grab_force_multiplier := 0.0
var active_bullet: RocketLauncherBullet
var shooting := false
var shooting_player_index := -1
var last_shot_time := -1
var current_target: Node2D = null
var current_target_offset: Vector2 = Vector2.ZERO
var lock_on_node: Node2D = null
var lock_on_offset := Vector2.ZERO

@onready var sprite := %Sprite2D as Sprite2D
@onready var sprite_flip = %SpriteFlip

@onready var stabilisers := [%StabiliserFront, %StabiliserBack]

@onready var laser_container := %LaserContainer as Node2D
@onready var laser := %Laser as Line2D
@onready var laser_end := %LaserEnd as Line2D
@onready var crosshair := %Crosshair as Sprite2D

@onready var shooting_particles := $ShootingParticles as GPUParticles2D
@onready var shooting_cooldown := $ShootingCooldown as Timer
@onready var shoot_squash := %ShootSquash as Node2D
@onready var shoot_sound := $AudioStreamPlayer2D as AudioStreamPlayer2D

@onready var laser_opacity_spring := Spring.new(
	{add_to = self, start = 0.0, target = 0.0, stiffness = 400, damping = 20}
)
@onready var crosshair_opacity_spring := Spring.new(
	{add_to = self, start = 0.0, target = 0.0, stiffness = 400, damping = 20}
)
@onready var laser_width_spring := Spring.new({add_to = self, start = 2.0, target = 2.0})
@onready var flip_spring := Spring.new({add_to = self, start = 1.0, target = 1.0, stiffness = 400})

var shoot_squash_spring := Spring.new(
	{
		add_to = self,
		start = Vector2.ONE,
		target = Vector2.ONE,
		stiffness = Vector2(170, 200),
		damping = Vector2(10, 12)
	}
)

static var shoot_prompt = (
	CharacterActionPrompt
	. ActionTrigger
	. new(
		{
			text = "Shoot",
		}
	)
)

static var lock_on_prompt = (
	CharacterActionPrompt
	. ActionTrigger
	. new(
		{
			text = "Lock on target",
		}
	)
)

@onready var grab_trigger_node = CharacterActionPrompt.GrabActionTriggerContainer.new(
	{trigger = shoot_prompt, rigid_body = self, reset_triggers = [shoot_prompt, lock_on_prompt]}
)


func _ready():
	super._ready()

	RPC.register_method(self, "sync_shoot", RPC.RELIABLE)
	RPC.register_method(self, "sync_lock_on", RPC.RELIABLE)
	RPC.register_method(self, "sync_bullet_destroyed", RPC.RELIABLE)

	add_child(grab_trigger_node)

	ZIndex.set_layer(self, ZIndex.WEAPON)

	ArenaContext.particle_canvas.register_particle_system(self, "shooting_particles")
	ArenaContext.background_shadow_canvas.add_shadow_node(sprite)

	health_component.receive_damage.connect(_on_receive_damage)

	default_angular_damp = self.angular_damp
	default_grab_force_multiplier = self.grab_force_multiplier
	laser_container.modulate.a = 0
	crosshair.modulate.a = 0
	crosshair.show()

	if ArenaContext.hosting:
		self.grab_release.connect(_on_release)
		self.grab.connect(_on_grab)


func _process(delta: float):
	super._process(delta)
	laser.position.y = -8 * sprite_flip.scale.y

	shoot_squash.scale = shoot_squash_spring.get_value()
	laser_container.modulate.a = laser_opacity_spring.get_value() * 0.75
	crosshair.modulate.a = crosshair_opacity_spring.get_value() * 0.75
	laser.width = laser_width_spring.get_value()
	laser_end.width = laser_width_spring.get_value()

	if shooting:
		laser_container.show()
		var exceptions = [self.get_rid()]
		if shooting_player_index > -1:
			exceptions.append(
				ArenaContext.arena.get_character_by_index(shooting_player_index).body.get_rid()
			)

		laser.global_rotation = 0
		laser_end.global_rotation = 0
		crosshair.global_rotation = 0
		if lock_on_node and is_instance_valid(laser) and is_instance_valid(lock_on_node):
			laser.points[1] = (
				lock_on_node.global_position + lock_on_offset - laser.global_position
			)
		else:
			var ray_result = CollisionCheck.ray(
				laser.global_position,
				laser.global_position + Vector2.RIGHT.rotated(self.rotation) * 10000,
				["Collidable", "Game Bounds Collidable", "Player Body"],
				exceptions
			)

			if ray_result.is_empty():
				laser.points[1] = Vector2.RIGHT.rotated(self.rotation) * 10000
				laser_end.hide()
			else:
				var laser_vector = ray_result.position - laser.global_position
				laser.points[1] = laser_vector.limit_length(laser_vector.length() - 10)
				laser_end.show()
				current_target = ray_result.collider
				current_target_offset = ray_result.position - ray_result.collider.global_position

		laser_end.global_position = laser.points[1] + laser.global_position
		laser_end.points[1] = laser.points[1].normalized() * 10
		crosshair.global_position = laser_end.global_position + laser.points[1].normalized() * 5

	if ArenaContext.hosting:
		if active_bullet:
			active_bullet.set_target(laser_end.global_position + laser_end.points[1])


func _local_physics_process(delta):
	super._local_physics_process(delta)
	self.grab_force_multiplier = 0.3 if shooting else default_grab_force_multiplier


func action_held(hands):
	if shooting_cooldown.time_left > 0 or active_bullet:
		return

	shoot(hands[0].parent if hands.size() else null)
	if hands.size():
		self.angular_damp = 100


func action_pressed(_hands):
	attempt_lock_on()


func shoot(shooter: Character):
	active_bullet = BulletScene.instantiate()
	last_shot_time = Time.get_ticks_msec()
	active_bullet.global_rotation = self.global_rotation
	if shooter:
		active_bullet.color = shooter.initial_player_color
		active_bullet.shooter_player_index = shooter.player_index

	active_bullet.position = ($ShootPoint.global_position - ArenaContext.arena.global_position)
	active_bullet.name = "RocketLauncherBullet_%s" % RPC.get_unique_child_id()
	active_bullet.shooting_rocket_launcher = self
	active_bullet.shooting_rocket_launcher_path = self.get_path()
	RPC.synced_add_child(
		ArenaContext.arena,
		active_bullet,
		["color", "shooter_player_index", "shooting_rocket_launcher_path"]
	)

	self.apply_impulse(-3000 * Vector2.RIGHT.rotated(self.rotation))

	active_bullet.before_destroyed.connect(_on_bullet_destroyed)
	active_bullet.apply_impulse(350 * Vector2.RIGHT.rotated(self.rotation))

	shooting_cooldown.start()

	if shooter:
		shooter.action_prompt.disable_trigger(shoot_prompt)
		shooter.action_prompt.trigger(lock_on_prompt)

	sync_shoot(shooter.player_index if shooter else -1)

	if shooter == null:
		await Timeout.seconds(0.5)
		attempt_lock_on()


func sync_shoot(shooter_index: int):
	RPC.call_rpc_clients(self, "sync_shoot", [shooter_index])
	shooting = true
	shooting_player_index = shooter_index
	shooting_particles.emitting = true
	shoot_sound.play()
	shoot_squash_spring.add_velocity(Vector2(-0.125, 0.075))
	laser_opacity_spring.set_target(1.0)
	crosshair_opacity_spring.set_target(1.0)

	if shooter_index != -1:
		var shooting_character = ArenaContext.arena.get_character_by_index(shooter_index)
		shooting_character.input.start_joy_vibration(0.8, 0.8, 0.2)


func sync_bullet_destroyed():
	RPC.call_rpc_clients(self, "sync_bullet_destroyed")
	laser_opacity_spring.set_target(0.0)
	crosshair_opacity_spring.skip_to(0.0)
	shooting = false
	shooting_player_index = -1
	lock_on_node = null
	lock_on_offset = Vector2.ZERO


func attempt_lock_on():
	if active_bullet and current_target and not lock_on_node:
		active_bullet.lock_on(current_target, current_target_offset)
		var shooting_character = ArenaContext.arena.get_character_by_index(shooting_player_index)

		if shooting_character:
			shooting_character.action_prompt.disable_trigger(lock_on_prompt)

		sync_lock_on(current_target.get_path(), current_target_offset)


func sync_lock_on(lock_on_node_path: NodePath, offset: Vector2):
	RPC.call_rpc_clients(self, "sync_lock_on", [lock_on_node_path, offset])

	if has_node(lock_on_node_path):
		lock_on_node = get_node(lock_on_node_path)
		lock_on_offset = offset

	laser_opacity_spring.add_velocity(1.5)
	crosshair_opacity_spring.add_velocity(1.5)
	laser_width_spring.add_velocity(2.0)
	laser_opacity_spring.set_target(0.0)


func destroy():
	super.destroy()
	ArenaContext.particle_canvas.unregister_particle_system(self, "shooting_particles")
	ArenaContext.background_shadow_canvas.remove_shadow_node(sprite)


func _on_bullet_destroyed():
	active_bullet = null
	grab_trigger_node.trigger = shoot_prompt
	self.angular_damp = default_angular_damp

	sync_bullet_destroyed()


func _on_receive_damage(damage: DamageEntity):
	var hands = []
	if damage.source_character:
		hands += damage.source_character.hands

	if active_bullet and hands.size():
		action_pressed(hands)
	else:
		action_held(hands)


func _on_release(_character: Character, _hand: Hand):
	if not held_by_anyone():
		self.angular_damp = default_angular_damp
		for stabiliser in stabilisers:
			stabiliser.disabled = true


func _on_grab(_character: Character, _hand: Hand):
	if active_bullet:
		grab_trigger_node.trigger = lock_on_prompt
	else:
		grab_trigger_node.trigger = shoot_prompt

	for stabiliser in stabilisers:
		stabiliser.disabled = false
