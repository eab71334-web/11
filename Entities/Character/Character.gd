extends ExtendedNode2D

class_name Character

enum UncurlReason { RELEASE, DEATH }
enum DeathReason { OUT_OF_BOUNDS, SPIKES, KILLED }

const HAND_NAMES = ["LH", "RH"]
const COYOTE_TIME_MS = 100
const JUMP_BUFFER_TIME_MS = 250

# Needs to be an even number
const ARM_SEGMENTS = 4

const HAND_SPEED = 7.5 * 10 ** 5
const BODY_FACTOR = 2.15
const BODY_PULL_SPEED = HAND_SPEED * BODY_FACTOR
const AIR_SPEED_MULTIPLIER = 0.35

const JUMP_VELOCITY = 1.5 * 10 ** 3

const MAX_SLINGSHOT_VELOCITY = 2.25 * 10 ** 5

const SLINGSHOT_ARM_STRETCH_THRESHOLD = 1.35
const SLINGSHOT_IMPULSE_FACTOR = 2.5 * 10 ** 2
const SLINGSHOT_FRAME_BUFFER = 10
const SLINGSHOT_DISTANCE_THRESHOLD_1H = 70
const SLINGSHOT_DISTANCE_THRESHOLD_2H = 40
const SLINGSHOT_VECTOR_SCALE_2H = 1.5

const CURL_COOLDOWN = 0.5
const STUN_TIME = 5.0 * 0.75

const ARM_JOINT_SOFTNESS = 0.2
const ARM_MASS = 2

# slingshot sound consts
const MIN_SLINGSHOT_VECTOR_SOUND_THRESHOLD = 75
const MAX_SLINGSHOT_VECTOR_SOUND_THRESHOLD = 200
const SLINGSHOT_SOUND_PITCH_MIN = 1.0
const SLINGSHOT_SOUND_PITCH_MAX = 1.5
const SLINGSHOT_SOUND_MIN_VOLUME = -30
const SLINGSHOT_SOUND_MAX_VOLUME = 0

signal curl_change(curled: bool)
signal stun_change(stunned: bool, manual: bool)
signal stuck_change(stuck: bool)
signal slingshot_released(impulse: Vector2)
signal slingshot_started
signal death(params: Dictionary)

static var FILL_COLORS = [
	Color("FCD570"),
	Color("E85586"),
	Color("46DBAC"),
	Color("BA7CE5"),
]
var BORDER_COLORS = [
	Color.html("3F351C"),
	Color.html("3A1522"),
	Color.html("12372B"),
	Color.html("2F1F39"),
]

var SwooshParticlesScene: PackedScene = preload("res://Effects/Particles/SwooshParticles.tscn")

@export var player_index = 0

var player_color := Color(1, 1, 1, 1)
var initial_player_color := player_color
var initial_player_border_color := player_color

@onready var hands: Array[Hand] = [$LeftHand as Hand, $RightHand as Hand]
@onready var feet: Array[RigidBody2D] = [$LeftFoot as RigidBody2D, $RightFoot as RigidBody2D]
@onready var legs: Array[RigidBody2D] = [
	$LeftUpperLeg as RigidBody2D,
	$LeftLowerLeg as RigidBody2D,
	$RightUpperLeg as RigidBody2D,
	$RightLowerLeg as RigidBody2D
]

@onready var leg_draw_nodes = [
	[
		$LeftUpperLeg/BodyJoint,
		$LeftLowerLeg/UpperLegJoint,
		$LeftFoot,
	],
	[
		$RightUpperLeg/BodyJoint,
		$RightLowerLeg/UpperLegJoint,
		$RightFoot,
	]
]

@onready var body := $Body as RigidBody2D
@onready var grab_casts: Array[ShapeCast2D] = [
	$LeftHand/GrabCast as ShapeCast2D, $RightHand/GrabCast as ShapeCast2D
]
@onready var punch_casts: Array[ShapeCast2D] = [
	$LeftHand/PunchCast as ShapeCast2D, $RightHand/PunchCast as ShapeCast2D
]

@onready var curl_boost_cooldown: Timer = $CurlBoostCooldown
@onready var jump_cooldown: Timer = $JumpCooldown
@onready var punch_cooldown: Timer = $PunchCooldown
@onready var stun_timer: Timer = $StunTimer

@onready var health_bar = $HealthBar
@onready var player_number = $PlayerNumber

@onready var charge_slingshot_sound = %ChargeSlingshotSound as AudioStreamPlayer2D
@onready var release_slingshot_sound = %ReleaseSlingshotSound as AudioStreamPlayer2D
@onready var jump_sound = %JumpSound as AudioStreamPlayer2D

@onready var hat_slot = $Body/HatSlot as HatSlot
@onready var action_prompt := %CharacterActionPrompt

