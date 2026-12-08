extends ExtendedNode2D

class_name PlatformBase

@export var rigid_body: ExtendedRigidBody2D
@export var speed = 0
@export var softness = 0.2
@export var manual_setup = false
@export var stretch_movement = false

@onready var collision_shape_canvas: CollisionShapeCanvas = $CollisionShapeCanvas
@onready var animatable_body: AnimatableBody2D = $CollisionShapeCanvas/AnimatableBody2D
@onready var pinjoint: PinJoint2D = $CollisionShapeCanvas/AnimatableBody2D/PinJoint2D

# The distance between the animatable body and the rigid body
# will vary based on the weight, this tries to find the default hanging distance
var stretch_buffer = []
var stretch_buffer_index = 0
var stretch_buffer_average = 0

var has_found_default_stretch = false

const STRETCH_BUFFER_SIZE = 20
const STRETCH_THRESHOLD_DISTANCE = 50


# Called when the node enters the scene tree for the first time.
func _ready():
	stretch_buffer.resize(STRETCH_BUFFER_SIZE)
	stretch_buffer.fill(0)

	if not rigid_body:
		var children = get_children().filter(func(c): return c is ExtendedRigidBody2D)

		assert(children.size() > 0, "No ExtendedRigidBody2D found in children of " + str(self))

		rigid_body = children[0]

	rigid_body.reparent(collision_shape_canvas)

	pinjoint.node_a = animatable_body.get_path()
	pinjoint.node_b = rigid_body.get_path()
	pinjoint.softness = softness

	rigid_body.angular_damp = 20
	rigid_body.rotation = 0
	rigid_body.mass = 20

	rigid_body.node_owner = self

	if not manual_setup:
		await EventBus.arena_ready
		collision_shape_canvas.setup(ArenaContext.arena.active_palette)


func reset_buffer():
	stretch_buffer.fill(0)
	stretch_buffer_average = 0
	has_found_default_stretch = false


func change_speed(new_speed):
	var tween = create_tween().tween_property(self, "speed", new_speed, 1.5)
	await tween.finished

	reset_buffer()


# Allow the animatable body to move if the pinjoint is stretched, for a small delighful effect
func get_stretch_velocity():
	if not is_instance_valid(rigid_body) or not is_instance_valid(animatable_body):
		return Vector2.ZERO

	var stretch_velocity = Vector2(0, 0)
	var rb_from_pinjoint = animatable_body.global_position - rigid_body.global_position
	var magnitude = rb_from_pinjoint.length()

	if (
		has_found_default_stretch
		and magnitude > STRETCH_THRESHOLD_DISTANCE + stretch_buffer_average * 1.5
	):
		var direction = rb_from_pinjoint.normalized()
		var stretch_thing = -direction * magnitude / 3 * 10 * Vector2(2, 1)

		stretch_velocity = stretch_thing

	elif not has_found_default_stretch:
		var new_val = magnitude
		var size = stretch_buffer.size()
		stretch_buffer[stretch_buffer_index] = new_val
		stretch_buffer_index = (stretch_buffer_index + 1) % size
		stretch_buffer_average = (size * stretch_buffer_average + new_val) / (size + 1)

		if (
			Math.is_number_within_threshold(new_val, stretch_buffer_average, .5)
			and stretch_buffer[-1] != 0
		):
			has_found_default_stretch = true

	return stretch_velocity


func _local_physics_process(delta):
	var animatable_body_velocity = Vector2(0, -speed)

	if stretch_movement:
		animatable_body_velocity += get_stretch_velocity()

	animatable_body.global_position += animatable_body_velocity * delta


func destroy():
	var polygon = rigid_body.get_children().filter(func(c): return c is Polygon2D)[0]
	ArenaContext.background_shadow_canvas.remove_shadow_node(polygon)
	queue_free()
