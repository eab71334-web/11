extends ExtendedRigidBody2D

class_name CharacterBody

const BOUNCE_VELOCITY_THRESHOLD = 500
const BODY_SLAM_VELOCITY_THRESHOLD = 850
const IMPACT_DAMAGE_VELOCITY_THRESHOLD = 500

const MAX_FLYING_BODY_VELOCITY = 2000
const MAX_RUNNING_BODY_VELOCITY = 400

const CURLED_BOUNCE_MULTIPLIER = 6.5
const DEFAULT_BOUNCE_MULTIPLIER = 2.5
const BOUNCE_VELOCITY_JUMP_DISABLE_THRESHOLD = 500

var parent: Character = null

var bouncing = false
var body_slamming = false

var on_ground = false
var time_on_ground = 0
var ground_body: Node2D = null
var limit_velocity := true

var can_take_impact_damage = true

var eyes_spring: Spring
var mouth_spring: Spring

@onready var ground_cast: RayCast2D = $GroundCast
@onready var air_collision_shape: CollisionShape2D = $AirCollisionShape
@onready var ground_collision_shape: CollisionShape2D = $GroundCollisionShape
@onready var eyes: Node2D = $Eyes
@onready var mouth: Node2D = $Mouth
@onready var eyes_sprite: Node2D = $Eyes/Sprite2D
@onready var mouth_sprite: Node2D = $Mouth/Sprite2D
@onready var eyes_animation: AnimationPlayer = $Eyes/AnimationPlayer
@onready var impact_squash: ImpactSquash = $ImpactSquash

@onready var in_air_material: PhysicsMaterial = self.physics_material_override
@onready var on_ground_material: PhysicsMaterial = PhysicsMaterial.new()

@onready var gravity_scale_spring: Spring = Spring.new(
	{add_to = self, start = 1.0, target = 1.0, stiffness = 200, damping = 60}
)

@onready var stun_swirl: GPUParticles2D = $%StunSwirl

signal on_ground_change(on_ground: bool)


func _ready():
	super._ready()
	parent = get_parent()

	ZIndex.set_layer(self, ZIndex.CHARACTER_BODY)

	eyes_spring = Spring.new(
		{add_to = self, start = Vector2.ZERO, target = Vector2.ZERO, stiffness = 225}
	)
	mouth_spring = (
		Spring
		. new(
			{
				add_to = self,
				start = Vector2.ZERO,
				target = Vector2.ZERO,
				stiffness = 120,
				damping = 18,
			}
		)
	)

	on_ground_material.friction = 1.0
	update_ground_state()
	position_ground_cast(Gravity.vector)

	Gravity.vector_change.connect(position_ground_cast)

	blink_eyes()

	self.receive_impact.connect(_on_impact)
	parent.stun_change.connect(_on_stun_change)
	parent.death.connect(_on_death)


func _physics_process(delta):
	super._physics_process(delta)

	eyes_spring.set_target(
		(self.linear_velocity * Vector2(1, -1) / 5.0).limit_length(5.0) * Vector2(1, 0.5)
	)
	mouth_spring.set_target(
		(self.linear_velocity * Vector2(1, -1) / 10.0).limit_length(5.0) * Vector2(1, 0.75)
	)


func _local_physics_process(delta):
	super._local_physics_process(delta)

	var max_velocity = MAX_RUNNING_BODY_VELOCITY if on_ground else MAX_FLYING_BODY_VELOCITY

	if self.linear_velocity.length() > max_velocity and self.limit_velocity:
		self.set_linear_velocity(self.linear_velocity.normalized() * max_velocity)

	if on_ground:
		time_on_ground += delta

	ground_cast.rotation = -self.rotation

	if not parent.dead:
		update_ground_state()

	if on_ground and not parent.dead:
		self.apply_torque(
			(
				Math.angle_diff(self.rotation, PI if Gravity.vector.y < 0 else 0.0)
				* 10 ** 7
				* 3
				* delta
			)
		)

	if parent.flying() and self.linear_velocity.y > -100:
		gravity_scale_spring.set_target(2.5)
	else:
		gravity_scale_spring.skip_to(1.0)

	self.gravity_scale = gravity_scale_spring.get_value()
	# DebugCanvas.debug_line_continuous(
	# 	[self.global_position, self.global_position + self.gravity_scale * Vector2.DOWN * 50],
	# 	Color.RED,
	# 	str(parent.player_index)
	# )


func _process(_delta):
	super._process(_delta)
	eyes.position = eyes_spring.get_value()
	mouth.position = mouth_spring.get_value()