var idle_arm_length = 0

var rigid_bodies = []

var arm_draw_nodes = [null, null]
var arm_joints = [null, null]
var arm_segments = [null, null]

var collision_exception_removal_queue: Array[Dictionary] = []

var curled := false
var dead := false
var stunned := false

var curl_cooldown = false

var charging_slingshot := false
var slingshot_vector := Vector2.ZERO
var slingshot_vector_history: PackedVector2Array = []
var slingshot_vector_history_index := 0

var step_foot_index := 0
var last_step_position = null

var punch_hand_index := 0

var time_since_last_punched := 99999.0
var last_punched_direction = Vector2.ZERO

var time_since_last_thrown := 99999.0
var last_thrown_direction = Vector2.ZERO

var time_since_last_action_thrown := 99999.0
var last_action_thrown_direction = Vector2.ZERO

var last_jumpable_time := -1
var last_jump_attempt_time := -1

var last_slingshot_release_time := -1

var max_health := 100
var health := 100

var stun_damage_diminishing_returns := 1.0

var holding_action := false

var is_stuck := false

var body_attachments: Array[Dictionary] = []

var input: PlayerInput = null


static func get_color(_player_index: int):
	return FILL_COLORS[_player_index]


func _ready():
	RPC.register_method(self, "sync_health", RPC.RELIABLE)
	RPC.register_method(self, "sync_stunned", RPC.RELIABLE)
	RPC.register_method(self, "sync_dead", RPC.RELIABLE)
	RPC.register_method(self, "sync_charging_slingshot", RPC.RELIABLE)
	RPC.register_method(self, "play_jump_sound", RPC.RELIABLE)
	RPC.register_method(self, "sync_start_joy_vibration", RPC.RELIABLE)

	ZIndex.set_layer(self, ZIndex.CHARACTER)

	# This class shouldn't care about player index.
	# Colors and inputs should be set outside this class
	player_color = FILL_COLORS[player_index]
	initial_player_color = player_color
	initial_player_border_color = BORDER_COLORS[player_index]

	generate_arms()
	generate_graphics()
	setup_grab_point()

	rigid_bodies.append(body)
	rigid_bodies.append_array(hands)
	rigid_bodies.append_array(feet)
	rigid_bodies.append_array(legs)

	for rigid_body in rigid_bodies:
		rigid_body.node_owner = self

	input = InputManager.get_player_input(player_index)
	input.reset_mouse_position()

	add_to_group("characters")

	add_internal_collision_exceptions()

	slingshot_vector_history.resize(SLINGSHOT_FRAME_BUFFER)
	reset_slingshot_vector()

	if ArenaContext.hosting:
		health_component.health_depleted.connect(_on_health_depleted)
		health_component.health_changed.connect(_on_health_changed)
		health_component.receive_damage.connect(_on_receive_damage)

	stun_change.connect(_on_stun_change)
	stuck_change.connect(_on_stuck_change)

	action_prompt.character = self


func _physics_process(delta):
	super._physics_process(delta)
	update_slingshot_vector()


func _local_physics_process(delta):
	if can_jump():
		last_jumpable_time = Time.get_ticks_msec()

	move(delta)
	update_step()

	if input.is_action_just_pressed("JUMP"):
		jump()
	elif (
		last_jump_attempt_time > 0
		and (Time.get_ticks_msec() - last_jump_attempt_time) < JUMP_BUFFER_TIME_MS
	):
		jump(true)

	holding_action = input.is_action_pressed("ACTION")

	if input.is_action_just_pressed("ACTION"):
		action_pressed()
	if input.is_action_pressed("ACTION"):
		action_held()
	if input.is_action_just_released("ACTION"):
		action_released()

	time_since_last_punched += delta
	time_since_last_thrown += delta
	time_since_last_action_thrown += delta

	update_steady_aim_joints()


func generate_graphics():
	body.generate_graphics()
	for hand in hands:
		hand.generate_graphics()
	for foot in feet:
		foot.generate_graphics()

	health_bar.generate_graphics()
	player_number.generate_graphics()
	$SlingshotArrow.setup(self)


func setup_grab_point():
	var collider = CollisionShape2D.new()
	collider.shape = CircleShape2D.new()

	collider.visible = false


func set_arm_joint_softness(softness):
	for arm in arm_joints:
		for join in arm:
			join.softness = softness


