@icon("res://Entities/Rope/Sprites/RopeIcon.svg")
# @tool

extends ExtendedNode2D
class_name Rope

const FILL_COLOR = Color(0.975, 0.48, 0.57, 1)

@export var segment_count = 5
@export var segment_mass = 10.0
@export var joint_softness = 0.01
@export var start_node: NodePath
@export var end_node: NodePath
@export var add_screws := true
@export var width = 12
@export var climbable := true
@export var slingshottable := true

@export var end_node_static = false

@export_flags_2d_physics var collision_layer = 2
@export_flags_2d_physics var collision_mask = 0

signal rope_grabbed(node, character, hand)
signal rope_released(node, character, hand)
signal rope_end_detached(node, end: End)

var segments: Array[RigidBody2D] = []
var joints: Array[PinJoint2D] = []
var rope_length := 0.0

var fill: Line2D = null
var outline: Outline = null

var screw_texture = preload("res://Entities/Rope/Sprites/Screw.png")
var screw_normal_texture = preload("res://Entities/Rope/Sprites/ScrewNormal.png")

var screws: Array[Dictionary] = []

var diffuse_texture = preload("res://Entities/Rope/Sprites/Rope.png")
var normal_texture = preload("res://Entities/Rope/Sprites/RopeNormal.png")
var flipped_normal_texture = preload("res://Entities/Rope/Sprites/RopeNormalFlipped.png")
var toon_light_shader = preload("res://Effects/Lights/Shaders/ToonLight.gdshader")

var start_marker
var end_marker


# Called when the node enters the scene tree for the first time.
func _ready():
	ZIndex.set_layer(self, ZIndex.ROPE)

	if not is_instance_valid(health_component):
		push_warning(
			"You should be using Rope.tscn, not the script directly. Adding the missing health component automatically."
		)
		health_component = HealthComponent.new()
		health_component.infinite_health = true
		add_child(health_component, true)

	assert(
		is_instance_valid(health_component),
		"Rope requires a HealthComponent. This probably means you're not using Rope.tscn here."
	)

	health_component.receive_damage.connect(_on_receive_damage)

	if not Engine.is_editor_hint() and is_correctly_configured():
		setup()


func _process(_delta):
	if segments.size():
		queue_redraw()
		update_brush_line()
		position_screws()


func _get_configuration_warnings():
	var warnings = []
	if not is_correctly_configured():
		warnings.append("Rope needs two children of type Marker2D to specify start and end points.")
	return warnings


func setup():
	var children = get_children()

	var filtered_children = children.filter(func(child): return child is Marker2D)

	start_marker = filtered_children[0]
	end_marker = filtered_children[1]

	setup_cap_nodes(start_marker, end_marker)
	setup_bodies_and_joints(start_marker, end_marker)
	setup_fill_and_outline()
	setup_screws()


func setup_cap_nodes(start_marker: Marker2D, end_marker: Marker2D):
	if start_node.is_empty():
		var anchor = StaticBody2D.new()
		anchor.position = start_marker.position
		anchor.set_collision_layer_value(1, false)
		anchor.set_collision_mask_value(1, false)
		CollisionLayers.set_layer_value(anchor, "Explodable", true)
		var collider = CollisionShape2D.new()
		collider.shape = CircleShape2D.new()
		collider.shape.radius = 2
		anchor.add_child(collider, true)
		add_child(anchor, true)
		start_node = anchor.get_path()

	if end_node_static and end_node.is_empty():
		var anchor = StaticBody2D.new()
		anchor.position = end_marker.position
		anchor.set_collision_layer_value(1, false)
		anchor.set_collision_mask_value(1, false)
		var collider = CollisionShape2D.new()
		collider.shape = CircleShape2D.new()
		collider.shape.radius = 2
		anchor.add_child(collider, true)
		add_child(anchor, true)
		CollisionLayers.set_layer_value(anchor, "Explodable", true)
		end_node = anchor.get_path()


