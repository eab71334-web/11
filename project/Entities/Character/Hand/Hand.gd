extends ExtendedRigidBody2D

class_name Hand

@export var hand_name = "LH"

@onready var punch_sound = $PunchSound
@onready var swoosh_sound = $SwooshSound

const ARM_WIDTH = 6

const HAND_SPEED = 8.5 * 10 ** 5
const STRETCH_DELAY = 0
const ARM_MAX_LENGTH = 250

const PUNCH_IMPULSE = 2 * 10 ** 3
const PUNCH_IMPULSE_VARIANCE = [0.5, 1.25]
const PUNCH_FULL_CHARGE_TIME = 1

const ACTION_THROW_IMPULSE = 2.5 * 10 ** 3
const THROW_FULL_CHARGE_TIME = .75

# When flying, prioritize grabs of climbable objects unless they are further
# away than this distance away from the second closest object. This also applies
# the other way around when not flying.
const CLIMBABLE_GRAB_PRIORITY_BUFFER = 15

const CHARGE_THROW_RELEASE_BUFFER = 0.25

signal punched(velocity: Vector2, power: float, by: Character)
signal grabbed
signal released

var SwooshParticlesScene: PackedScene = preload("res://Effects/Particles/SwooshParticles.tscn")

var player_index = -1

var movement_buffer: PackedVector2Array = []
var movement_buffer_index = 0

var grab_indicator: Node2D = null
var charge_fill: Polygon2D = null

var arm_fill: Line2D
var arm_outlines: Array[Outline] = []
var arm_pits: Array[Node2D] = []

var prev_velocities: Array[Vector2] = []

var grab_joint: PinJoint2D = null
var grab_body: Node2D = null
var grab_normal := Vector2.ZERO
var grab_cooldown := false
var regrabbing := false

var curl_joints: Array[PinJoint2D] = []
var curled := false
var grabbing := false

var stretch_time = -STRETCH_DELAY
var stretch_factor = 1

var last_punch_impulse = Vector2.ZERO
var last_punch_charge_rate := 0.0
var recently_thrown_object: Node2D = null

var time_since_last_punch = 99999
var punch_direction = Vector2(1, 0)
var punching := false
var can_apply_punch_impulse = false

var charging_punch := false
var charge_punch_rate := 0.0

var charging_throw := false
var charge_throw_object: RigidBody2D = null
var charge_throw_object_props_to_restore: Dictionary = {}
var charge_throw_rate = 0

var charge_slingshot_rate := false

var charge_start_time := -1
var charge_full_time := -1

var parent: Character = null
var input: PlayerInput = null

@onready var graphic_node: Node2D = $Graphics
@onready var impact_squash: ImpactSquash = $Graphics/ImpactSquash
@onready var hand_fill: Sprite2D = $Graphics/ImpactSquash/HandFill
@onready var grab_cast: ShapeCast2D = $GrabCast
@onready var punch_cast: ShapeCast2D = $PunchCast
@onready var grab_cooldown_timer: Timer = $GrabCooldownTimer

@onready var grab_indicator_spring: Spring = Spring.new(
	{add_to = self, start = 0., target = 0., stiffness = 130, damping = 12}
)
@onready var charge_fill_spring: Spring = Spring.new(
	{add_to = self, start = 0., target = 0., stiffness = 130, damping = 12}
)


# Called when the node enters the scene tree for the first time.
func _ready():
	super._ready()

	RPC.register_method(self, "sync_grabbing", RPC.RELIABLE)
	RPC.register_method(self, "sync_charging_throw", RPC.RELIABLE)
	RPC.register_method(self, "sync_charge_throw_object_props", RPC.RELIABLE)
	RPC.register_method(self, "play_swoosh_sound", RPC.RELIABLE)
	RPC.register_method(self, "play_punch_sound", RPC.RELIABLE)
	RPC.register_method(self, "start_charge", RPC.RELIABLE)
	RPC.register_method(self, "end_charge", RPC.RELIABLE)

	parent = get_parent()
	player_index = parent.player_index
	input = InputManager.get_player_input(player_index)

	parent.curl_change.connect(_on_curl_change)

	movement_buffer.resize(5)
	movement_buffer.fill(Vector2.ZERO)

	parent.death.connect(_on_death)


