extends Node2D
class_name CollisionShapeCanvas

@export
var grabbable_texture = preload("res://Effects/CollisionShapeCanvas/Sprites/GrabbableTexture.png")
@export var non_grabbable_texture = preload(
	"res://Effects/CollisionShapeCanvas/Sprites/NonGrabbableTexture.png"
)

# @export custom_texture: Texture = null
@export var manual_setup := false
@export var background_color: Color = Color("#59FF86")
@export var particle_color: Color = Color.html("#B8DE82")
@export_range(0, 10) var light_intensity := 3.5
@export_range(0, 1) var light_opacity := 0.75
@export var outline_texture: Texture2D = null

var primary_color = Color("#59FF86")
var polygons = []


func _ready():
	ZIndex.set_layer(self, ZIndex.PLATFORM)


func clear():
	for polygon in polygons:
		ArenaContext.background_shadow_canvas.remove_shadow_node(polygon)


func setup(palette: ColorPalette = null):
	if palette:
		background_color = palette.primary_color
		particle_color = palette.primary_color.lightened(0.2)
		light_intensity = palette.light_intensity
		light_opacity = palette.light_opacity
		primary_color = palette.primary_color
	elif is_instance_valid(ArenaContext.arena):
		return setup(ArenaContext.arena.active_palette)

	var bodies = []

	# TODO: Make this recursive?
	for child in get_children():
		if child is PhysicsBody2D:
			bodies.append(child)
		elif child is Node2D:
			for grand_child in child.get_children():
				if grand_child is PhysicsBody2D:
					bodies.append(grand_child)

	for body in bodies:
		var all_polygons = []
		var last_child_index = 0

		body.set_meta("body_color", particle_color)

		for child in body.get_children():
			var polygon := PackedVector2Array()
			if child is CollisionPolygon2D:
				polygon = child.polygon
			else:
				if not child is CollisionShape2D:
					continue

				if child.shape is ConvexPolygonShape2D:
					polygon = child.shape.get_points()
				elif child.shape is RectangleShape2D:
					var rect = child.shape.get_rect()

					(
						polygon
						. append_array(
							[
								Vector2.ZERO,
								Vector2(rect.size.x, 0),
								Vector2(rect.size.x, rect.size.y),
								Vector2(0, rect.size.y),
							]
						)
					)
					polygon = Shapes.translate(polygon, rect.position)
				elif child.shape is CapsuleShape2D:
					polygon = Shapes.rounded_rectangle(
						child.shape.radius * 2, child.shape.height, child.shape.radius
					)
				elif child.shape is CircleShape2D:
					var points = []
					for i in range(32):
						(
							points
							. append(
								Vector2(
									child.shape.radius * cos(i * 2 * PI / 32),
									child.shape.radius * sin(i * 2 * PI / 32),
								)
							)
						)
					polygon = points

			if child.rotation:
				polygon = Shapes.rotate(polygon, child.rotation)
			last_child_index = max(child.get_index(), last_child_index)
			all_polygons.append(Shapes.translate(polygon, child.position))

		if all_polygons.size():
			var merged_polygons = Shapes.merge_all(all_polygons)
			for merged_polygon in merged_polygons:
				var polygon = Polygon2D.new()
				polygon.polygon = Geometry2D.offset_polygon(merged_polygon, 4)[0]
				polygon.color = background_color
				polygon.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW

				LightLayers.set_layer_value(polygon, "Effect Light", true)

				body.use_parent_material = true
				polygon.use_parent_material = true
				body.add_child(polygon, true)

				var occluder := ParticleOccluder.new(merged_polygon)
				body.add_child(occluder, true)

				var outline = Outline.new(
					Geometry2D.offset_polygon(merged_polygon, 6)[0],
					{color = primary_color.darkened(0.75), type = Outline.MEDIUM}
				)

				outline.closed = true

				polygon.texture = (
					grabbable_texture
					if CollisionLayers.has_layer(body, "Grabbable")
					else non_grabbable_texture
				)
				polygon.texture_scale = Vector2.ONE * 2
				polygon.texture_offset = Vector2(randf() * 500, randf() * 500)
				polygon.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED

				body.add_child(outline, true)
				body.move_child(polygon, last_child_index + 1)
				body.move_child(outline, last_child_index + 2)

				(
					body
					. set_meta(
						"canvas_data",
						(
							body.get_meta("canvas_data", [])
							+ [
								{
									"polygon": polygon,
									"outline": outline,
									"occluder": occluder,
								}
							]
						)
					)
				)

				ArenaContext.background_shadow_canvas.add_shadow_node(polygon, true)
				polygons.append(polygon)