func setup_bodies_and_joints(start_marker: Marker2D, end_marker: Marker2D):
	var rope_vector = end_marker.position - start_marker.position
	rope_length = rope_vector.length()
	var segment_vector = rope_vector / segment_count
	var segment_angle = -(rope_vector.angle_to(Vector2(1, 0)) + PI / 2)

	for i in segment_count:
		var segment := ExtendedRigidBody2D.new()

		segment.set_climbable(climbable)
		segment.set_slingshottable(slingshottable)
		segment.position = start_marker.position + i * segment_vector + segment_vector / 2
		segment.mass = segment_mass
		segment.node_owner = self
		# segment.set_collision_layer_value(1, false)
		# segment.set_collision_mask_value(1, false)
		segment.collision_layer = collision_layer
		segment.collision_mask = collision_mask
		# segment.gravity_scale = 0

		var collider = CollisionShape2D.new()
		collider.rotation = segment_angle
		collider.shape = CapsuleShape2D.new()
		collider.shape.radius = 2
		collider.shape.height = segment_vector.length() + 4

		segment.add_child(collider, true)
		segments.append(segment)
		segment.name = "segment_" + str(i)

		segment.grab.connect(_on_grab)
		segment.grab_release.connect(_on_grab_release)

		add_child(segment, true)

		if i > 0:
			var last_segment = segments[i - 1]
			var joint := PinJoint2D.new()
			joint.position = -segment_vector / 2
			joint.node_a = last_segment.get_path()
			joint.node_b = segment.get_path()
			joint.softness = joint_softness
			joint.visible = false
			segment.add_child(joint, true)
			joints.append(joint)

	for i in range(2):
		var connected_node_path = start_node if i == 0 else end_node
		var segment = segments[0 if i == 0 else segment_count - 1]
		var joint = PinJoint2D.new()
		joint.position = segment_vector / 2 * (-1 if i == 0 else 1)
		var connected_node = (
			null if connected_node_path.is_empty() else get_node(connected_node_path)
		)
		joint.node_a = NodePath() if connected_node == null else connected_node.get_path()
		joint.node_b = segment.get_path()
		joint.softness = 0
		joint.bias = 1
		if i == 0:
			joints.insert(0, joint)
		else:
			joints.append(joint)

		segment.add_child(joint, true)


func setup_fill_and_outline():
	fill = Line2D.new()
	fill.points = _calculate_fill_points()
	fill.width = width - 3
	fill.joint_mode = Line2D.LINE_JOINT_ROUND
	fill.end_cap_mode = Line2D.LINE_CAP_ROUND
	fill.begin_cap_mode = Line2D.LINE_CAP_ROUND
	fill.texture_mode = Line2D.LINE_TEXTURE_TILE

	var texture := CanvasTexture.new()
	texture.diffuse_texture = diffuse_texture
	texture.normal_texture = (
		normal_texture if fill.points[0].y >= fill.points[-1].y else flipped_normal_texture
	)
	texture.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	fill.texture = texture
	LightLayers.set_layer_values(fill, ["Global Light", "Effect Light"], true)

	var shader_material = ShaderMaterial.new()
	shader_material.shader = toon_light_shader
	shader_material.set_shader_parameter("lightIntensity", 2.0)
	shader_material.set_shader_parameter("lightOpacity", 0.5)
	fill.material = shader_material

	outline = Outline.new(_calculate_outline_points(fill.points))
	add_child(outline, true)
	add_child(fill, true)
	fill.set_meta("dynamic_shadow", true)
	fill.set_meta("shadow_width", fill.width + 4)
	ArenaContext.background_shadow_canvas.add_shadow_node(fill)


func setup_screws():
	if not add_screws:
		return
	for opts in [[start_node, joints[0]], [end_node, joints[-1]]]:
		var node_path = opts[0]
		var joint = opts[1]
		if node_path.is_empty():
			continue

		var sprite = Sprite2D.new()
		sprite.scale = Vector2.ONE / 2

		var texture := CanvasTexture.new()
		texture.diffuse_texture = screw_texture
		texture.normal_texture = screw_normal_texture

		var shader_material = ShaderMaterial.new()
		shader_material.shader = toon_light_shader

		sprite.texture = texture
		LightLayers.set_layer_values(sprite, ["Global Light", "Effect Light"], true)
		sprite.material = shader_material

		screws.append({sprite = sprite, joint = joint})
		add_child(sprite, true)
		sprite.material.set_shader_parameter("lightIntensity", 1.15)
		sprite.material.set_shader_parameter("lightOpacity", 0.5)
		ArenaContext.background_shadow_canvas.add_shadow_node(sprite)


func position_screws():
	for screw in screws:
		screw.sprite.position = screw.joint.global_position - global_position


func is_correctly_configured():
	var children = get_children().filter(func(child): return child is Marker2D)

	if children.size() != 2:
		return false

	return true