func _physics_process(delta):
	super._physics_process(delta)
	update_charge(delta)
	animate_grab()


func _local_physics_process(delta):
	super._local_physics_process(delta)

	update_grabbing()
	update_charging_throw()

	prev_velocities.append(self.linear_velocity)
	if prev_velocities.size() > 5:
		prev_velocities.remove_at(0)

	update_arm_colliders()

	if self.linear_velocity.length() > 2000:
		self.set_linear_velocity(self.linear_velocity.normalized() * 2000)

	if parent.dead or parent.stunned:
		return

	move(delta)
	attempt_grab(delta)
	update_punch_charge(delta)
	update_slingshot_charge(delta)

	var movement = get_movement()
	movement_buffer[movement_buffer_index % movement_buffer.size()] = get_movement()
	movement_buffer_index += 1

	if movement.length() >= 0.5:
		punch_direction = movement.normalized()

	if input.is_action_just_released(hand_name + "_GRAB"):
		release_grab(true)

	if self.position.distance_to(parent.body.position) > ARM_MAX_LENGTH:
		release_grab(false)

	if punching and punch_cast.is_colliding() and can_apply_punch_impulse:
		play_punch_sound()
		var collider = punch_cast.get_collider(0)
		if not collider or collider == recently_thrown_object:
			return

		if collider is ExtendedRigidBody2D:
			collider.emit_signal(
				"receive_punch",
				last_punch_impulse,
				last_punch_impulse.length() / PUNCH_IMPULSE,
				parent
			)

		if collider.has_method("apply_punch"):
			# Magic formula
			# https://graphtoy.com/?f1(x,t)=pow(max(0,%20(x/(1-0.2))-0.25),1/3)&v1=true&f2(x,t)=&v2=false&f3(x,t)=&v3=false&f4(x,t)=&v4=false&f5(x,t)=&v5=false&f6(x,t)=&v6=false&grid=1&coords=0.5,0.5,0.6666666666666666
			var power = (max(0, last_punch_charge_rate / (1.0 - 0.2) - 0.25)) ** (1.0 / 3.0)

			var rumble_amount = max(0.1, min(1.0, power))
			input.start_joy_vibration(rumble_amount, rumble_amount if power > 0.5 else 0.0, 0.1)

			collider.apply_punch(last_punch_impulse, max(0.1, power), self)
		else:
			collider.apply_impulse(last_punch_impulse * 20 / collider.mass)
		can_apply_punch_impulse = false

	time_since_last_punch += delta


func animate_grab():
	if grabbing or charge_full_time > -1:
		grab_indicator_spring.set_target(1.0 + max(0, (charge_throw_rate - 0.7) * 0.5))
	else:
		grab_indicator_spring.set_target(0)


func update_arm_colliders():
	var arm_vector = parent.get_arm_vector(hand_name)
	var arm_stretch = arm_vector.length() / parent.idle_arm_length
	var arm_segments = parent.arm_segments[0 if hand_name == "LH" else 1]
	for i in arm_segments.size() - 1:
		var segment = arm_segments[i]
		var collider = segment.get_child(0)
		collider.shape.height = max(1, arm_stretch * 1.5) * collider.get_meta("original_height")


func _process(_delta):
	super._process(_delta)
	update_graphics()


