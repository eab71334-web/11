extends ExtendedRigidBody2D

var activated = false

@onready var sticky_area = $StickyArea as Area2D

@onready var back_thruster_particles: GPUParticles2D = $%BackThrusterParticles
@onready var sticky_blob_particle_container: Node2D = $%StickyBlobParticleContainer

@onready var thrust_audio = $ThrustAudio as AudioStreamPlayer2D
@onready var sticky_audio = $StickyAudio as AudioStreamPlayer2D

@onready var sprite_mask_overlay = $ImpactSquash/Rocket/SpriteMaskOverlay
@onready var rocket_sprite = $ImpactSquash/Rocket
@onready var rocket_fake_top_sprite = $ImpactSquash/FakeTop
@onready var fuse_sound = $FuseTickSFX as AudioStreamPlayer2D

@export var p = 3.
@export var i = 1.5
@export var d = 0.5
@export var torque_force_exponent = 5.5

const TIME_TO_ACTIVATE = 0.1

var PIDRotation
var correction
var target_angle = 0.0
var lerpweight = 0.0
var initial_target_speed = 250.0
var target_speed = initial_target_speed
var hand_vector = Vector2.ZERO

var max_speed = 500.0

var time_threshold: float = .5  # Set the time threshold for detection
var displacement_threshold: float = 10.0  # Set the displacement threshold for detection
var last_position: Vector2
var time_since_last_check: float = 0.0

var objects_stuck = []
var usable_objects_stuck = []

var unstucking = false
var blinking = false
var stuck_counter = 0

var fuse_timer = 10.0
var current_fuse_timer = 0.0

var stuck_fuse_time = 3.0
var current_stuck_fuse_time = 0.0

var activated_by: Character

var oblinterator_beam_hp = 30

static var activate_prompt = CharacterActionPrompt.ActionTrigger.new({text = "Activate"})

var steer_to_move_prompt = CharacterActionPrompt.ActionTrigger.new(
	{text = "Steer", action = "LH_MOVE"}
)

@onready var grab_trigger_node = CharacterActionPrompt.GrabActionTriggerContainer.new(
	{
		trigger = activate_prompt,
		rigid_body = self,
		reset_triggers = [activate_prompt, steer_to_move_prompt]
	}
)


func _ready():
	super._ready()

	RPC.register_method(self, "activate_rocket_effects", RPC.RELIABLE)
	RPC.register_method(self, "stick_object_effects", RPC.RELIABLE)
	RPC.register_method(self, "start_blinking", RPC.RELIABLE)
	RPC.register_method(self, "stop_blinking", RPC.RELIABLE)

	self.add_child(grab_trigger_node)

	ZIndex.set_layer(self, ZIndex.OBJECT, 1)

	PIDRotation = PIDController.new(p, i, d)

	rocket_sprite.material.set_shader_parameter("shake_factor", 1.0)
	ArenaContext.particle_canvas.register_particle_system(self, "back_thruster_particles")
	sticky_area.body_entered.connect(_on_sticky_area_body_entered)

	health_component.receive_damage.connect(_on_receive_damage)
	health_component.health_depleted.connect(_on_health_depleted)

	self.receive_oblinterator_beam.connect(_on_oblinterator_beam)

	setup_shadows()


func activate_rocket():
	if activated:
		return

	grab_trigger_node.trigger = steer_to_move_prompt

	self.receive_impact.connect(_on_impact)

	self.set_climbable(true)
	self.mass = 100.0

	activated = true
	activate_rocket_effects()


func activate_rocket_effects():
	RPC.call_rpc_clients(self, "activate_rocket_effects")
	thrust_audio.play()
	back_thruster_particles.emitting = true


func setup_shadows():
	ArenaContext.background_shadow_canvas.add_shadow_node(rocket_sprite)
	ArenaContext.background_shadow_canvas.add_shadow_node(rocket_fake_top_sprite)


func _on_sticky_area_body_entered(body):
	if !body.get_parent() is Character or !activated:
		return

	if body.get_parent() is Character and body.get_parent() == activated_by:
		return

	stick_object(body, body.global_position)


func explode(radius = 300, power = 100):
	ArenaContext.explosion_manager.explode_at(
		{position = self.global_position, radius = radius, power = power}
	)

	for stuck_object in objects_stuck:
		if not is_instance_valid(stuck_object):
			continue

		if stuck_object.has_meta("default_angular_damp"):
			stuck_object.angular_damp = stuck_object.get_meta("default_angular_damp")

		if stuck_object.has_meta("default_set_climbable"):
			stuck_object.set_climbable(stuck_object.get_meta("default_set_climbable"))

		for stuck_object2 in objects_stuck:
			if stuck_object == stuck_object2 or not is_instance_valid(stuck_object):
				continue

			stuck_object.add_collision_exception_with(stuck_object2)

			if stuck_object.has_method("unstuck"):
				stuck_object.unstuck()

	self.destroy()

	return


func action_held(_hands):
	return


