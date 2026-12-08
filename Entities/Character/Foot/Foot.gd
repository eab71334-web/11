extends ExtendedRigidBody2D

class_name Foot

const FOOT_CAST_LENGTH = 200
const LEG_WIDTH = 5

@export var foot_name = "LF"

var parent: Character = null
var curl_joint: PinJoint2D = null
var step_joint: PinJoint2D = null
var step_body: Node2D = null
var step_normal = null

var graphic_node: Node2D
var leg_fill: Line2D
var leg_outlines: Array[Line2D] = []
var foot_rotation_spring: Spring

var footstep_sound: AudioStreamPlayer2D


func _ready():
	super._ready()

	RPC.register_method(self, "play_footstep_sound", RPC.RELIABLE)

	foot_rotation_spring = Spring.new({add_to = self, start = 0., target = 0., synced = true})
	parent = get_parent()
	if not parent is Character:
		print("foot must be a child of a Character")
		return

	footstep_sound = parent.get_node("%FootstepSound")

	parent.curl_change.connect(_on_curl_change)


func _physics_process(delta):
	super._physics_process(delta)
	update_step()


func _process(_delta):
	super._process(_delta)
	update_graphics()


func generate_graphics():
	var foot_layer = (
		ZIndex.CHARACTER_LEFT_FOOT if foot_name == "LF" else ZIndex.CHARACTER_RIGHT_FOOT
	)
	graphic_node = Node2D.new()

	var foot_fill = Polygon2D.new()
	foot_fill.polygon = Shapes.rounded_rectangle(10, 6, 3)
	foot_fill.color = parent.initial_player_color
	foot_fill.position = Vector2(2.5, 0) * (1 if foot_name == "RF" else -1)
	ZIndex.set_layer(foot_fill, foot_layer)
	graphic_node.add_child(foot_fill, true)

	var foot_outline = Outline.new(
		foot_fill.polygon,
		{type = Outline.THIN, closed = false, color = parent.initial_player_border_color}
	)
	foot_outline.position = foot_fill.position
	ZIndex.set_layer(foot_outline, foot_layer)
	foot_outline.joint_mode = Line2D.LINE_JOINT_SHARP
	graphic_node.add_child(foot_outline, true)

	add_child(graphic_node, true)

	leg_fill = Line2D.new()
	leg_fill.points = calculate_leg_points()
	leg_fill.default_color = parent.initial_player_color
	leg_fill.width = LEG_WIDTH - 3
	leg_fill.joint_mode = Line2D.LINE_JOINT_ROUND
	ZIndex.set_layer(leg_fill, foot_layer)

	var outline_points = calculate_leg_outline_points(leg_fill.points)
	for points in outline_points:
		var leg_outline = Outline.new(
			points,
			{type = Outline.THIN, closed = false, color = parent.initial_player_border_color}
		)
		leg_outline.width_curve = Curve.new()
		leg_outline.width_curve.add_point(Vector2(0, 0.65))
		leg_outline.width_curve.add_point(Vector2(0.1, 1))
		leg_outline.width_curve.add_point(Vector2(1.0, 1))
		ZIndex.set_layer(
			leg_outline,
			ZIndex.CHARACTER_LEFT_LEG if foot_name == "LF" else ZIndex.CHARACTER_RIGHT_LEG
		)

		parent.add_child(leg_outline, true)
		leg_outlines.append(leg_outline)

	parent.add_child(leg_fill, true)


func update_graphics():
	leg_fill.points = calculate_leg_points()
	var leg_outline_points = calculate_leg_outline_points(leg_fill.points)
	graphic_node.rotation = foot_rotation_spring.get_value()

	for i in leg_outline_points.size():
		leg_outlines[i].points = leg_outline_points[i]


func calculate_leg_points():
	var draw_nodes = parent.get_leg_draw_nodes(foot_name)
	var draw_points = draw_nodes.map(
		func(joint: Node2D): return joint.global_position - parent.global_position
	)

	var points = PackedVector2Array()
	for i in range(11):
		var t = i / 10.0
		points.append(Shapes.quadratic_bezier(draw_points[0], draw_points[1], draw_points[2], t))

	return points


func calculate_leg_outline_points(leg_points: PackedVector2Array):
	var outline_points = []
	var traced_points = leg_points.duplicate()

	for dir in [-1, 1]:
		var points = PackedVector2Array()
		for i in range(traced_points.size()):
			var point = traced_points[i]
			var normal = Vector2.ZERO
			if i < traced_points.size() - 1:
				normal = (traced_points[i + 1] - point).normalized().orthogonal()
			else:
				normal = (point - traced_points[i - 1]).normalized().orthogonal()

			points.append(point + normal * LEG_WIDTH / 2 * dir)

		outline_points.append(points)

	return outline_points


func _on_curl_change(curled):
	if curled:
		call_deferred("curl")
	else:
		uncurl()


func curl():
	unstep()
	var direction = -1 if foot_name == "LF" else 1
	var curl_point = (
		parent.body.global_position
		+ Vector2(5 * direction, 15).rotated(parent.body.global_rotation)
	)
	var joint = PinJoint2D.new()
	ArenaContext.arena.add_child(joint, true)
	joint.global_position = curl_point

	set_temporary_global_position(curl_point)

	joint.node_a = self.get_path()
	joint.node_b = parent.body.get_path()
	joint.softness = 0.0

	curl_joint = joint


func uncurl():
	curl_joint.queue_free()
	curl_joint = null


func update_step():
	if parent.dead or parent.curled or step_joint == null:
		return

	for hand in parent.hands:
		if (
			hand.grab_body != null
			and hand.grab_body == step_body
			and not ExtendedRigidBody2D.is_climbable(step_body, parent)
		):
			unstep()
			return

	var dist = global_position.distance_to(parent.body.global_position)
	var y_dist = abs(global_position.y - parent.body.global_position.y)
	if dist > 100 or y_dist > 50:
		unstep()


func step(pos: Vector2, body: Node2D, normal: Vector2):
	var joint = PinJoint2D.new()
	ArenaContext.arena.add_child(joint, true)
	joint.global_position = pos

	if (self.global_position - pos).length() >= 40:
		play_footstep_sound()

	set_temporary_global_position(joint.global_position)

	joint.node_a = self.get_path()
	joint.node_b = body.get_path()
	joint.softness = 4.0
	joint.bias = 0.2
	joint.visible = false

	step_joint = joint
	step_body = body
	step_normal = normal
	foot_rotation_spring.set_target(step_normal.angle_to(Vector2.UP) * -1)


func play_footstep_sound():
	RPC.call_rpc_clients(self, "play_footstep_sound")
	footstep_sound.play()


func unstep():
	if step_joint:
		step_joint.queue_free()
		step_joint = null
	step_body = null
	step_normal = null
	foot_rotation_spring.set_target(0.0)
