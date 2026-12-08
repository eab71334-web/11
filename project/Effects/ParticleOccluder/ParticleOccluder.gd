extends LightOccluder2D

class_name ParticleOccluder

var cloned := false


func _init(polygon: PackedVector2Array = []):
	if polygon.size():
		set_polygon(polygon)

	self.occluder_light_mask = 0


func _ready():
	if not cloned:
		register()


func set_polygon(polygon: PackedVector2Array):
	self.occluder = OccluderPolygon2D.new()
	self.occluder.polygon = polygon


func register():
	ArenaContext.particle_canvas.register_occluder(self)


func unregister():
	ArenaContext.particle_canvas.unregister_occluder(self)