func generate_arms():
	for i in hands.size():
		var direction = -1 if i == 0 else 1
		var hand = hands[i]
		var start_pos = body.position + Vector2(15 * direction, hand.position.y)
		var end_pos = hand.position
		var arm_length = end_pos - start_pos
		self.idle_arm_length = arm_length.length()

		var segment_length = arm_length / ARM_SEGMENTS
		var segments = []
		arm_draw_nodes[i] = []
		arm_joints[i] = []
		arm_segments[i] = []

		for j in ARM_SEGMENTS:
			var segment := ExtendedRigidBody2D.new()
			segment.position = start_pos + j * segment_length + segment_length / 2
			segment.mass = ARM_MASS
			segment.gravity_scale = 0
			segment.set_collision_layer_value(1, false)
			segment.set_collision_mask_value(1, false)
			segment.set_collision_layer_value(11, true)
			segment.set_collision_mask_value(19, true)

			ZIndex.set_layer(
				segment,
				(
					ZIndex.CHARACTER_LEFT_HAND
					if hand.hand_name == "LH"
					else ZIndex.CHARACTER_RIGHT_HAND
				),
				1
			)

			var collider = CollisionShape2D.new()
			collider.rotation = PI / 2
			collider.shape = CapsuleShape2D.new()
			collider.shape.radius = 3
			collider.shape.height = segment_length.length() + (4 if j == ARM_SEGMENTS - 1 else 12)
			collider.set_meta("original_height", collider.shape.height)
			segment.add_child(collider, true)

			var occluder := ParticleOccluder.new(Shapes.rectangle(segment_length.length() + 4, 4))

			segment.add_child(occluder, true)
			segments.append(segment)
			segment.name = "arm" + str(i) + "_segment_" + str(j)
			rigid_bodies.append(segment)
			arm_segments[i].append(segment)
			add_child(segment, true)

		var joint_bodies = [body]
		joint_bodies.append_array(segments)

		for j in range(1, joint_bodies.size()):
			var joint_body = joint_bodies[j]
			var joint := PinJoint2D.new()
			joint.position = -segment_length / 2
			joint.node_a = joint_bodies[j - 1].get_path()
			joint.node_b = joint_body.get_path()
			joint.softness = 0.0 if j == 1 else ARM_JOINT_SOFTNESS
			joint.bias = 1.0 if j == 1 else 0.0
			joint.scale = Vector2.ONE * 0.75
			# joint.visible = false
			joint_body.add_child(joint, true)
			arm_joints[i].append(joint)
			if j == 1:
				arm_draw_nodes[i].append(joint)
			elif j == ceil(joint_bodies.size() / 2.0):
				arm_draw_nodes[i].append(joint)

		var last_joint_body = joint_bodies[joint_bodies.size() - 1]
		var last_joint := PinJoint2D.new()
		last_joint.position = segment_length / 2
		last_joint.node_a = last_joint_body.get_path()
		last_joint.node_b = hand.get_path()
		last_joint.visible = false
		last_joint_body.add_child(last_joint, true)
		arm_joints[i].append(last_joint)

		arm_draw_nodes[i].append(hand)


func add_internal_collision_exceptions():
	var exception_bodies = rigid_bodies
	for i in exception_bodies.size():
		var _body = exception_bodies[i]
		for j in exception_bodies.size():
			if i == j:
				continue
			var other_body = exception_bodies[j]
			_body.add_collision_exception_with(other_body)

		for j in grab_casts.size():
			var grab_cast = grab_casts[j]
			grab_cast.add_exception(_body)

	for i in punch_casts.size():
		var punch_cast = punch_casts[i]
		punch_cast.add_exception(body)


func move(delta: float):
	if dead or stunned:
		return

	var both_hands_climbing = hands.all(func(hand): return hand.climbing())

	var combined_velocity = hands.reduce(
		func(acc, hand): return acc + hand.get_movement(), Vector2.ZERO
	)

	var limited_velocity = (
		combined_velocity.normalized() if combined_velocity.length() > 1 else combined_velocity
	)

	if both_hands_climbing:
		body.apply_force(limited_velocity * BODY_PULL_SPEED * delta)


func stun(manual: bool = false):
	if stunned:
		return

	sync_stunned(true, manual)

	for hand in hands:
		hand.uncurl()
		hand.reset_punch()

	await stun_timer.timeout
	stun_damage_diminishing_returns = 1.0
	if not dead:
		sync_health(max_health)

	sync_stunned(false, manual)


func curl():
	if dead:
		return

	if curl_cooldown or curled:
		return

	curled = true

	emit_signal("curl_change", self.curled)


func uncurl(_reason: UncurlReason):
	if not curled:
		return

	curled = false
	emit_signal("curl_change", self.curled)


func can_jump():
	var stepped = feet.any(func(foot): return foot.step_joint)
	return (standing() or stepped) and jump_cooldown.time_left == 0