func _on_impact(impacts):
	# handle_body_slam(impacts)
	handle_bounce(impacts)
	handle_impact_damage(impacts)


func generate_graphics():
	eyes_sprite.modulate = parent.initial_player_border_color
	eyes_sprite.region_rect = Rect2(
		0,
		0,
		eyes_sprite.texture.get_width(),
		eyes_sprite.texture.get_height(),
	)
	mouth.modulate = parent.initial_player_border_color

	stun_swirl.process_material.color = parent.initial_player_color.lightened(0.75)
	ArenaContext.particle_canvas.register_particle_system(self, "stun_swirl")

	$ImpactSquash/BodyShape.self_modulate = parent.initial_player_color

	var outline = Outline.new(
		Shapes.circle(20, 24), {type = Outline.THIN, color = parent.initial_player_border_color}
	)
	impact_squash.add_child(outline, true)

	var occluder := ParticleOccluder.new(Shapes.circle(18, 24))
	impact_squash.add_child(occluder, true)

	self.set_meta("body_color", parent.initial_player_color)


func position_ground_cast(gravity_vector: Vector2):
	ground_cast.target_position = ground_cast.target_position.length() * gravity_vector


func update_ground_state():
	var was_on_ground = on_ground
	on_ground = ground_cast.is_colliding() and not parent.curled and not parent.stunned

	if on_ground:
		ground_body = ground_cast.get_collider()
	else:
		ground_body = null

	if on_ground != was_on_ground:
		air_collision_shape.disabled = on_ground
		ground_collision_shape.disabled = not on_ground
		air_collision_shape.visible = !air_collision_shape.disabled
		ground_collision_shape.visible = !ground_collision_shape.disabled
		self.physics_material_override = on_ground_material if on_ground else in_air_material
		time_on_ground = 0

		on_ground_change.emit(on_ground)

		render_impact_particles()


func render_impact_particles():
	if ground_body:
		EventBus.emit_signal(
			"character_landed",
			parent,
			ground_cast.target_position + self.global_position,
			ground_body
		)


func handle_body_slam(impacts):
	if body_slamming or parent.stunned or parent.dead or parent.recently_jumped():
		return

	var max_body_slam_power = 0.0
	var body_slam_normal = Vector2.UP
	for impact in impacts:
		var power = calculate_body_slam_power(impact)
		if power > max_body_slam_power:
			max_body_slam_power = power
			if not impact.object is CharacterBody:
				body_slam_normal = impact.normal

	if max_body_slam_power > 0:
		var power = max_body_slam_power
		body_slamming = true

		(
			ArenaContext
			. explosion_manager
			. explode_at(
				{
					position = self.global_position + Vector2.DOWN * 25,
					radius = max(250 * power, 50),
					power = 200 * power,
					damage_override = power * 100,
					apply_damage = true,
					source_object = self,
					source_character = self.parent,
					immune_characters = [self.parent],
					excluded_rids = [self.get_rid()],
					shade = self.parent.initial_player_color.lightened(0.55),
					explosion_type = ExplosionEffect.ExplosionType.SLAM,
					direction = body_slam_normal,
					silent = true,
					uniform_power = true,
				}
			)
		)

		var volume = Math.remap_clamped(power, 0.0, 1.0, -6, 3)
		var pitch = Math.remap_clamped(power, 0.0, 1.0, 1.1, 1.4)

		Audio.play_fx(
			Audio.sfx.BOINK,
			{
				global_position = self.global_position,
				volume_db = volume,
				pitch_scale = pitch,
				sync = true
			}
		)

		# Become immune temporarily to avoid taking damage from things flying from the body slam
		parent.health_component._disabled = true
		await Timeout.next_physics_frame()
		parent.curl()
		await Timeout.seconds(0.15)
		parent.uncurl(Character.UncurlReason.RELEASE)
		body_slamming = false
		parent.health_component._disabled = false