func action_pressed(hands):
	if activated:
		return

	var character = hands[0].get_parent()
	target_angle = hands[0].get_movement().angle()
	activated_by = character

	character.action_prompt.trigger(steer_to_move_prompt)

	activate_rocket()


func _local_physics_process(delta):
	super._local_physics_process(delta)
	if not activated:
		return

	for stuck_object in usable_objects_stuck:
		stuck_object.action_held([])

	if stuck_counter > 0:
		current_stuck_fuse_time += delta

	current_fuse_timer += delta

	if current_stuck_fuse_time >= stuck_fuse_time or current_fuse_timer >= fuse_timer:
		ArenaContext.particle_canvas.unregister_particle_system(self, "back_thruster_particles")
		explode(150, 50)

	time_since_last_check += delta
	var angle = self.rotation - PI / 2

	var error = target_angle - angle

	if error > PI:
		error -= 2 * PI
	elif error < -PI:
		error += 2 * PI

	correction = PIDRotation._update(error, delta)

	var clamped_correction = clamp(correction, -2.0, 2.0)

	apply_torque(clamped_correction * 10 ** torque_force_exponent)

	var hand_movement = Vector2.ZERO

	for hand in self.get_holding_hands():
		# Stuck characters should not be able to control rocket
		if hand.get_parent().is_stuck:
			continue

		if hand.get_movement().length_squared() > 0.25:
			hand_movement += hand.get_movement()

	if hand_movement.length_squared() < 0.25:
		return

	var average_hand_vector = hand_movement.normalized()

	hand_vector = average_hand_vector

	var angle_vector = Vector2(cos(angle), sin(angle))
	var diff_angle = Math.angle_diff(average_hand_vector.angle(), target_angle)

	if not Math.are_vectors_close(angle_vector, hand_vector, 0.5):
		target_angle -= diff_angle * delta * 2.0
	else:
		PIDRotation._reset_integral()


func blink():
	if not blinking:
		return

	var blink_time = max(1 - current_stuck_fuse_time / stuck_fuse_time, 0.15)

	var tween = create_tween().set_trans(Tween.TRANS_LINEAR).set_ease(Tween.EASE_IN_OUT)

	tween.chain().tween_property(rocket_sprite, "modulate", Color(10.0, 10.0, 10.0, 1.0), .15)

	tween.tween_property(rocket_sprite, "modulate", Color.WHITE, .15)

	fuse_sound.play()
	fuse_sound.pitch_scale += 1.0 / 12.0 * 4.0

	await Timeout.seconds(blink_time)

	blink()


func start_blinking():
	RPC.call_rpc_clients(self, "start_blinking")
	blinking = true
	rocket_sprite.material.set_shader_parameter("shake_factor", 100.0)
	blink()


func stop_blinking():
	RPC.call_rpc_clients(self, "stop_blinking")
	blinking = false
	rocket_sprite.material.set_shader_parameter("shake_factor", 1.0)
	current_stuck_fuse_time = 0.0


func _local_integrate_forces(state):
	super._local_integrate_forces(state)

	if not activated:
		return

	var angle = self.rotation - PI / 2
	# lerp to target velocity:
	if lerpweight < 1.0:
		lerpweight += state.step * 0.2

	var angle_vector = Vector2(cos(angle), sin(angle))

	if DebugCanvas.is_debug_mode_enabled():
		DebugCanvas.debug_line_continuous(
			[
				self.global_position,
				self.global_position + Vector2(cos(target_angle), sin(target_angle)) * 100
			]
		)
		DebugCanvas.debug_line_continuous(
			[self.global_position, self.global_position + hand_vector * 100], Color(0, 0, 0, 1)
		)
		DebugCanvas.debug_line_continuous(
			[self.global_position, self.global_position + angle_vector * 100], Color(1, 0, 0, 1)
		)
	# 	DebugCanvas.debug_line_continuous([self.global_position, self.global_position + Vector2(cos(angle), sin(angle)) * 100 ], Color(1, 0, 0, 1))

	var lerp_speed = state.step * 0.2
	# Go faster if the hand is in the same direction as the rocket
	if Math.are_vectors_close(angle_vector, hand_vector, 0.5):
		pass
		# print("would've reset the integral and stuff")
	# if Math.are_vectors_close(angle_vector, hand_vector, 0.5):
	# 	var same_angle_speed_factor = angle_vector.distance_to(hand_vector) * 10.0
	# 	target_speed = lerp(target_speed, max_speed, lerp_speed * same_angle_speed_factor)
	# 	PIDRotation._reset_integral()
	# 	back_thruster_particles.process_material.initial_velocity_min = 200.0
	# 	back_thruster_particles.process_material.initial_velocity_max = 200.0

	# else:
	target_speed = lerp(target_speed, initial_target_speed, lerp_speed * 2.0)
	back_thruster_particles.process_material.initial_velocity_min = 100.0
	back_thruster_particles.process_material.initial_velocity_max = 200.0

	if time_since_last_check >= time_threshold:
		var displacement = position.distance_to(last_position)

		if displacement < displacement_threshold:
			stuck_counter += 1

			if stuck_counter == 1:
				start_blinking()

			elif displacement > displacement_threshold:
				stuck_counter = 0
				stop_blinking()

		last_position = position
		time_since_last_check = 0.0

	state.linear_velocity = state.linear_velocity.lerp(angle_vector * target_speed, lerpweight)