# TODO: Does this handle flipped gravity?
func jump(buffered := false):
	if (
		(Time.get_ticks_msec() - last_jumpable_time) > COYOTE_TIME_MS
		or jump_cooldown.time_left > 0
		or stunned
		or dead
	):
		if not buffered:
			last_jump_attempt_time = Time.get_ticks_msec()
		return
	last_jump_attempt_time = -1
	body.impact_squash.squash(Vector2.RIGHT * 2000, Vector2.ZERO)
	for i in range(-1, 2):
		body.create_impact_particles(
			body.global_position + Vector2.DOWN * 20 + Vector2.RIGHT * 10 * i,
			Vector2.DOWN * JUMP_VELOCITY * 0.5,
			self.initial_player_color
		)

	# # UNCOMMENT TO DEBUG JUMP BUFFERING AND COYOTE
	# if not can_jump():
	# 	self.modulate = Color.BLUE
	# 	Timeout.seconds(0.25).connect(func(): self.modulate = Color.WHITE)
	# elif buffered:
	# 	self.modulate = Color.RED
	# 	Timeout.seconds(0.25).connect(func(): self.modulate = Color.WHITE)

	feet.map(func(foot): foot.unstep())

	self.reset_velocity_and_apply_impulse(Vector2(0, -JUMP_VELOCITY * 5), 0.25)

	var apply_ground_impulse = (
		body.ground_body
		and body.ground_body.has_method("apply_impulse")
		and body.ground_body.has_method("held_by")
		and body.ground_body.held_by(player_index, "EITHER")
	)

	if apply_ground_impulse:
		body.ground_body.apply_impulse(Vector2(0, JUMP_VELOCITY * 10))

	jump_cooldown.start()
	play_jump_sound()


func play_jump_sound():
	RPC.call_rpc_clients(self, "play_jump_sound")
	jump_sound.play()


func action_pressed():
	if dead:
		return

	var held_objects = get_held_objects()

	for list in held_objects:
		var object = list[0]

		if object == null:
			continue

		var holding_hands = list.slice(1)

		if object.has_method("action_pressed"):
			object.action_pressed(holding_hands)


func action_held():
	if dead:
		return

	var performed_action = false
	var held_objects = get_held_objects()

	# If we are holding an object that has a prioritized action, only perform that action
	if held_objects.any(
		func(l): return l[0] is ExtendedRigidBody2D and l[0].prioritized_action == true
	):
		held_objects = (
			held_objects
			. filter(
				func(l): return l[0] is ExtendedRigidBody2D and l[0].prioritized_action == true
			)
			. slice(0, 1)
		)

	for list in held_objects:
		var object = list[0]

		if object == null:
			continue

		var holding_hands = list.slice(1)

		if object.has_method("action_held"):
			object.action_held(holding_hands)
			performed_action = true
		elif "action_throwable" in object and object.action_throwable:
			for hand in holding_hands:
				var opposite = hand.get_opposite_hand()

				if not is_instance_valid(opposite.grab_body):
					continue

				if opposite.grab_body and not opposite.grab_body.has_method("action_held"):
					hand.charge_throw()
					performed_action = true

	if not performed_action:
		if hands.all(func(hand): return ExtendedRigidBody2D.is_slingshottable(hand.grab_body)):
			charge_slingshot()
		else:
			charge_punch()


func action_released():
	if dead:
		return

	var held_objects = get_held_objects()

	for list in held_objects:
		var object = list[0]

		if object == null:
			continue

		var holding_hands = list.slice(1)

		if object.has_method("action_released"):
			object.action_released(holding_hands)

	var did_throw = release_charge_throw()
	if not did_throw:
		release_punch()
		release_slingshot()


func attach_to_body(object: RigidBody2D, offset := Vector2.ZERO, steady_aimable := true):
	if object_attached_to_body(object):
		return

	var joint = PinJoint2D.new()
	joint.node_a = self.body.get_path()
	joint.node_b = object.get_path()
	joint.softness = 0.5
	joint.disable_collision = false

	object.set_temporary_global_position(body.global_position + offset, true)

	self.body.add_child(joint, true)
	body_attachments.append(
		{
			"joint": joint,
			"object": object,
			"steady_aim_joints": [],
			"steady_aimable": steady_aimable,
			"attached_at": Time.get_ticks_msec()
		}
	)
	if steady_aimable:
		self.body.lock_rotation = true


func detach_from_body(object: RigidBody2D):
	var attachment = body_attachments.filter(func(att): return att["object"] == object).pop_front()

	if attachment:
		attachment["joint"].queue_free()
		for joint in attachment["steady_aim_joints"]:
			joint.queue_free()
		body_attachments.erase(attachment)

	if body_attachments.filter(func(a): return a.steady_aimable).size() == 0:
		self.body.lock_rotation = false


func get_attachment(object):
	return body_attachments.filter(func(att): return att["object"] == object).pop_front()


func set_attachment_steady_aimable(object: RigidBody2D, steady_aimable: bool):
	var attachment = get_attachment(object)

	if attachment:
		attachment["steady_aimable"] = steady_aimable

	self.body.lock_rotation = body_attachments.filter(func(a): return a.steady_aimable).size() > 0


