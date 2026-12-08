extends Node2D
class_name Lever

@onready var shaft: RigidBody2D = $Shaft
@onready var handle: ExtendedRigidBody2D = $Handle
@onready var handle_anchor: StaticBody2D = $HandleAnchor
@onready var switch_cooldown: Timer = $SwitchCooldown
@onready var pull_walls: RigidBody2D = $PullWalls
@onready var lever_base_sprite: Sprite2D = $LeverBaseSprite

@export var attach_to: NodePath

# var base_texture = preload("res://Entities/Lever/Sprites/LeverBase.png")
var shaft_length := 0.

const BASE_RADIUS = 18

var base: PhysicsBody2D = null
var lock_joint = null
var switch_position = -1

signal switch(position: int)


# Called when the node enters the scene tree for the first time.
func _ready():
	ZIndex.set_layer(self, ZIndex.OBJECT)
	generate_base()
	generate_background_shadow_nodes()
	shaft_length = (handle.position - base.position).length()
	lock_in_position()


func _physics_process(_delta):
	var angle = switch_position * PI / 4
	handle_anchor.position = base.position + Vector2.UP.rotated(angle) * shaft_length

	var lever_angle = handle.position.angle_to(Vector2.DOWN)
	if lock_joint:
		if (
			switch_cooldown.time_left == 0
			and sign(lever_angle) != switch_position
			and handle.held_by_anyone()
		):
			switch_position *= -1
			switch_cooldown.start()
			lock_in_position()
			emit_signal("switch", switch_position)

		lock_joint.softness = 1.75 if switch_cooldown.time_left == 0 else 0.75


func generate_base():
	if attach_to.is_empty():
		base = StaticBody2D.new()
	else:
		base = RigidBody2D.new()

	base.set_meta("body_color", Color.html("#a68f7b"))

	add_child(base, true)

	if not attach_to.is_empty():
		for dir in [-1, 1]:
			var joint = PinJoint2D.new()
			joint.node_a = base.get_path()
			joint.node_b = get_node(attach_to).get_path()
			joint.position = Vector2(dir * 24, 0)
			joint.softness = 0.0
			base.add_child(joint, true)

	CollisionLayers.set_layer_values(
		base,
		[
			"Collidable",
			"Steppable",
			"Player Body Collidable",
			"Player Hands Collidable",
			"Player Limbs Collidable"
		],
		true
	)
	CollisionLayers.set_mask_values(
		base, ["Collidable", "Steppable", "Player Body", "Player Hands", "Player Limbs"], true
	)

	var base_shape = Shapes.scale(Shapes.partial_circle(BASE_RADIUS, -PI, 0), Vector2(1.5, 1))
	base_shape.append(base_shape[-1] + Vector2(0, 8))
	base_shape.append(base_shape[0] + Vector2(0, 8))

	var collision_polygon = CollisionPolygon2D.new()
	collision_polygon.polygon = base_shape

	var occluder := ParticleOccluder.new(base_shape)

	var polygon = Polygon2D.new()
	polygon.polygon = base_shape
	polygon.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
	ArenaContext.background_shadow_canvas.add_shadow_node(polygon)

	remove_child(lever_base_sprite)
	base.add_child(lever_base_sprite, true)
	base.add_child(polygon, true)
	base.add_child(collision_polygon, true)
	base.add_child(occluder, true)

	shaft.get_node("PinJoint2D").node_b = base.get_path()
	pull_walls.get_node("LeftJoint").node_b = base.get_path()
	pull_walls.get_node("RightJoint").node_b = base.get_path()


func generate_background_shadow_nodes():
	var handle_shadow = Polygon2D.new()
	handle_shadow.polygon = Shapes.circle(12)
	handle_shadow.visible = false
	handle.add_child(handle_shadow, true)
	ArenaContext.background_shadow_canvas.add_shadow_node(handle_shadow)

	var shaft_shadow = Polygon2D.new()
	shaft_shadow.polygon = Shapes.translate(Shapes.rectangle(10, 70), Vector2(0, -40))
	shaft_shadow.visible = false
	shaft.add_child(shaft_shadow, true)
	ArenaContext.background_shadow_canvas.add_shadow_node(shaft_shadow)


func lock_in_position():
	if lock_joint != null:
		lock_joint.queue_free()

	var angle = switch_position * PI / 4
	handle_anchor.position = handle.position

	lock_joint = PinJoint2D.new()
	lock_joint.node_a = handle.get_path()
	lock_joint.node_b = handle_anchor.get_path()

	handle_anchor.add_child(lock_joint, true)
	handle_anchor.set_deferred("position", base.position + Vector2.UP.rotated(angle) * shaft_length)
