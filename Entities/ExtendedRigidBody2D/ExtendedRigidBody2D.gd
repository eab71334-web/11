extends RigidBody2D
class_name ExtendedRigidBody2D

var LandingParticlesScene = preload("res://Effects/Particles/LandingParticles.tscn")

@export_group("Interactivity")
@export var climbable := false
@export var slingshottable := true
@export var action_throwable := false
@export var grab_force_multiplier := 1.0
@export var grab_points: GrabPoints = null
@export var explosion_power_multiplier := 1.0
@export var prioritized_action := false

@export_group("Health")
@export var health_component: HealthComponent

@export_group("Sounds")
@export var impact_sound: AudioStreamPlayer2D
@export var impact_force_threshold: float = 200.0

@export_subgroup("Pitch Scale")
@export var pitch_scale_enabled: bool = false
@export var pitch_scale_from := 1.0
@export var pitch_scale_to := 2.0

const IMPACT_PARTICLE_VELOCITY_THRESHOLD = 500

# Set this from node parent
var node_owner = self

var last_synced_state = null

var velocity_buffer: Array = range(5).map(func(_i): return Vector2.ZERO)
var velocity_buffer_index = 0

var grab_register: Dictionary = {}

var initial_volume_db: float = 0

# For how long this object can deal damage with impacts
var damaging_time := 0.0

var rpc_sync_enabled := true
var state_sync_hash: int
var hide_until_first_sync := false

signal grab(character: Character, hand: Hand)
signal grab_release(character: Character, hand: Hand)

signal before_destroyed
signal receive_impact(impacts: Array[Dictionary])

signal receive_punch(velocity: Vector2, power: float, by: Character)
signal receive_oblinterator_beam

signal receive_stuck(node: Node)

signal left_game_bounds(edge_normal: Vector2)


func _ready():
	RPC.register_method(self, "create_impact_particles", RPC.UNRELIABLE)
	RPC.register_method(self, "play_impact_sound", RPC.UNRELIABLE)
	RPC.register_method(self, "destroy", RPC.RELIABLE)

	if not ArenaContext.hosting:
		self.freeze = true
		if hide_until_first_sync:
			self.hide()

	Gravity.vector_change.connect(_on_gravity_change)
	receive_impact.connect(handle_impacts)

	if impact_sound:
		initial_volume_db = impact_sound.volume_db

	await ArenaLevel.arena_ready()
	state_sync_hash = ArenaContext.state_sync_manager.register_node(self)

	if grab_points:
		grab_points.setup(self)


func _integrate_forces(state: PhysicsDirectBodyState2D):
	if ArenaContext.hosting:
		_local_integrate_forces(state)


func _local_integrate_forces(state: PhysicsDirectBodyState2D):
	var impacts = get_collision_impacts(state)
	if impacts.size():
		emit_signal("receive_impact", impacts)


func _physics_process(delta):
	if ArenaContext.hosting:
		_local_physics_process(delta)
	else:
		_synced_physics_process(delta)


func _synced_physics_process(_delta):
	pass
	# process_synced_state()


func _process(_delta):
	if not ArenaContext.hosting:
		process_synced_state()


func _local_physics_process(delta):
	velocity_buffer[velocity_buffer_index] = linear_velocity
	velocity_buffer_index = (velocity_buffer_index + 1) % velocity_buffer.size()
	damaging_time = max(0, damaging_time - delta)

	if rpc_sync_enabled:
		ArenaContext.state_sync_manager.register_state(
			state_sync_hash, self.global_position, self.global_rotation
		)


func process_synced_state():
	var state = ArenaContext.state_sync_manager.get_current_state(state_sync_hash)
	var prev_state = last_synced_state
	last_synced_state = state
	if state:
		self.global_position = state[0]
		self.global_rotation = state[1]
		if prev_state:
			var delta = (state[2] - prev_state[2]) / 1000.0
			if delta:
				self.linear_velocity = (state[0] - prev_state[0]) / delta

		if hide_until_first_sync and self.visible == false:
			self.show()


func get_node_owner():
	return node_owner


func get_climbable(_character: Character):
	return climbable


func get_slingshottable():
	return slingshottable


func set_climbable(_climbable):
	self.climbable = _climbable


func set_slingshottable(_slingshottable):
	self.slingshottable = _slingshottable