func generate_graphics():
	var hand_layer = (
		ZIndex.CHARACTER_LEFT_HAND if hand_name == "LH" else ZIndex.CHARACTER_RIGHT_HAND
	)

	grab_indicator = Node2D.new()
	ZIndex.set_layer(grab_indicator, ZIndex.CHARACTER_GRAB_INDICATOR)
	grab_indicator.scale = Vector2.ZERO

	var grab_indicator_fill = Polygon2D.new()
	grab_indicator_fill.polygon = Shapes.circle(15, 16)
	grab_indicator_fill.color = Color(1, 1, 1, 0.35)
	grab_indicator.add_child(grab_indicator_fill, true)

	charge_fill = Polygon2D.new()
	charge_fill.polygon = Shapes.circle(15, 16)
	charge_fill.color = Color.WHITE
	charge_fill.scale = Vector2.ZERO
	grab_indicator.add_child(charge_fill, true)

	var grab_outline = Line2D.new()
	grab_outline.points = grab_indicator_fill.polygon
	grab_outline.width = 2
	grab_outline.default_color = Color(0, 0, 0, 0.85)
	grab_indicator.add_child(grab_outline, true)

	graphic_node.add_child(grab_indicator, true)

	hand_fill.modulate = parent.initial_player_color
	ZIndex.set_layer(hand_fill, hand_layer, 1)

	var hand_outline = Outline.new(
		Shapes.circle(8, 12), {type = Outline.THIN, color = parent.initial_player_border_color}
	)
	ZIndex.set_layer(hand_outline, hand_layer)
	impact_squash.add_child(hand_outline, true)

	var occluder := ParticleOccluder.new(Shapes.circle(6, 12))
	impact_squash.add_child(occluder, true)

	self.remove_child(graphic_node)
	parent.add_child(graphic_node, true)

	var arm_pit = Polygon2D.new()
	arm_pit.polygon = Shapes.circle(2.5, 8)
	ZIndex.set_layer(
		arm_pit, ZIndex.CHARACTER_LEFT_ARM if hand_name == "LH" else ZIndex.CHARACTER_RIGHT_ARM
	)
	arm_pit.color = parent.initial_player_color
	arm_pit.position = Vector2(15 * (-1 if hand_name == "LH" else 1), 0)
	parent.body.add_child(arm_pit, true)
	arm_pits.append(arm_pit)

	arm_fill = Line2D.new()
	arm_fill.points = calculate_arm_points()
	arm_fill.default_color = parent.initial_player_color
	arm_fill.width = ARM_WIDTH - 3
	arm_fill.joint_mode = Line2D.LINE_JOINT_ROUND
	ZIndex.set_layer(arm_fill, hand_layer)

	var outline_points = calculate_arm_outline_points(arm_fill.points)
	for points in outline_points:
		var arm_outline = Outline.new(
			points, {type = Outline.THIN, color = parent.initial_player_border_color}
		)
		arm_outline.width_curve = Curve.new()
		arm_outline.width_curve.add_point(Vector2(0, 0.65))
		arm_outline.width_curve.add_point(Vector2(0.1, 1))
		arm_outline.width_curve.add_point(Vector2(1, 1))
		ZIndex.set_layer(
			arm_outline,
			ZIndex.CHARACTER_LEFT_ARM if hand_name == "LH" else ZIndex.CHARACTER_RIGHT_ARM
		)

		parent.add_child(arm_outline, true)
		arm_outlines.append(arm_outline)

	parent.add_child(arm_fill, true)


func update_graphics():
	graphic_node.position = self.global_position - parent.global_position
	grab_indicator.scale = Vector2.ONE * grab_indicator_spring.get_value()

	charge_fill.scale = Vector2.ONE * charge_fill_spring.get_value()

	arm_fill.points = calculate_arm_points()
	var arm_outline_points = calculate_arm_outline_points(arm_fill.points)
	for i in arm_outline_points.size():
		arm_outlines[i].points = arm_outline_points[i]


func update_punch_charge(delta: float):
	if charging_punch:
		charge_punch_rate = min(charge_punch_rate + delta / PUNCH_FULL_CHARGE_TIME, 1)


func update_charge(delta):
	var charge_fill_rate = 0.0
	if parent.charging_slingshot:
		charge_fill_spring.set_target(1.0)
	else:
		if charging_throw:
			charge_throw_rate = min(charge_throw_rate + delta / THROW_FULL_CHARGE_TIME, 1)
			charge_fill_rate = charge_throw_rate
		elif charge_full_time > -1:
			charge_fill_rate = clamp(
				(Time.get_ticks_msec() - charge_start_time) / float(charge_full_time),
				0.0,
				1.0,
			)

		charge_fill_spring.set_target(0.6 + charge_fill_rate * 0.4)


# TODO: Consolidate this logic with charge throws
func start_charge(full_charge_time_ms: int):
	RPC.call_rpc_clients(self, "start_charge", [full_charge_time_ms])
	charge_start_time = Time.get_ticks_msec()
	charge_full_time = full_charge_time_ms


