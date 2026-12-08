extends Node2D
class_name LightOutline

var diffuse_texture = preload("res:///Effects/Lights/Sprites/ShapeOutline.png")
var normal_texture_top = preload("res:///Effects/Lights/Sprites/ShapeOutlineTopNormal.png")
var normal_texture_bottom = preload("res:///Effects/Lights/Sprites/ShapeOutlineBottomNormal.png")

var toon_light_shader = preload("res://Effects/Lights/Shaders/ToonLight.gdshader")


func _init(polygon: PackedVector2Array, opts := {}):
	var width = opts.get("width", 40)
	var color = opts.get("color", Color.PINK)
	var light_intensity = opts.get("light_intensity", 2.5)
	var light_opacity = opts.get("light_opacity", 0.75)

	var halves = Shapes.split_by_normal_orientation(polygon, Vector2.UP)

	if Geometry2D.is_polygon_clockwise(polygon):
		halves.reverse()

	for i in 2:
		var half = Line2D.new()
		half.width = width
		half.points = Shapes.shorten_line(halves[i], width / 2, width / 2)
		half.end_cap_mode = Line2D.LINE_CAP_ROUND
		half.begin_cap_mode = Line2D.LINE_CAP_ROUND
		half.texture_mode = Line2D.LINE_TEXTURE_TILE
		half.modulate = color

		var texture := CanvasTexture.new()
		texture.diffuse_texture = diffuse_texture
		texture.normal_texture = (normal_texture_bottom if i == 0 else normal_texture_top)

		half.texture = texture

		LightLayers.set_layer_values(half, ["Global Light", "Effect Light"], true)
		var shader_material = ShaderMaterial.new()
		shader_material.shader = toon_light_shader
		shader_material.set_shader_parameter("lightIntensity", light_intensity)
		shader_material.set_shader_parameter("lightOpacity", light_opacity)

		half.material = shader_material

		self.add_child(half, true)