func stick_object(node, _position):
	var parent = node.get_parent()

	if parent is Character:
		if parent.is_stuck:
			return

		parent.stuck_change.emit(true)

	if parent is Rope:
		return

	var joint = PinJoint2D.new()
	var local_position = self.to_local(_position)

	joint.node_b = self.get_path()
	joint.node_a = node.get_path()
	joint.softness = 0.0
	joint.bias = 0.0

	joint.disable_collision = false

	joint.position = local_position

	add_child(joint, true)

	for stuck_object in objects_stuck:
		if is_instance_valid(stuck_object) and is_instance_valid(node):
			stuck_object.add_collision_exception_with(node)
			node.add_collision_exception_with(stuck_object)

	objects_stuck.append(node)

	if node.has_method("action_held"):
		usable_objects_stuck.append(node)

	if node is ExtendedRigidBody2D:
		node.set_meta("default_set_climbable", node.climbable)
		node.set_climbable(true)
		node.receive_stuck.emit(self)

	node.set_meta("default_angular_damp", node.get("angular_damp"))
	node.set_deferred("angular_damp", 100.0)

	stick_object_effects(local_position)


func stick_object_effects(sticking_point: Vector2):
	RPC.call_rpc_clients(self, "stick_object_effects", [sticking_point])

	var reference_sticky_particles = sticky_blob_particle_container.get_children()[0]
	var n_extra = ceil(sticking_point.length() / 5)
	var points = []
	points.append(sticking_point)

	# lerp points from 0,0 to point to avoid holes in the particle system:
	for _i in range(0, n_extra):
		var lerp_point = sticking_point.lerp(Vector2.ZERO, _i / float(n_extra))
		points.append(lerp_point)

	# # put points in a circle around the point:
	for _i in range(0, n_extra):
		var angle = _i / float(n_extra) * 2 * PI
		var circle_point = Vector2(cos(angle), sin(angle)) * 15 + sticking_point
		points.append(circle_point)

	for point in points:
		var sticky_particles_clone := reference_sticky_particles.duplicate()
		reference_sticky_particles.get_parent().add_child(sticky_particles_clone, true)
		sticky_particles_clone.position = point

	sticky_audio.play()


func _on_impact(impacts):
	for impact in impacts:
		if impact.object is StaticBody2D:
			# Add force to the rocket opposite of normal
			var normal = impact.normal
			var force = normal * 5000.0
			apply_impulse(force, Vector2.ZERO)
			apply_torque_impulse(10000.0 * normal.cross(Vector2.RIGHT))
			break

		if not impact.object is ExtendedRigidBody2D:
			continue

		if not sticky_area.overlaps_body(impact.object):
			continue

		# add_collision_exception_with(impact.object)

		var body = impact.object

		if body.get_parent() == self or body == self:
			return

		if body in objects_stuck:
			return

		if not body is ExtendedRigidBody2D:
			return

		if body.get_parent() is Character and not activated:
			return

		if body.get_parent() is Character and body.get_parent() == activated_by:
			return

		stick_object(impact.object, impact.local_position)
		break


func get_grab_point(point: Vector2, hand):
	if activated:
		return point

	return super.get_grab_point(point, hand)


func apply_punch(velocity: Vector2, power: float, source: Node):
	self.apply_impulse(velocity * 3.5)

	if power > 0:
		var damage = DamageEntity.new(
			{
				damage = 0 if not activated else floor(power * 60),
				damage_type = Damage.DamageType.BLUNT,
				source_object = source,
				target = self
			}
		)

		Damage.apply_damage(damage)


func _on_health_depleted():
	if not activated:
		activate_rocket()
		health_component.set_health(50)

	elif activated:
		explode()


func _on_receive_damage(damage: DamageEntity):
	if damage.damage_type == Damage.DamageType.ENERGY:
		_on_oblinterator_beam()
	elif damage.damage_type == Damage.DamageType.SHARP:
		activate_rocket()
	elif (
		damage.damage_type == Damage.DamageType.BLUNT
		and damage.source_object.get_parent() is Character
	):
		activated_by = damage.source_object.get_parent()
		activate_rocket()


func _on_oblinterator_beam():
	if not blinking:
		blinking = true
		blink()
		blinking = false


func destroy():
	super.destroy()

	for stuck_object in objects_stuck:
		if stuck_object.get_parent() is Character:
			stuck_object.get_parent().stuck_change.emit(false)

	ArenaContext.particle_canvas.unregister_particle_system(self, "back_thruster_particles")
	ArenaContext.background_shadow_canvas.remove_shadow_node(rocket_sprite)
	ArenaContext.background_shadow_canvas.remove_shadow_node(rocket_fake_top_sprite)