func end_charge():
	RPC.call_rpc_clients(self, "end_charge")
	charge_full_time = -1


func update_slingshot_charge(delta):
	var did_stretch = false
	if parent.charging_slingshot:
		var opposite_hand = get_opposite_hand()
		var movement_magnitude = opposite_hand.get_movement().length()
		var arm_vector = parent.get_arm_vector(hand_name)
		var arm_stretch = arm_vector.length() / parent.idle_arm_length

		if arm_stretch > 0.85 and movement_magnitude > 0.9:
			stretch_time = min(1, stretch_time + delta)
			stretch_factor = 1 + ease_in_out_quint(max(0, stretch_time)) * 10
			did_stretch = true

	if not did_stretch:
		stretch_factor = max(1.0, stretch_factor - delta * 5)
		stretch_time = -STRETCH_DELAY

	parent.set_arm_softness(hand_name, parent.ARM_JOINT_SOFTNESS + 0.05 * (stretch_factor - 1))


func calculate_arm_points():
	var draw_nodes = parent.get_arm_draw_nodes(hand_name)
	# var points = draw_nodes.map(func(joint: Node2D): return joint.position - global_position)
	var draw_points = draw_nodes.map(
		func(joint: Node2D): return joint.global_position - parent.global_position
	)
	var points = PackedVector2Array()
	var arm_vector = parent.get_arm_vector(hand_name)
	var arm_stretch = arm_vector.length() / parent.idle_arm_length

	var direction = -1 if hand_name == "LH" else 1
	if not parent.dead:
		draw_points[0] = (
			parent.body.global_position
			- parent.global_position
			+ Vector2(15 * direction, 0).rotated(parent.body.global_rotation)
		)

	if arm_stretch < 1.25 or true:
		for i in range(11):
			var t = i / 10.0
			points.append(
				Shapes.quadratic_bezier(draw_points[0], draw_points[1], draw_points[2], t)
			)
	else:
		points.append(draw_points.front())
		points.append(draw_points.back())

	return points


func calculate_arm_outline_points(arm_points: PackedVector2Array):
	var outline_points = []
	for dir in [-1, 1]:
		var points = PackedVector2Array()
		for j in range(arm_points.size()):
			var point = arm_points[j]
			var normal = Vector2.ZERO
			if j < arm_points.size() - 1:
				normal = (arm_points[j + 1] - point).normalized().orthogonal()
			else:
				normal = (point - arm_points[j - 1]).normalized().orthogonal()

			points.append(point + normal * ARM_WIDTH / 2 * dir)

		outline_points.append(points)

	return outline_points


func move(delta):
	if climbing() or parent.curled:
		return

	var hand_force = get_movement() * HAND_SPEED * delta

	if grab_body != null and grab_body is ExtendedRigidBody2D:
		hand_force *= grab_body.get_grab_force_multiplier(parent)
		if charging_throw:
			hand_force *= 1.5

	if parent.climbing():
		hand_force *= 1.5

	self.apply_force(hand_force)

	# Apply opposite force to body while flying, to restrain air movement
	if parent.flying():
		parent.body.apply_force(Vector2(-hand_force.x * 0.65, 0))
	else:
		var opposite_hand = get_opposite_hand()
		var steady_aimable_attachments = parent.body_attachments.filter(
			func(attachment): return attachment.steady_aimable
		)
		if steady_aimable_attachments.size() and grab_body and opposite_hand.grab_body == grab_body:
			parent.body.apply_force(-hand_force)

	if not parent.climbing():
		if hand_force.y * Gravity.vector.y < 0:
			var multiplier = 1.15 if parent.flying() else 0.25
			parent.body.apply_force(Vector2(0, -hand_force.y * multiplier))
		else:
			parent.body.apply_force(Vector2(0, hand_force.y * 0.5))
	# elif parent.standing():
	# 	parent.body.apply_force(Vector2(-hand_force.x * 0.5, 0))
	# 	pass


func attempt_grab(_delta):
	if grabbing == false or parent.curled or grab_body or parent.stunned or grab_cooldown:
		return

	var grab_point = get_grabbing_point()

	if grab_point:
		grab_at(grab_point)