func object_attached_to_body(object: RigidBody2D):
	return body_attachments.any(func(attachment): return attachment["object"] == object)


func release_charge_throw():
	var did_throw = false
	for hand in hands:
		if hand.charging_throw:
			var opposite_hand = hand.get_opposite_hand()
			if (
				opposite_hand.charging_throw
				and opposite_hand.charge_throw_object == hand.charge_throw_object
			):
				hand.release_charge_throw(true)
				opposite_hand.release_charge_throw(false, Vector2.ZERO)
			else:
				hand.release_charge_throw()

			did_throw = true

	return did_throw


func charge_slingshot():
	if not charging_slingshot:
		slingshot_started.emit()
		sync_charging_slingshot(true, false)


func charge_punch():
	if punch_cooldown.time_left > 0 or stunned or dead:
		return

	var charging_at_least_one = false

	for _hand in hands:
		if _hand.grabbing or _hand.has_punch_cooldown():
			continue
		_hand.charge_punch()
		charging_at_least_one = true

	if charging_at_least_one:
		punch_cooldown.start()


func is_hand_preferred_punch_direction(hand, moving_direction: int):
	match moving_direction:
		1:
			return hand.hand_name == "RH"
		-1:
			return hand.hand_name == "LH"
		_:
			return false


func get_preferred_punch_hand():
	# is this the best metric for when you want to use which hand?
	var moving_direction = sign(body.linear_velocity.x)
	var preferred_hand

	for hand in hands:
		if not hand.charging_punch:
			continue

		if is_hand_preferred_punch_direction(hand, moving_direction):
			preferred_hand = hand
			break

		preferred_hand = hand

	return preferred_hand


func is_both_hand_curled():
	return hands.all(func(hand): return hand.curled)


func release_punch():
	var punch_hand = get_preferred_punch_hand()

	if punch_hand and not punch_hand.grabbing:
		punch_hand.release_punch()

	await Timeout.seconds(.2)
	for _hand in hands:
		if _hand.curled:
			_hand.uncurl()


func release_slingshot(should_curl := true):
	var released_slingshot_vector = get_buffered_slingshot_vector()
	var impulse = released_slingshot_vector * SLINGSHOT_IMPULSE_FACTOR
	if impulse.length() > MAX_SLINGSHOT_VELOCITY:
		impulse = impulse.normalized() * MAX_SLINGSHOT_VELOCITY

	var did_slingshot = false
	if impulse != Vector2.ZERO and not curled:
		did_slingshot = true
		if should_curl:
			curl()

		body.apply_impulse(impulse)

		var ray = CollisionCheck.wide_ray(
			body.global_position,
			body.global_position + impulse.normalized() * 200,
			30,
			3,
			["Slingshot Destroyable"]
		)

		if not ray.is_empty():
			var node = ray.collider.node_owner if "node_owner" in ray.collider else ray.collider
			if node.has_method("destroy"):
				node.destroy()

		slingshot_released.emit(impulse)

	sync_charging_slingshot(
		false, did_slingshot, released_slingshot_vector if did_slingshot else Vector2.ZERO
	)
	if did_slingshot and should_curl:
		await Timeout.seconds(0.25)
		uncurl(UncurlReason.RELEASE)


func die(opts := {}):
	if self.dead:
		return

	# Let's aim the hat direction upwards from the edge_normal so it flies back onto the center of the arena
	var edge_normal = opts.edge_normal if opts.has("edge_normal") else Vector2.ZERO
	var hat_direction = (
		-edge_normal.rotated(edge_normal.x * PI / 3)
		if opts.reason == DeathReason.OUT_OF_BOUNDS
		else Vector2.UP
	)

	# TODO: Should probably take the hat's mass into consideration
	var force = hat_direction * 3000

	call_deferred("unequip_hat", force)

	for i in 2:
		arm_joints[i][0].node_a = ""
		hands[i].gravity_scale = 5.0
		legs[i * 2].get_node("BodyJoint").node_a = ""
		# body.set_collision_layer_value(2, false)
		body.grab_force_multiplier = 1.0

		feet[i].unstep()
		reset_slingshot_vector()

	sync_dead(true, opts)


