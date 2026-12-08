extends Node2D

class_name BackgroundShadowCanvas

@onready var subview = $SubViewport
@onready var node_container = $SubViewport/NodeContainer
@onready var texture = $TextureRect

var shadow_nodes: Array[Dictionary] = []


func _ready():
	ArenaContext.background_shadow_canvas = self


func setup(pos, size):
	ZIndex.set_layer(self, ZIndex.BACKGROUND_SHADOW)
	texture.self_modulate = self.self_modulate
	self.global_position = pos
	subview.size = size

	update_shadow_nodes()


func _process(_delta):
	update_shadow_nodes()
	var shadow_offset = Gravity.get_animated_vector().rotated(-PI / 4) * 15
	node_container.position = -global_position + shadow_offset


func generate_shadow_node(node):
	var shadow = null
	if node is Polygon2D:
		shadow = Polygon2D.new()
		shadow.polygon = node.polygon
		shadow.color = Color.BLACK
	elif node is Line2D:
		shadow = Line2D.new()
		shadow.points = node.points
		shadow.default_color = Color.BLACK
		shadow.width = node.get_meta("shadow_width", node.width)
		shadow.begin_cap_mode = node.begin_cap_mode
		shadow.end_cap_mode = node.end_cap_mode
	elif node is Node2D:
		shadow = node.duplicate()
		shadow.visible = true
		shadow.modulate = Color.BLACK

	if shadow:
		shadow_nodes.append({source = node, shadow = shadow})

	shadow.visible = false

	node_container.add_child(shadow, true)
	await Timeout.next_physics_frame()
	shadow.visible = true


func update_shadow_nodes():
	for node in shadow_nodes:
		if node.source == null:
			continue

		node.shadow.position = node.source.global_position
		node.shadow.rotation = node.source.global_rotation
		node.shadow.scale = node.source.global_scale
		# node.shadow.visible = node.source.visible
		if node.source.get_meta("dynamic_shadow", false):
			update_dynamic_shadow(node.shadow, node.source)


func update_dynamic_shadow(shadow: Variant, source: Variant):
	if source is Polygon2D:
		shadow.polygon = source.polygon
	elif source is Line2D:
		shadow.points = source.points
		shadow.default_color = Color(0, 0, 0, source.get_meta("shadow_opacity", 1.0))


func add_shadow_node(node, dynamic = false):
	if not Settings.user_prefs.enable_shadows:
		return

	if dynamic:
		node.set_meta("dynamic_shadow", true)

	generate_shadow_node(node)


func remove_shadow_node(node):
	var node_to_remove = shadow_nodes.filter(func(n): return n.source == node).pop_front()
	if node_to_remove:
		node_container.remove_child(node_to_remove.shadow)
		shadow_nodes.erase(node_to_remove)