func handle_grab_body_destroyed():
	release_grab(false)


func grab_at(grab_point: Dictionary):
	var joint = PinJoint2D.new()
	ArenaContext.arena.add_child(joint, true)
	joint.global_position = grab_point.point

	set_temporary_global_position(joint.global_position)

	joint.node_a = self.get_path()
	joint.node_b = grab_point.collider.get_path()
	joint.softness = 0.0
	joint.bias = 0.25
	joint.visible = false

	grab_joint = joint
	grab_body = grab_point.collider
	grab_normal = grab_point.normal

	if grab_body is ExtendedRigidBody2D:
		grab_body.register_grab(parent, self)
		grab_body.connect("before_destroyed", handle_grab_body_destroyed)

	self.grabbed.emit()


func regrab_at_center():
	if get_opposite_hand().regrabbing:
		await Timeout.next_physics_frame()

	if not is_instance_valid(grab_joint):
		return

	regrabbing = true
	grab_joint.queue_free()
	await Timeout.next_physics_frame()

	if not is_instance_valid(grab_body):
		regrabbing = false
		return

	var center = grab_body.global_position
	if grab_body is ExtendedRigidBody2D and grab_body.grab_points:
		# Take one of the grab points, one that is steady if available
		center = (
			(
				grab_body.grab_points.get_steady_grab_points()
				+ grab_body.grab_points.get_all_grab_points()
			)
			. pop_front()
			. global_position
		)

	# Slightly offset position so that both hands don't grab at the exact same spot
	var point = center + (Vector2.RIGHT * 7.5 * (-1.0 if hand_name == "LH" else 1.0))
	var joint = PinJoint2D.new()
	ArenaContext.arena.add_child(joint, true)
	joint.global_position = point

	set_temporary_global_position(joint.global_position)

	joint.node_a = self.get_path()
	joint.node_b = grab_body.get_path()
	joint.softness = 0.0
	joint.bias = 0.25
	joint.visible = false

	grab_joint = joint
	regrabbing = false


func release_grab(allow_throw := false, cancel_opposite_charge := true):
	var released_grab_body = grab_body
	if is_instance_valid(grab_joint):
		if charging_throw:
			grab_joint.disable_collision = false
		grab_joint.queue_free()
		if charging_throw:
			parent.add_external_collision_exception_with(released_grab_body)

	grab_joint = null
	grab_body = null
	grab_normal = Vector2.ZERO

	if not released_grab_body:
		return

	parent.release_slingshot()

	if released_grab_body != null and released_grab_body is ExtendedRigidBody2D:
		released_grab_body.disconnect("before_destroyed", handle_grab_body_destroyed)
		released_grab_body.unregister_grab(parent, self, allow_throw)

	var opposite_hand = get_opposite_hand()
	self.released.emit()

	await Timeout.seconds(CHARGE_THROW_RELEASE_BUFFER)
	if charging_throw:
		reset_charge_throw()

	if opposite_hand.charging_throw and cancel_opposite_charge:
		opposite_hand.reset_charge_throw()


func charge_throw(attach_to_body := true):
	if charging_throw or not grab_body:
		return

	charge_throw_object = grab_body
	if charge_throw_object.z_index != ZIndex.layer(ZIndex.WEAPON):
		charge_throw_object_props_to_restore = {
			z_index = charge_throw_object.z_index,
		}
		sync_charge_throw_object_props(
			charge_throw_object.get_path(), {z_index = ZIndex.layer(ZIndex.WEAPON) - 1}
		)

	update_charging_throw()
	regrab_at_center()
	parent.add_external_collision_exception_with(grab_body)

	await Timeout.next_physics_frame()
	if attach_to_body:
		parent.attach_to_body(
			charge_throw_object,
			(charge_throw_object.global_position - parent.body.global_position).normalized() * 35,
			true
		)


func sync_charge_throw_object_props(path: NodePath, props: Dictionary):
	RPC.call_rpc_clients(self, "sync_charge_throw_object_props", [path, props])
	var object = get_node(path) if has_node(path) else null
	if not is_instance_valid(object):
		return

	for key in props.keys():
		object.set(key, props[key])


