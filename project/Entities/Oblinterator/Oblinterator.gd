extends ExtendedNode2D
class_name Oblinterator

const BEAM_VELOCITY = 10 ** 3 * 2.5
const BEAM_WIDTH = 40
const DAMAGE_TICK_COOLDOWN_MS = 50

const MAX_AUTO_SHOOTING_TIME_S = .5

@onready var body: ExtendedRigidBody2D = $Body

@onready var beam_line: Line2D = $BeamLine
@onready var beam_splash: Node2D = $BeamSplash
@onready var beam_splash_particles_local: GPUParticles2D = $BeamSplash/ParticlesLocal
@onready var beam_splash_particles_global: GPUParticles2D = $BeamSplash/ParticlesGlobal
@onready var beam_splash_light: Light2D = $BeamSplash/PointLight2D

@onready var sprite_container: Node2D = $%SpriteContainer
@onready var shoot_wiggle_timer: Timer = $ShootWiggleTimer
@onready var shoot_cooldown_timer: Timer = $ShootCooldownTimer

@onready var beam_sound: AudioStreamPlayer2D = $BeamSound
@onready var initial_beam_splash_light_energy = beam_splash_light.energy

var chorus_effect: AudioEffectChorus
var pitch_effect: AudioEffectPitchShift
var phaser_effect: AudioEffectPhaser

var auto_shoot = false

# var audio_bus: AudioB

var wiggle_spring := Spring.new(
	{
		add_to = self,
		start = Vector2.ONE,
		target = Vector2.ONE,
		stiffness = Vector2(170, 200),
		damping = Vector2(10, 12)
	}
)
var splash_scale_spring := (
	Spring
	. new(
		{
			add_to = self,
			start = Vector2.ONE,
			target = Vector2.ONE,
		}
	)
)
var beam_width_spring := (
	Spring
	. new(
		{
			add_to = self,
			start = 1.0,
			target = 1.0,
		}
	)
)
var beam_opacity_spring := (
	Spring
	. new(
		{
			add_to = self,
			start = 0.0,
			target = 0.0,
			stiffness = 300,
			damping = 35,
		}
	)
)

var beam_length := 50.0
var hold_joint: PinJoint2D = null

var beam_angle_springs = range(5).map(
	func(n): return Spring.new(
		{add_to = self, target = 0.0, stiffness = 500 - n * 50, damping = 40 + n * 3}
	)
)
var shoot_rotation = 0
var cooldown = false
var last_damage_tick_time := 0

var shoot_prompt = CharacterActionPrompt.ActionTrigger.new({text = "Shoot", action = "ACTION"})

@onready var grab_trigger_node = CharacterActionPrompt.GrabActionTriggerContainer.new(
	{trigger = shoot_prompt, rigid_body = body}
)


func _ready():
	ZIndex.set_layer(self, ZIndex.WEAPON)

	body.rotation = self.rotation
	self.rotation = 0

	self.add_child(grab_trigger_node)

	body.shooting_changed.connect(_on_shooting_changed)

	beam_line.position = Vector2.ZERO
	setup_audio()
	setup_shadows()

	body.node_owner = self

	health_component.receive_damage.connect(_on_damage_received)

	ArenaContext.particle_canvas.register_particle_system(self, "beam_splash_particles_local")
	ArenaContext.particle_canvas.register_particle_system(self, "beam_splash_particles_global")


func _process(delta: float):
	if auto_shoot and not cooldown:
		body.action_held([])
		if ArenaContext.hosting:
			body.apply_torque(randf_range(-.5, .5) * 10 ** 5 * 2 * delta)
			body.apply_force(-Vector2.RIGHT.rotated(body.rotation) * 10 ** 5 * 2 * delta)

	if body.shooting:
		shoot(delta)

	sprite_container.scale = Vector2(
		wiggle_spring.get_value().x,
		wiggle_spring.get_value().y * sign(sprite_container.scale.y),
	)
	beam_splash.scale = splash_scale_spring.get_value()

	beam_line.width = beam_width_spring.get_value() * BEAM_WIDTH

	beam_splash.modulate = Color(1, 1, 1, beam_opacity_spring.get_value())
	beam_splash_light.energy = beam_opacity_spring.get_value() * initial_beam_splash_light_energy
	beam_line.material.set_shader_parameter("opacity", beam_opacity_spring.get_value() ** 2)
	beam_line.set_meta("shadow_opacity", beam_opacity_spring.get_value() ** 2)


func _physics_process(delta):
	super._physics_process(delta)