func handle_bounce(impacts):
	if bouncing or parent.stunned or parent.dead or parent.recently_jumped():
		return

	var max_bounce_impulse = Vector2.ZERO
	for impact in impacts:
		if (
			is_instance_valid(impact.object)
			and impact.object.has_method("held_by")
			and impact.object.held_by(parent.player_index, "ANY")
		):
			continue

		var bounce_impulse = calculate_bounce_impulse(impact)
		if bounce_impulse.length_squared() > max_bounce_impulse.length_squared():
			max_bounce_impulse = bounce_impulse

	if max_bounce_impulse != Vector2.ZERO:
		bouncing = true
		parent.set_velocity(Vector2.ZERO, 0)
		# disable jumping if the bounce is too strong
		if abs(max_bounce_impulse.y) > BOUNCE_VELOCITY_JUMP_DISABLE_THRESHOLD:
			parent.jump_cooldown.start()

		await get_tree().physics_frame

		var bounce_multiplier = DEFAULT_BOUNCE_MULTIPLIER
		if parent.is_both_hand_curled() or parent.curled:
			bounce_multiplier = CURLED_BOUNCE_MULTIPLIER
			if body_slamming:
				bounce_multiplier -= 1.0

		# Cancel above if on ground
		if time_on_ground > 0.25:
			bounce_multiplier = DEFAULT_BOUNCE_MULTIPLIER / 2

		parent.apply_impulse(max_bounce_impulse * bounce_multiplier, 0.5)
		await Timeout.seconds(0.1)
		bouncing = false


func handle_impact_damage(impacts):
	var max_damage = 0
	var source_of_damage = null
	for impact in impacts:
		var caused_by_thrown_into_object = (
			parent.time_since_last_action_thrown > 0.05
			and parent.time_since_last_thrown > 0.05
			and parent.time_since_last_action_thrown < 0.75
			and parent.last_action_thrown_direction.dot(impact.velocity.normalized()) > 0.15
			and self.get_max_buffered_velocity().length() > IMPACT_DAMAGE_VELOCITY_THRESHOLD
		)
		var caused_by_punched_into_object = (
			parent.time_since_last_punched > 0.05
			and parent.time_since_last_punched < 0.75
			and parent.last_punched_direction.dot(impact.velocity.normalized()) > 0.15
			and self.get_max_buffered_velocity().length() > IMPACT_DAMAGE_VELOCITY_THRESHOLD
		)

		var caused_by_flying_object = (
			impact.object is ExtendedRigidBody2D
			and not impact.object.get_parent() is Character
			and not impact.object.held_by(parent.player_index, "ANY")
			and (
				impact.object.get_max_buffered_velocity().length()
				> IMPACT_DAMAGE_VELOCITY_THRESHOLD
			)
		)

		var caused_by_body_slam = (
			impact.object is ExtendedRigidBody2D
			and impact.object is CharacterBody
			and not impact.object.held_by(parent.player_index, "ANY")
			and (
				impact.object.get_max_buffered_velocity().length()
				> IMPACT_DAMAGE_VELOCITY_THRESHOLD
			)
			and not impact.object.parent.dead
			and not impact.object.parent.stunned
			# Filter out unintentional body slams
			and impact.object.parent.time_since_last_punched > 0.25
			and impact.object.parent.time_since_last_thrown > 0.25
			and impact.object.parent.time_since_last_action_thrown > 0.25
			and self.parent.time_since_last_punched > 0.25
			and self.parent.time_since_last_thrown > 0.25
			and self.parent.time_since_last_action_thrown > 0.25
		)

		var damage_multiplier = 1.0

		if caused_by_flying_object and impact.object.damaging():
			damage_multiplier = 1.5
		elif caused_by_thrown_into_object:
			damage_multiplier = 1.5
		elif caused_by_body_slam:
			var velocity_ratio = (
				impact.object.get_max_buffered_velocity().length()
				/ self.get_max_buffered_velocity().length()
			)
			# Determine who is doing the body slam based on velocity
			if velocity_ratio > 1.25:
				damage_multiplier = 2.0
			elif velocity_ratio < 0.8:
				damage_multiplier = 0.0
			# Both are about the same speed, so both take damage
			else:
				damage_multiplier = 1.0

		var damage = ((impact.velocity.length() / 150) ** 1.85) * damage_multiplier

		if (
			can_take_impact_damage
			and (
				caused_by_thrown_into_object
				or caused_by_punched_into_object
				or caused_by_flying_object
				or caused_by_body_slam
			)
			and impact.velocity.length() > IMPACT_DAMAGE_VELOCITY_THRESHOLD
			and abs(impact.velocity.angle_to(impact.normal)) > (PI / 2 + PI / 8)
			and damage > max_damage
		):
			max_damage = damage
			source_of_damage = impact.object

	if max_damage > 0:
		var damage_entity = (
			DamageEntity
			. new(
				{
					damage = max_damage,
					damage_type = Damage.DamageType.BLUNT,
					source_object = source_of_damage,
					target = parent,
				}
			)
		)

		Damage.apply_damage(damage_entity)
		if max_damage > 20:
			Audio.play_fx(
				Audio.sfx.PUNCH,
				{
					sync = true,
					global_position = self.global_position,
					volume_db = Math.remap_clamped(max_damage, 20, 100, 15, 20)
				}
			)
		can_take_impact_damage = false
		await Timeout.seconds(0.25)
		can_take_impact_damage = true