func handle_impact_sound(impacts):
	# Handle impact sound, take only the biggest impact
	var biggest_impact_velocity = impacts[0].velocity.length()

	if impact_sound and biggest_impact_velocity > impact_force_threshold:
		var volume = Math.remap_clamped(
			biggest_impact_velocity,
			impact_force_threshold,
			impact_force_threshold * 2,
			initial_volume_db - 20.0,
			initial_volume_db
		)

		play_impact_sound(volume)


func handle_impact_particles(impacts):
	for impact in impacts:
		if impact.velocity.length() < IMPACT_PARTICLE_VELOCITY_THRESHOLD:
			continue

		var color: Variant = null
		if impact.object:
			if impact.object.get_parent() is Character:
				color = impact.object.get_parent().initial_player_color
			else:
				color = impact.object.get_meta("body_color", Color(.5, .4, .4))

		create_impact_particles(impact.local_position, impact.velocity, color)
		return


func handle_impacts(impacts):
	impacts.sort_custom(func(a, b): return a.velocity.length() > b.velocity.length())

	handle_impact_sound(impacts)
	handle_impact_particles(impacts)

	EventBus.emit_signal("impact", impacts)


func create_impact_particles(pos, vel, color):
	RPC.call_rpc_clients(self, "create_impact_particles", [pos, vel, color])

	var particles = LandingParticlesScene.instantiate()

	particles.process_material.initial_velocity_max = remap(vel.length(), 0, 650, 50, 100)
	if color:
		particles.process_material.color = color.lightened(0.4)
	particles.process_material.initial_velocity_min = 10.0
	particles.process_material.spread = remap(vel.length(), 0, 650, 45, 90)
	particles.explosiveness = 0.5
	particles.emitting = true
	particles.position = pos

	ArenaContext.particle_canvas.add_particles(particles)


func play_impact_sound(volume: float):
	RPC.call_rpc_clients(self, "play_impact_sound", [volume])
	# implement better control of these if necessary
	if pitch_scale_enabled:
		impact_sound.pitch_scale = randf_range(pitch_scale_from, pitch_scale_to)
	else:
		impact_sound.pitch_scale = 1.0

	impact_sound.volume_db = volume

	Audio.play(impact_sound, "impact")


func get_collision_impacts(state: PhysicsDirectBodyState2D):
	var contact_count = state.get_contact_count()
	if contact_count == 0:
		return []

	var velocity = get_max_buffered_velocity()

	var impacts = []
	for i in range(contact_count):
		var contact_normal = state.get_contact_local_normal(i)
		var impact_angle = contact_normal.angle_to(velocity)
		var object = state.get_contact_collider_object(i)
		var object_velocity = Vector2.ZERO

		if object:
			if object.has_method("get_max_buffered_velocity"):
				object_velocity = object.get_max_buffered_velocity()
			elif "linear_velocity" in object:
				object_velocity = object.linear_velocity

		if (velocity - object_velocity).length_squared() < 5.0:
			continue

		(
			impacts
			. append(
				{
					"normal": contact_normal,
					"angle": impact_angle,
					"velocity": velocity - object_velocity,
					"object": object,
					"local_position": state.get_contact_local_position(i),
				}
			)
		)

	return impacts


func get_max_buffered_velocity():
	var longest_velocity = Vector2.ZERO
	var longest_velocity_length = 0

	for velocity in velocity_buffer:
		var velocity_length = velocity.length_squared()
		if velocity_length > longest_velocity_length:
			longest_velocity = velocity
			longest_velocity_length = velocity_length

	return longest_velocity


func get_grab_force_multiplier(_character: Character):
	return grab_force_multiplier


func get_grab_point(point: Vector2, hand: Hand):
	if grab_points:
		return grab_points.get_grab_point(point, hand)
	return point


func register_grab(character: Character, hand: Hand):
	grab_register["%s_%s" % [character.player_index, hand.hand_name]] = hand
	emit_signal("grab", character, hand)


func release_all_grabs(grab_cooldown := 0.0):
	for key in grab_register.keys():
		if grab_register.has(key):
			var hand = grab_register[key]
			emit_signal("grab_release", hand.parent, grab_register[key])
			hand.release_grab(false)
			if grab_cooldown > 0:
				hand.set_grab_cooldown(grab_cooldown)