func update_slingshot_vector():
	if not charging_slingshot:
		slingshot_vector = Vector2.ZERO
		return

	var slingshot_point = Vector2.ZERO
	var slingshot_vector_scale = 1

	var mid_point = (hands[0].global_position + hands[1].global_position) / 2
	var mid_vector = mid_point - body.global_position
	var average_arm_stretch = (self.get_arm_stretch("LH") + self.get_arm_stretch("RH")) / 2

	if average_arm_stretch > SLINGSHOT_ARM_STRETCH_THRESHOLD:
		slingshot_point = mid_vector
		slingshot_vector_scale = SLINGSHOT_VECTOR_SCALE_2H

		var collisions = (
			CollisionCheck
			. ray(
				body.global_position,
				body.global_position + slingshot_point * 1.5,
				["Player Body Collidable"],
			)
		)
		var body_would_collide = not collisions.is_empty()

		if body_would_collide:
			var close_wall_normals = body.get_close_wall_normals()
			var slingshot_point_normalized = slingshot_point.normalized()
			if close_wall_normals.size():
				var closest_normal = close_wall_normals[0]
				for normal in close_wall_normals:
					if (
						normal.dot(slingshot_point_normalized)
						< closest_normal.dot(slingshot_point_normalized)
					):
						closest_normal = normal

				var angle_to_normal = slingshot_point.angle_to(closest_normal)
				slingshot_point = (
					closest_normal.rotated(-PI / 2 * sign(angle_to_normal))
					* slingshot_point.length()
				)

	set_slingshot_vector(slingshot_point * slingshot_vector_scale)


func set_slingshot_vector(_slingshot_vector: Vector2):
	slingshot_vector = _slingshot_vector

	slingshot_vector_history_index = (
		(slingshot_vector_history_index + 1) % slingshot_vector_history.size()
	)
	slingshot_vector_history[slingshot_vector_history_index] = slingshot_vector

	if slingshot_vector != Vector2.ZERO:
		var pitch = Math.remap_clamped(
			slingshot_vector.length(),
			MIN_SLINGSHOT_VECTOR_SOUND_THRESHOLD,
			MAX_SLINGSHOT_VECTOR_SOUND_THRESHOLD,
			SLINGSHOT_SOUND_PITCH_MIN,
			SLINGSHOT_SOUND_PITCH_MAX
		)

		charge_slingshot_sound.pitch_scale = pitch
		charge_slingshot_sound.volume_db = Math.remap_clamped(
			slingshot_vector.length(),
			MIN_SLINGSHOT_VECTOR_SOUND_THRESHOLD * .75,
			MAX_SLINGSHOT_VECTOR_SOUND_THRESHOLD,
			SLINGSHOT_SOUND_MIN_VOLUME,
			SLINGSHOT_SOUND_MAX_VOLUME
		)

		if not charge_slingshot_sound.playing:
			charge_slingshot_sound.play()


# TODO:
# - Reposition feet in a natural pose when standing still?
func update_step():
	if not body.on_ground or stunned or dead or jump_cooldown.time_left > 0:
		return

	var foot_cast = $Body/FootCast
	var dir = sign(body.linear_velocity.x)
	var angle = (PI / 2 + -dir * (PI / 2 - PI / 8)) * Gravity.vector.y - body.rotation
	if abs(body.linear_velocity.x) < 50:
		angle = PI / 2 * Gravity.vector.y - body.rotation
	foot_cast.target_position = foot_cast.position + Vector2(cos(angle), sin(angle)) * 100

	if not foot_cast.is_colliding():
		return

	var normal = foot_cast.get_collision_normal()
	if abs(normal.angle_to(-Gravity.vector)) > TAU / 4:
		return

	var unstepped_feet = feet.filter(func(foot): return not foot.step_joint)
	var step_position = foot_cast.get_collision_point()
	if (
		unstepped_feet.size() == 0
		and last_step_position != null
		and step_position.distance_to(last_step_position) < 50
	):
		return

	var foot_distances := feet.map(
		func(foot): return foot.global_position.distance_to(body.global_position)
	)
	step_foot_index = (foot_distances.find(foot_distances.max()))
	var step_foot = unstepped_feet[0] if unstepped_feet.size() else feet[step_foot_index]
	step_foot.unstep()

	step_foot.step(step_position, foot_cast.get_collider(), normal)
	last_step_position = step_position


func update_steady_aim_joints():
	var steady_aimable_attachments = body_attachments.filter(
		func(attachment): return attachment.steady_aimable
	)

	for attachment in steady_aimable_attachments:
		if not is_instance_valid(attachment.object):
			continue
		var holding_hands = attachment.object.get_holding_hands().filter(
			func(h): return h.parent == self
		)
		var combined_hand_movement = holding_hands.reduce(
			func(acc, hand): return acc + hand.get_movement(), Vector2.ZERO
		)
		var movement_angle = combined_hand_movement.angle()
		var object_angle = attachment.object.global_rotation
		var angle_diff = Math.angle_diff(object_angle, movement_angle)

		var should_steady = combined_hand_movement.length() <= 0.25 or abs(angle_diff) < PI / 32

		if attachment.steady_aim_joints.size():
			if should_steady:
				return

			for joint in attachment.steady_aim_joints:
				joint.queue_free()

			attachment.steady_aim_joints.clear()
		else:
			if not should_steady:
				return

			# Add an extra joint to the weapon to make it more stable
			for hand in holding_hands:
				var joint = PinJoint2D.new()
				joint.node_a = body.get_path()
				joint.node_b = attachment.object.get_path()
				joint.softness = 0.15
				joint.disable_collision = false
				joint.position = hand.global_position - body.global_position
				body.add_child(joint, true)
				attachment.steady_aim_joints.append(joint)