func shoot(delta: float):
	# Keep track of rotation like this instead of directly referencing body.rotation, to
	# avoid issues when rotation jumps from -PI to PI or vice versa
	shoot_rotation += Math.angle_diff(shoot_rotation, body.rotation)

	var characters := body.get_holding_characters()

	# Apply recoil to holding characters
	for character in characters:
		character.input.start_continuous_joy_vibration(.1, 0.0)
		if ArenaContext.hosting:
			var standing = character.standing()
			var force_multiplier = 1.0 if standing else 3.0
			character.apply_force(
				-Vector2.RIGHT.rotated(body.rotation) * 10 ** 5 * force_multiplier * delta, 0.15
			)

	var points = [Vector2.RIGHT.rotated(body.rotation) * 25]
	var segment_length = beam_length / beam_angle_springs.size()

	# By using a chain of springs where each follow the previous one, the further away from the
	# first spring we get the more delayed the movement becomes, creating a whip effect
	for i in beam_angle_springs.size():
		var spring = beam_angle_springs[i]
		points.append(Vector2.RIGHT.rotated(spring.get_value()) * segment_length + points[-1])
		if i == 0:
			spring.set_target(shoot_rotation)
		else:
			beam_angle_springs[i].set_target(beam_angle_springs[i - 1].get_value())

	var translated_points = points.map(func(p): return p + body.global_position)

	var uncollided_points = [translated_points[0]]

	# Check for collisions along each segment of the beam, and stop the beam at the first contact
	for i in range(1, translated_points.size()):
		var result = null
		for side in [-1, 1]:
			var center_vector = translated_points[i - 1] - translated_points[i]
			var offset = center_vector.normalized().rotated(PI / 2 * side) * BEAM_WIDTH / 6

			var excluded_bodies = [body.get_rid()]

			# This is to prevent weird interactions where two or more players are
			# trying to shoot each other with the same weapon and no one gets hit.
			if characters.size() <= 1:
				excluded_bodies += characters.map(func(c): return c.body.get_rid())

			var collisions = CollisionCheck.ray(
				translated_points[i - 1] + offset,
				translated_points[i] + offset,
				[
					"Collidable",
					"Damagable",
					"Player Body",
					"Player Body Collidable",
					"Game Bounds Collidable"
				],
				excluded_bodies
			)

			if not collisions.is_empty():
				result = collisions
				break

		if result == null:
			uncollided_points.append(translated_points[i])
		else:
			uncollided_points.append(result.position)

			if (
				ArenaContext.hosting
				and result.collider.has_method("apply_force")
				and (
					CollisionLayers.has_layer(result.collider, "Collidable")
					or CollisionLayers.has_layer(result.collider, "Player Body")
				)
			):
				var force_vector = (translated_points[i] - translated_points[i - 1]).normalized()
				var collider_velocity_length = result.collider.linear_velocity.length()
				var is_velocity_similar = Math.is_number_within_threshold(
					result.collider.linear_velocity.normalized().dot(force_vector), 1, 0.2
				)

				var force_multiplier = 1.0

				if is_velocity_similar and collider_velocity_length >= 200:
					force_multiplier = 0.01

				result.collider.apply_force(
					force_vector * 10 ** 7 * 1.5 * force_multiplier * delta,
					result.position - result.collider.global_position
				)

				if result.collider is ExtendedRigidBody2D:
					result.collider.set_damaging_time(0.5)

			if Time.get_ticks_msec() - last_damage_tick_time > DAMAGE_TICK_COOLDOWN_MS:
				var damage_entity = (
					DamageEntity
					. new(
						{
							target = result.collider,
							source_object = self,
							source_character = characters[0] if characters.size() == 1 else null,
							damage = 8,
							damage_type = Damage.DamageType.ENERGY,
						}
					)
				)
				Damage.apply_damage(damage_entity)
				last_damage_tick_time = Time.get_ticks_msec()

			if result.collider.has_method("start_fuse"):
				result.collider.start_fuse()

			break

	# Prevent weird bending at the end of the beam if the last two points are very close
	if (
		uncollided_points.size() > 2
		and uncollided_points[-2].distance_to(uncollided_points[-1]) < 50
	):
		uncollided_points.remove_at(uncollided_points.size() - 2)

	# Move back last point to account for size of rounded end cap
	var last_segment = uncollided_points[-1] - uncollided_points[-2]
	uncollided_points[-1] = (
		uncollided_points[-2] + last_segment.normalized() * (last_segment.length() - 20)
	)

	# Remove close last point again
	if (
		uncollided_points.size() > 2
		and uncollided_points[-2].distance_to(uncollided_points[-1]) < 50
	):
		uncollided_points.remove_at(uncollided_points.size() - 2)

	# Increase beam length over time
	beam_length = beam_length + BEAM_VELOCITY * delta
	update_shooting_effects(uncollided_points)