func unregister_grab(character: Character, hand: Hand, allow_throw = true):
	grab_register.erase("%s_%s" % [character.player_index, hand.hand_name])
	if not held_by_anyone() and allow_throw:
		var attachment = character.get_attachment(self)
		var recently_attached = (
			attachment and (Time.get_ticks_msec() - attachment.attached_at) < 250
		)

		# Prevent flinging away objects using the momentum from attaching it to the body
		if not recently_attached:
			apply_throw(character)

	emit_signal("grab_release", character, hand)


func held_by(player_index: int, hand_name: String):
	var held_hands = (
		["RH", "LH"]
		. map(func(hand): return grab_register.has("%s_%s" % [player_index, hand]))
		. filter(func(held): return held)
	)

	if hand_name == "EITHER":
		return held_hands.size() > 0

	if hand_name == "BOTH":
		return held_hands.size() == 2

	return grab_register.has("%s_%s" % [player_index, hand_name])


func held_by_anyone():
	return not grab_register.is_empty()


func get_holding_characters() -> Array[Character]:
	var characters: Array[Character] = []
	for hand in grab_register.values():
		if not is_instance_valid(hand):
			continue
		var character = hand.parent
		if not characters.has(character):
			characters.append(character as Character)

	return characters


func get_holding_hands() -> Array[Hand]:
	var hands: Array[Hand] = []
	for hand in grab_register.values():
		if not hands.has(hand):
			hands.append(hand as Hand)

	return hands


func apply_action_throw(impulse: Vector2, _thrower: Character):
	self.apply_impulse(impulse * clamp(self.mass, 1.5, 10.0) / 5.0)
	damaging_time = 1.0


func apply_throw(thrower: Character):
	self.apply_impulse(
		(
			(get_max_buffered_velocity() - thrower.body.linear_velocity)
			* clamp(self.mass - 2, 0.5, 10.0) ** 1.35
		)
	)
	damaging_time = 1.0


func apply_punch(velocity: Vector2, power: float, source: Node):
	self.apply_impulse((velocity / 4) * min(10, self.mass))
	if action_throwable:
		for hand in get_holding_hands():
			hand.release_grab(false)
			hand.set_grab_cooldown(0.5)

	if power > 0:
		var damage = DamageEntity.new(
			{
				damage = floor(power * 60),
				damage_type = Damage.DamageType.BLUNT,
				source_object = source,
				source_character = source.get_parent(),
				target = self
			}
		)

		Damage.apply_damage(damage)
	damaging_time = 1.0


# Used for dealing more damage on impact when something has been recently thrown
func damaging():
	return self.damaging_time > 0


func set_damaging_time(time: float):
	self.damaging_time = time


func get_related_physics_bodies():
	var bodies = [self]
	for body in node_owner.get_children():
		if body is PhysicsBody2D and not bodies.has(body):
			bodies.append(body)

	return bodies


func destroy():
	RPC.call_rpc_clients(self, "destroy")
	emit_signal("before_destroyed")

	release_all_grabs()
	call_deferred("queue_free")


func _on_gravity_change(_gravity_vector: Vector2):
	self.set_sleeping(false)


# Used for jointing objects to target position
func set_temporary_global_position(new_pos: Vector2, disable_sync_on_related_bodies := false):
	var prev_pos = self.global_position
	var related_bodies = (
		get_related_physics_bodies().filter(func(b): return b is ExtendedRigidBody2D)
		if disable_sync_on_related_bodies
		else [self]
	)
	for body in related_bodies:
		body.rpc_sync_enabled = false
		body.set_deferred("rpc_sync_enabled", true)

	self.global_position = new_pos
	set_deferred("global_position", prev_pos)


static func is_throwable(body):
	if body == null:
		return false

	if body is ExtendedRigidBody2D:
		return body.get_throwable()

	if body is RigidBody2D:
		return true

	return true


static func is_climbable(body, character: Character):
	if body == null:
		return false

	if body is ExtendedRigidBody2D:
		return body.get_climbable(character)

	if body is StaticBody2D or body is TileMap:
		return true

	return false


static func is_slingshottable(body):
	if body == null:
		return false

	if body is ExtendedRigidBody2D:
		return body.get_slingshottable()

	if body is StaticBody2D or body is TileMap:
		return true

	return false