func add_external_collision_exception_with(
	exception_body: PhysicsBody2D, rigid_body_list = rigid_bodies
):
	# if not is_instance_valid(exception_body):
	# 	return

	var exception_bodies = (
		exception_body.get_related_physics_bodies()
		if exception_body is ExtendedRigidBody2D
		else [exception_body]
	)

	for _body in rigid_body_list:
		for _exception_body in exception_bodies:
			_body.add_collision_exception_with(_exception_body)


func remove_external_collision_exception_with(exception_body: PhysicsBody2D):
	var exception_bodies = (
		exception_body.get_related_physics_bodies()
		if exception_body is ExtendedRigidBody2D
		else [exception_body]
	)
	for _body in rigid_bodies:
		for _exception_body in exception_bodies:
			_body.remove_collision_exception_with(_exception_body)


func set_arm_softness(hand_name, softness):
	var i = get_hand_index(hand_name)
	var arm = arm_joints[i]
	for j in range(1, arm.size() - 1):
		var joint = arm[j]
		joint.softness = softness


func get_arm_vector(hand_name):
	var i = get_hand_index(hand_name)
	var arm = arm_draw_nodes[i]
	var points = arm.map(func(joint: Node2D): return joint.global_position - global_position)
	var last_point = points[points.size() - 1]
	return last_point - points[0]


func get_arm_stretch(hand_name):
	return get_arm_vector(hand_name).length() / idle_arm_length


func get_arm_draw_nodes(hand_name):
	return arm_draw_nodes[get_hand_index(hand_name)]


func get_leg_draw_nodes(foot_name):
	return leg_draw_nodes[get_foot_index(foot_name)]


func get_hand(hand_name):
	var i = get_hand_index(hand_name)
	return hands[i]


func get_buffered_slingshot_vector():
	var last_non_zero_vector := Vector2.ZERO
	for i in slingshot_vector_history.size():
		var vector = slingshot_vector_history[slingshot_vector_history_index - i]
		if vector != Vector2.ZERO:
			last_non_zero_vector = vector
			break

	return last_non_zero_vector


func get_hand_index(hand_name):
	return 0 if hand_name == "LH" else 1


func get_foot_index(foot_name):
	return 0 if foot_name == "LF" else 1


# Returns an array of [body, hand_name], or [body, hand_name_1, hand_name_2] if both hands are holding the same object
func get_held_objects():
	var held_objects = []
	for i in 2:
		var hand = hands[i]
		if hand.grab_body:
			if i == 1 and held_objects.size() == 1 and held_objects[0][0] == hand.grab_body:
				held_objects[0].append(hand)
			else:
				held_objects.append([hand.grab_body, hand])

	return held_objects


func set_velocity(velocity: Vector2, limb_factor = 0.0):
	if not dead:
		for rb in rigid_bodies:
			if rb == body:
				continue

			rb.set_linear_velocity(velocity * limb_factor)

		for hand in hands:
			hand.set_linear_velocity(velocity)

	body.set_linear_velocity(velocity)


func apply_force(force: Vector2, limb_factor = 0.0):
	if not dead:
		for rb in rigid_bodies:
			if rb == body:
				continue

			rb.apply_force(force * limb_factor)

		for hand in hands:
			hand.apply_force(force)

	body.apply_force(force)


func apply_impulse(impulse: Vector2, limb_factor = 0.0):
	if not dead:
		for rb in rigid_bodies:
			if rb == body or rb == hands[0] or rb == hands[1]:
				continue

			rb.apply_impulse(impulse * limb_factor * rb.mass / 10)

		for hand in hands:
			hand.apply_impulse(impulse * hand.mass / 10)

	body.apply_impulse(impulse * body.mass / 10)


func reset_velocity_and_apply_impulse(impulse: Vector2, limb_factor = 0.0):
	body.limit_velocity = false
	for rb in rigid_bodies:
		rb.set_linear_velocity(Vector2(rb.linear_velocity.x, min(rb.linear_velocity.y, 0)))
		rb.set_angular_velocity(0)

	await Timeout.next_physics_frame()
	apply_impulse(impulse, limb_factor)

	await Timeout.next_physics_frame()
	body.limit_velocity = true


func set_arm_collision(hand_name: String, num_segments: int, value: bool):
	var segments = arm_segments[get_hand_index(hand_name)]
	for i in range(num_segments):
		var segment = segments[-i - 1]
		CollisionLayers.set_layer_value(segment, "Player Limbs", value)
		CollisionLayers.set_mask_value(segment, "Player Limbs Collidable", value)