func calculate_bounce_impulse(impact):
	if impact.object is ExtendedRigidBody2D and impact.object.held_by(parent.player_index, "ANY"):
		return Vector2.ZERO

	if (
		impact.velocity.length() > BOUNCE_VELOCITY_THRESHOLD
		and abs(impact.velocity.angle_to(impact.normal)) > (PI / 2 + PI / 8)
	):
		var bounce_impulse = impact.velocity * -1.25
		bounce_impulse = bounce_impulse.project(impact.normal) * 2 - bounce_impulse
		return bounce_impulse

	return Vector2.ZERO


func calculate_body_slam_power(impact):
	if impact.object is ExtendedRigidBody2D and impact.object.held_by(parent.player_index, "ANY"):
		return 0.0

	var curled = parent.is_both_hand_curled() or parent.curled
	var recently_thrown = parent.time_since_last_action_thrown < 0.75
	if curled == false or recently_thrown:
		return 0.0

	var threshold = BODY_SLAM_VELOCITY_THRESHOLD
	var velocity = get_max_buffered_velocity().length()

	if velocity > threshold and abs(impact.velocity.angle_to(impact.normal)) > (PI / 2 + PI / 8):
		return clamp((velocity - threshold) / (threshold * 1.5), 0.25, 1.0)

	return 0.0


func get_close_wall_normals():
	var cast = $ProximityCast as ShapeCast2D
	if not cast.is_colliding():
		return []

	return range(cast.get_collision_count()).map(func(i): return cast.get_collision_normal(i))


func apply_punch(velocity: Vector2, power: float, source: Node = null):
	parent.set_velocity(self.linear_velocity + velocity / 3, 0.25)
	var guard_multiplier = 0.5 if parent.is_both_hand_curled() else 1.0
	var damage_entity = DamageEntity.new(
		{
			damage = floor(power * 60) * guard_multiplier,
			damage_type = Damage.DamageType.BLUNT,
			source_object = source,
			source_character = source.get_parent(),
			target = parent
		}
	)

	Damage.apply_damage(damage_entity)
	impact_squash.squash(velocity * 1000)
	parent.time_since_last_punched = 0
	parent.last_punched_direction = velocity.normalized()
	super.apply_punch(Vector2.ZERO, 0, source)


func apply_throw(thrower: Character):
	var throw_velocity = get_max_buffered_velocity() - thrower.body.linear_velocity
	parent.set_velocity(self.linear_velocity + throw_velocity * 2.5, 0.25)
	parent.time_since_last_thrown = 0
	parent.last_thrown_direction = throw_velocity.normalized()


func apply_action_throw(impulse, _thrower):
	parent.curl()
	parent.time_since_last_action_thrown = 0
	parent.last_action_thrown_direction = impulse.normalized()
	await Timeout.next_physics_frame()
	parent.set_velocity(self.linear_velocity + impulse / 3, 0.25)
	await Timeout.seconds(0.25)
	parent.uncurl(Character.UncurlReason.RELEASE)


func blink_eyes():
	await Timeout.seconds(randf_range(3.0, 9.0))

	if parent.stunned or parent.dead:
		return

	eyes_animation.play("Blink")
	await eyes_animation.animation_finished

	if parent.stunned:
		return

	# Double-blink sometimes
	if randf() < 0.25:
		eyes_animation.play("Blink")
		await eyes_animation.animation_finished
	blink_eyes()


func _on_stun_change(stunned: bool, _silent: bool):
	if stunned:
		eyes_sprite.set_frame(1)
		mouth_sprite.set_frame(1)
		stun_swirl.visible = true
	else:
		stun_swirl.visible = false
		if not parent.dead:
			eyes_sprite.set_frame(0)
			mouth_sprite.set_frame(0)
			blink_eyes()


func _on_death(_params):
	air_collision_shape.set_deferred("disabled", false)
	ground_collision_shape.set_deferred("disabled", true)
	air_collision_shape.visible = !air_collision_shape.disabled
	ground_collision_shape.visible = !ground_collision_shape.disabled
	eyes_sprite.set_frame(1)
	mouth_sprite.set_frame(1)


func get_grab_force_multiplier(grabbing_character: Character):
	if parent.dead:
		return 0.5

	if grabbing_character.body.on_ground:
		return 2.5

	return 1.5