func set_joint_softness(softness: float):
	if softness != joint_softness:
		joint_softness = softness
		for i in range(1, joints.size() - 1):
			joints[i].softness = softness


func set_segment_mass(mass: float):
	for segment in segments:
		segment.mass = mass


func get_stretch_ratio():
	return (joints.back().global_position - joints.front().global_position).length() / rope_length


func update_brush_line():
	fill.points = _calculate_fill_points()
	outline.points = _calculate_outline_points(fill.points)
	outline.trim_cap_overflow()


func wiggle(impulse := Vector2.RIGHT * 300):
	segments[-1].apply_impulse(impulse)


func _calculate_fill_points():
	var points = joints.map(func(joint): return joint.global_position - global_position)
	var smooth_points := Shapes.catmull_rom_spline(points)
	smooth_points.append(points[-1])
	smooth_points *= Transform2D.IDENTITY.rotated(global_rotation)
	return smooth_points


func _calculate_outline_points(fill_points: PackedVector2Array):
	var outline_points = []
	for dir in [1, -1]:
		var traced_points = fill_points
		if dir == -1:
			traced_points = fill_points.duplicate()
			traced_points.reverse()

		for i in traced_points.size():
			var point = traced_points[i]
			var normal = Vector2.ZERO
			if i < traced_points.size() - 1:
				normal = (traced_points[i + 1] - point).normalized().orthogonal()
			else:
				normal = (point - traced_points[i - 1]).normalized().orthogonal()

			outline_points.append(point + normal * width / 2)

		var center = traced_points[-1]
		var radius = width / 2.0
		var angle = -(outline_points[-1] - center).angle_to(Vector2.RIGHT)
		var circle = Shapes.translate(Shapes.partial_circle(radius, angle, angle + PI, 8), center)
		outline_points.append_array(circle.slice(1, circle.size() - 1))

	outline_points.append(outline_points[0])
	return outline_points


func _on_grab(character, hand):
	rope_grabbed.emit(self, character, hand)


func _on_grab_release(character, hand):
	rope_released.emit(self, character, hand)


enum End { START, END, BOTH, NEITHER }


func detach_ends(end: End):
	var detached = false

	if (end == End.START or end == End.BOTH) and not joints[0].node_a.is_empty():
		joints[0].node_a = ""
		detached = true

	if (end == End.END or end == End.BOTH) and not joints[-1].node_a.is_empty():
		joints[-1].node_a = ""
		detached = true

	if detached:
		Audio.play_fx(Audio.sfx.BOOP, {global_position = global_position, sync = true})
		rope_end_detached.emit(self, end)

	if joints[0].node_a.is_empty() and joints[-1].node_a.is_empty():
		make_ungrabbable()
		await Timeout.next_physics_frame()
		release_all_grabs()


func release_all_grabs():
	for segment in segments:
		segment.release_all_grabs()


func make_ungrabbable():
	for segment in segments:
		CollisionLayers.set_layer_value(segment, "Grabbable", false)


func get_segment_joint_end_status(segment: Node2D) -> End:
	if segment == segments[0]:
		return End.START

	if segment == segments[-1]:
		return End.END

	return End.NEITHER


func detach_if_first_or_last(segment: Node2D):
	var end = get_segment_joint_end_status(segment)
	if end == End.START or end == End.END:
		detach_ends(end)


func detach_end_by_node(node: Node2D):
	for i in range(joints.size()):
		if joints[i].node_a == node.get_path():
			joints[i].node_a = ""
			return


func held_by_anyone():
	return segments.any(func(segment): return segment.held_by_anyone())


func get_holding_characters():
	var characters = []
	for segment in segments:
		var holding_segment = segment.get_holding_characters()
		for character in holding_segment:
			if characters.find(character) == -1:
				characters.append(character)

	return characters


func held_by(player_index, hand_name):
	var hold_count = 0
	for segment in segments:
		if hand_name == "BOTH":
			if segment.held_by(player_index, "BOTH"):
				return true
			if segment.held_by(player_index, "EITHER"):
				hold_count += 1
		else:
			if segment.held_by(player_index, hand_name):
				return true

	if hold_count == 2 and hand_name == "BOTH":
		return true

	return false


func _on_receive_damage(damage: DamageEntity):
	if damage.damage_type == Damage.DamageType.EXPLOSION:
		detach_if_first_or_last(damage.target)