func reset_charge_throw():
	sync_charge_throw_object_props(
		charge_throw_object.get_path(), charge_throw_object_props_to_restore
	)
	parent.detach_from_body(charge_throw_object)
	if grab_body:
		parent.add_external_collision_exception_with(grab_body)
		Timeout.seconds(0.15).connect(
			parent.remove_external_collision_exception_with.bind(charge_throw_object)
		)
	charge_throw_object = null
	update_charging_throw()


func release_charge_throw(
	double_handed := false, impulse_override: Variant = null, follow_through := true
):
	var impulse = Vector2.ZERO
	if impulse_override == null:
		var direction := Vector2.ZERO
		var throw_multiplier = (1 + charge_throw_rate * 0.4) * (1.5 if double_handed else 1.0)
		if double_handed:
			direction = (
				(
					((self.global_position + get_opposite_hand().global_position) / 2)
					- parent.body.global_position
				)
				. normalized()
			)
		else:
			direction = (self.global_position - parent.body.global_position).normalized()

		impulse = direction * ACTION_THROW_IMPULSE * throw_multiplier
	else:
		impulse = impulse_override

	var thrown_object = charge_throw_object

	if impulse != Vector2.ZERO:
		if thrown_object.has_method("apply_action_throw"):
			thrown_object.apply_action_throw(impulse, self.parent)
		else:
			thrown_object.apply_impulse(impulse * 10 / thrown_object.mass)

		animate_throw(impulse, thrown_object)

	release_grab(false, false)
	reset_charge_throw()
	set_grab_cooldown(0.5)
	if follow_through:
		self.apply_impulse(impulse)
		if parent.flying():
			parent.body.apply_impulse(-impulse * 0.5)


func update_charging_throw():
	var charging_throw_updated = charge_throw_object != null
	if charging_throw != charging_throw_updated:
		sync_charging_throw(charging_throw_updated)


func sync_charging_throw(_charging_throw):
	RPC.call_rpc_clients(self, "sync_charging_throw", [_charging_throw])
	charging_throw = _charging_throw
	charge_throw_rate = 0.0


func animate_throw(impulse: Vector2, thrown_object: Node2D):
	Audio.play_fx(
		Audio.sfx.THROW_SWOOSH,
		{
			sync = true,
			global_position = self.global_position,
			volume_db = Math.remap_clamped(impulse.length() / ACTION_THROW_IMPULSE, 1, 2, -2.5, 5.5)
		}
	)

	await Timeout.seconds(0.05)
	if is_instance_valid(thrown_object):
		var swoosh_particles = SwooshParticlesScene.instantiate()
		swoosh_particles.rotation = -impulse.angle_to(Vector2.UP)
		swoosh_particles.position = thrown_object.global_position
		ArenaContext.particle_canvas.add_node(swoosh_particles)


func charge_punch():
	if charging_throw:
		return

	if not charging_punch:
		charging_punch = true
		charge_punch_rate = 0.0

	curl()


func has_punch_cooldown():
	return time_since_last_punch < .2


func release_punch():
	uncurl()

	var punch_strength = PUNCH_IMPULSE * (1 + charge_punch_rate)
	last_punch_charge_rate = charge_punch_rate

	reset_punch()

	punching = true
	can_apply_punch_impulse = true

	play_swoosh_sound()

	last_punch_impulse = punch_direction * punch_strength
	self.apply_impulse(last_punch_impulse)
	if parent.flying():
		parent.body.apply_impulse(-last_punch_impulse * 0.5)
	await Timeout.seconds(0.2)
	var opposite_hand = get_opposite_hand()

	punching = false
	if not opposite_hand.grabbing:
		opposite_hand.uncurl()
		opposite_hand.reset_punch()


func reset_punch():
	charging_punch = false
	time_since_last_punch = 0
	charge_punch_rate = 0.0


func play_swoosh_sound():
	RPC.call_rpc_clients(self, "play_swoosh_sound")
	swoosh_sound.play()


func play_punch_sound():
	RPC.call_rpc_clients(self, "play_punch_sound")
	punch_sound.play()


func update_grabbing():
	var grabbing_updated = (
		input.is_action_pressed(hand_name + "_GRAB")
		and not grab_cooldown
		and not parent.stunned
		and not curled
		and not parent.dead
	)
	if grabbing_updated != grabbing:
		sync_grabbing(grabbing_updated)