func _on_shooting_changed(shooting: bool):
	if shooting:
		start_shooting_effects()
		shoot(0)
	else:
		# Lazy way to stop vibrations,
		# could stop vibrations for characters that are not holding the weapon
		for character in body.get_holding_characters():
			if character.input.is_vibrating_continuously:
				character.input.stop_joy_vibration()

		cooldown = true
		end_shooting_effects()


func start_shooting_effects():
	beam_line.visible = true
	beam_splash.visible = true
	beam_splash_particles_global.emitting = true
	beam_splash_particles_local.emitting = true
	for spring in beam_angle_springs:
		spring.skip_to(body.rotation)
	shoot_wiggle_timer.start()
	wiggle()
	splash_scale_spring.skip_to(Vector2.ONE / 2)
	splash_scale_spring.set_target(Vector2.ONE)
	beam_width_spring.skip_to(0.5)
	beam_width_spring.set_target(1.0)
	beam_opacity_spring.skip_to(1.0)
	shoot_rotation = body.rotation
	beam_sound.play()


func update_shooting_effects(beam_points: Array):
	var smooth_points = Shapes.catmull_rom_spline(
		beam_points.map(func(p): return p - global_position)
	)
	smooth_points.append(beam_points[-1] - global_position)
	beam_line.points = smooth_points
	beam_splash.position = smooth_points[-1]

	var last_segment = beam_points[-1] - beam_points[-2]
	if last_segment.length() > 10:
		beam_splash.rotation = -last_segment.angle_to(Vector2.RIGHT)
	else:
		beam_splash.rotation = body.rotation

	var chorus = Math.remap_clamped(shoot_rotation, -PI, PI, .8, 4.0)
	var phaser = Math.remap_clamped(shoot_rotation, -PI, PI, 440, 3200)
	var pitch = Math.remap_clamped(shoot_rotation, -PI, PI, .8, 1.2)

	chorus_effect.set_voice_rate_hz(1, chorus)
	chorus_effect.set_voice_depth_ms(1, chorus)

	phaser_effect.set_range_min_hz(phaser)
	phaser_effect.set_range_max_hz(phaser + 460)

	pitch_effect.set_pitch_scale(pitch)


func end_shooting_effects():
	beam_splash_particles_global.emitting = false
	beam_splash_particles_local.emitting = false

	shoot_wiggle_timer.stop()
	shoot_cooldown_timer.start()
	splash_scale_spring.set_target(Vector2.ONE * 0.25)
	beam_width_spring.set_target(0.25)
	beam_opacity_spring.set_target(0.0)

	beam_sound.stop()
	beam_length = 50


func setup_shadows():
	beam_line.set_meta("dynamic_shadow", true)
	beam_line.set_meta("shadow_width", 20)

	ArenaContext.background_shadow_canvas.add_shadow_node(beam_line)
	ArenaContext.background_shadow_canvas.add_shadow_node(sprite_container)


func setup_audio():
	var buses = AudioServer.get_bus_count()
	var index = buses

	AudioServer.add_bus(index)
	AudioServer.set_bus_name(index, "Oblinterator test")

	pitch_effect = AudioEffectPitchShift.new()
	chorus_effect = AudioEffectChorus.new()
	phaser_effect = AudioEffectPhaser.new()

	AudioServer.add_bus_effect(index, chorus_effect, 0)
	AudioServer.add_bus_effect(index, pitch_effect, 1)
	AudioServer.add_bus_effect(index, phaser_effect, 2)

	phaser_effect.set_range_min_hz(440.0)
	phaser_effect.set_range_max_hz(660.0)

	chorus_effect.set_voice_pan(1, 0.5)
	pitch_effect.set_pitch_scale(1.0)
	beam_sound.set_bus("Oblinterator test")


func wiggle():
	wiggle_spring.add_velocity(Vector2(-0.05, 0.1))


func _on_shoot_wiggle_timeout():
	wiggle()


func _on_shoot_cooldown_timeout():
	cooldown = false


func _on_damage_received(damage_entity: DamageEntity):
	if not auto_shoot:
		auto_shoot = true
		await Timeout.seconds(min(MAX_AUTO_SHOOTING_TIME_S, 0.1 + damage_entity.damage / 10.0))
		auto_shoot = false
	pass