func sync_health(_health: float):
	RPC.call_rpc_clients(self, "sync_health", [_health])

	if not ArenaContext.hosting:
		health_component.set_health(_health)


func sync_stunned(_stunned: bool, manual):
	RPC.call_rpc_clients(self, "sync_stunned", [_stunned, manual])

	stun_timer.start(STUN_TIME)
	stunned = _stunned
	stun_change.emit(_stunned, manual)


func sync_dead(_dead: bool, opts: Dictionary = {}):
	RPC.call_rpc_clients(self, "sync_dead", [_dead, opts])

	self.dead = _dead
	self.stunned = false
	stun_change.emit(false, false)

	if _dead:
		self.modulate = Color(0.7, 0.7, 0.7, 1)
		emit_signal("death", opts)
		health_component.set_disabled(true)
		EventBus.character_died.emit(self, opts.reason)


func sync_charging_slingshot(
	charging: bool, released_slingshot: bool, released_slingshot_vector: Vector2 = Vector2.ZERO
):
	RPC.call_rpc_clients(
		self, "sync_charging_slingshot", [charging, released_slingshot, released_slingshot_vector]
	)
	charging_slingshot = charging

	if not charging:
		# fade out the sound
		create_tween().tween_property(charge_slingshot_sound, "volume_db", -85, 0.25)
		reset_slingshot_vector()

		if released_slingshot:
			last_slingshot_release_time = Time.get_ticks_msec()
			release_slingshot_sound.play()

			await Timeout.seconds(0.05)
			var swoosh_particles = SwooshParticlesScene.instantiate()
			swoosh_particles.rotation = -released_slingshot_vector.angle_to(Vector2.UP)
			swoosh_particles.position = body.global_position
			ArenaContext.particle_canvas.add_node(swoosh_particles)


func sync_start_joy_vibration(weak: float, strong: float, duration: float):
	RPC.call_rpc_clients(self, "sync_start_joy_vibration", [weak, strong, duration])

	input.start_joy_vibration(weak, strong, duration)


func reset_slingshot_vector():
	slingshot_vector = Vector2.ZERO
	slingshot_vector_history.fill(Vector2.ZERO)


func climbing():
	return hands.any(func(hand: Hand): return hand.climbing())


func flying():
	return not (body.on_ground or climbing())


func standing():
	return body.on_ground and not climbing()


func standing_on(node: Node2D):
	return body.ground_body == node


func recently_jumped():
	return jump_cooldown.time_left > 0


func has_body_attachments():
	return body_attachments.size() > 0


func grabbing_player(_player_index):
	return hands.any(func(hand): return hand.grabbing_player(_player_index))


func _on_stuck_change(stuck: bool):
	is_stuck = stuck

	sync_stunned(stuck, true)


func unequip_hat(force = Vector2.UP * 10000):
	if not hat_slot.has_hat_equipped():
		return

	var hat = hat_slot.unequip()
	# var hat = hat_slot.unequip(ArenaContext.arena)

	# TODO: Better collision exceptions needed.
	hat.add_collision_exception_with(self.body)

	hat.apply_impulse(force)
	hat.apply_torque(2000000)

	await hat_slot.hat_unequipped
	# await Timeout.seconds(1)

	# hat.remove_collision_exception_with(self.body)


func _on_stun_change(_stunned: bool, _silent: bool):
	if _stunned:
		feet.map(func(foot): foot.unstep())
		hands.map(func(hand): hand.release_grab())
		self.modulate = Color(0.7, 0.7, 0.7, 1)

		input.start_joy_vibration(0.5, 0.5, 0.1)

		if hat_slot.has_hat_equipped():
			unequip_hat()

	elif not dead:
		player_color = initial_player_color
		self.modulate = Color(1, 1, 1, 1)
		health_component.reset_health()


func _on_health_depleted():
	stun()


func _on_receive_damage(damage_entity: DamageEntity):
	var rumble_amount = Math.remap_clamped(damage_entity.damage, 0, 100, 0.1, 1.0)
	sync_start_joy_vibration(rumble_amount, rumble_amount, 0.1)

	# if damage_entity.damage_type == Damage.DamageType.SHARP:
	# 	die({"reason": DeathReason.SPIKES})


func _on_health_changed(_health: float, _old_health: float):
	if _health != _old_health:
		sync_health(_health)


func destroy():
	input.reset()
	Groups.remove_node_from_group(self, "characters")
	ArenaContext.particle_canvas.unregister_particle_system(body, "stun_swirl")
	for hand in hands:
		hand.release_grab(false, false)

	for rb in rigid_bodies:
		rb.release_all_grabs()

	call_deferred("queue_free")