func sync_grabbing(_grabbing):
	RPC.call_rpc_clients(self, "sync_grabbing", [_grabbing])
	grabbing = _grabbing


func climbing():
	return ExtendedRigidBody2D.is_climbable(grab_body, parent)


func grabbing_player(_player_index: int):
	if not grab_body:
		return false
	var grab_body_parent = grab_body.get_parent()
	return grab_body_parent is Character and grab_body_parent.player_index == _player_index


func get_grabbing_point():
	if not grab_cast.is_colliding():
		return null

	var closest_result = null
	var closest_collider_distance = INF

	var prioritize_climbable = parent.flying()

	for i in grab_cast.get_collision_count():
		var collider = grab_cast.get_collider(i)
		if not is_instance_valid(collider):
			continue

		var point = grab_cast.get_collision_point(i)
		var dist = point.distance_to(self.global_position)

		if ExtendedRigidBody2D.is_climbable(collider, parent):
			if prioritize_climbable:
				dist -= CLIMBABLE_GRAB_PRIORITY_BUFFER
			else:
				dist += CLIMBABLE_GRAB_PRIORITY_BUFFER

		if dist >= closest_collider_distance:
			continue

		if collider.has_method("get_grab_point"):
			point = collider.get_grab_point(point, self)

		if point == null:
			continue

		var results = [
			(
				CollisionCheck
				. circle((point + self.global_position) / 2.0, 2, ["Player Hands Collidable"])
				. filter(func(res): return res.collider != collider)
			),
			CollisionCheck.circle(point, 2, ["Player Hands Collidable"]).filter(
				func(res): return res.collider != collider
			)
		]

		if results.any(func(res): return not res.is_empty()):
			continue

		closest_collider_distance = dist
		closest_result = {
			"point": point,
			"normal": grab_cast.get_collision_normal(i),
			"collider": collider,
		}

	return closest_result


func _on_curl_change(_curled):
	if _curled:
		release_grab(false)
		call_deferred("curl")
	else:
		uncurl()


func curl():
	curled = true
	var direction = -1 if hand_name == "LH" else 1

	var curl_point = (
		parent.body.global_position
		+ Vector2(10 * direction, 2).rotated(parent.body.global_rotation)
	)
	for type in ["hand", "arm"]:
		var joint = PinJoint2D.new()
		ArenaContext.arena.add_child(joint, true)

		if type == "hand":
			joint.global_position = curl_point
			set_temporary_global_position(joint.global_position)
			joint.node_a = self.get_path()
		else:
			joint.global_position = curl_point + Vector2(0, 15).rotated(parent.body.global_rotation)
			var arm_segment = parent.arm_segments[0 if hand_name == "LH" else 1][2]
			arm_segment.set_temporary_global_position(joint.global_position)
			joint.node_a = arm_segment.get_path()

		joint.node_b = parent.body.get_path()
		joint.softness = 0.75
		joint.bias = 0.35
		joint.visible = false

		curl_joints.append(joint)


func uncurl():
	curled = false
	for joint in curl_joints:
		joint.queue_free()

	curl_joints = []


func set_grab_cooldown(time: float):
	grab_cooldown = true
	grab_cooldown_timer.start(time)


func _on_grab_cooldown_timeout():
	grab_cooldown = false


func get_movement(use_opposite_if_zero = true):
	if input.is_keyboard_mouse():
		return input.get_mouse_vector()

	var opposite_hand = get_opposite_hand()
	var movement = input.get_vector("%s_%s" % [hand_name, "MOVE"])

	if movement == Vector2.ZERO and use_opposite_if_zero and hand_name == "RH":
		return opposite_hand.get_movement(false)

	return movement


func get_opposite_hand():
	return parent.get_hand("LH" if hand_name == "RH" else "RH")


func _on_death(_params):
	for arm_pit in arm_pits:
		arm_pit.visible = false


func ease_in_out_quint(t):
	if t < 0.5:
		return 16 * t * t * t * t * t
	else:
		return 1 - ((-2 * t + 2) ** 5) / 2
