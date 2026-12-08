extends ExtendedNode2D

@export var time_to_activate = 1.5

@onready var base = $PlatformBase

@export var width = 150
@export var radius = 24
@export var interesting = false
@export var stretch_movement = false
@export var fade_in_platform = true

signal platform_activated
signal platform_vanished

var rb
var polygons
var shadow_opacity = 1
var activated = false
var done = false
var i = 0

var shaded_particle_texture = preload(
	"res://Effects/Particles/Sprites/ConfettiParticleSheetShaded.png"
)

var texture = preload(
	"res://Levels/FallingPlatforms/Platform/PhantomPlatform/PhantomPlatformTexture.png"
)


# Called when the node enters the scene tree for the first time.
func _ready():
	RPC.register_method(self, "activate", RPC.RELIABLE)
	rb = base.rigid_body
	polygons = base.collision_shape_canvas.polygons

	if ArenaContext.hosting:
		rb.receive_impact.connect(handle_impacts)

	base.collision_shape_canvas.grabbable_texture = texture

	rb.node_owner = self

	var collision_shape = base.rigid_body.get_child(0)

	collision_shape.shape = collision_shape.shape.duplicate()

	collision_shape.shape.height = width
	collision_shape.shape.radius = radius

	health_component.receive_damage.connect(_on_receive_damage)
	health_component.health_depleted.connect(_on_health_depleted)

	base.stretch_movement = stretch_movement
	await Timeout.next_physics_frame()
	base.collision_shape_canvas.setup(ArenaContext.arena.active_palette)

	if fade_in_platform:
		fade_in()


func handle_impacts(_impacts):
	activate()


func _process(_delta):
	if not activated or done:
		return

	for polygon in polygons:
		if is_instance_valid(polygon):
			polygon.set_meta("shadow_opacity", shadow_opacity)


func _on_other_timeout():
	if not is_instance_valid(rb):
		return

	var canvas_data = rb.get_meta("canvas_data")

	rb.collision_mask = 0
	rb.collision_layer = 0
	await Timeout.next_physics_frame()
	rb.release_all_grabs()

	if canvas_data:
		for data in canvas_data:
			data.occluder.unregister()


func fade_in():
	var canvas_data = rb.get_meta("canvas_data")

	rb.modulate = Color(rb.modulate.r, rb.modulate.g, rb.modulate.b, 0.0)
	self.shadow_opacity = 0.0

	if canvas_data:
		for data in canvas_data:
			data.outline.default_color = Color(1.0, 1.0, 1.0, 0.0)
			# data.outline.scale = Vector2(.5, .5)
			data.polygon.scale = Vector2(.5, .5)

	var tween = (
		create_tween().set_trans(Tween.TRANS_LINEAR).set_ease(Tween.EASE_IN_OUT).set_parallel(true)
	)

	if canvas_data:
		for data in canvas_data:
			tween.tween_property(
				data.outline,
				"default_color",
				base.collision_shape_canvas.primary_color.darkened(0.75),
				.3
			)

			var base_increase = 0.05
			var ratio_increase = float(radius) / float(width) * base_increase

			tween.tween_property(data.outline, "scale", Vector2(1, 1), .5)

			(
				Spring
				. new(
					{
						add_to = self,
						start = data.polygon.scale,
						animated_node = data.polygon,
						animated_prop = "scale",
						target = Vector2(1.0, 1.0),
						stiffness = 100,
						damping = 10,
						delay = 0,
						auto_destroy = true,
					}
				)
			)

	tween.tween_property(rb, "modulate", Color(1.0, 1.0, 1.0, 1.0), .5)
	tween.tween_property(self, "shadow_opacity", 1.0, 1.0)

	return tween


func fade_out(timeout = time_to_activate):
	var canvas_data = rb.get_meta("canvas_data")

	var tween = (
		create_tween().set_trans(Tween.TRANS_LINEAR).set_ease(Tween.EASE_IN_OUT).set_parallel(true)
	)

	if canvas_data:
		for data in canvas_data:
			tween.tween_property(
				data.outline, "default_color", Color(200.0, 200.0, 200.0, 0.0), timeout / 3
			)

			var base_increase = 0.05
			var ratio_increase = float(radius) / float(width) * base_increase

			tween.tween_property(
				data.outline,
				"scale",
				Vector2(1 + ratio_increase, 1 + base_increase),
				time_to_activate / 3 + 0.2
			)

			(
				Spring
				. new(
					{
						add_to = self,
						start = data.polygon.scale,
						animated_node = data.polygon,
						animated_prop = "scale",
						target = Vector2(0.0, 0.0),
						stiffness = 100,
						damping = 10,
						delay = max(0, timeout - 0.3),
						auto_destroy = true,
					}
				)
			)

	tween.tween_property(rb, "modulate", Color(120.0, 20.0, 20.0, 0.0), timeout)
	tween.tween_property(self, "shadow_opacity", 0, timeout)

	return tween


func _on_receive_damage(damage: DamageEntity):
	if damage.damage_type == Damage.DamageType.EXPLOSION:
		activate(.5)

	elif damage.damage_type == Damage.DamageType.ENERGY:
		activate(2.5)


func _on_health_depleted():
	activate(.5)


func activate(timeout = time_to_activate):
	if activated:
		return

	RPC.call_rpc_clients(self, "activate", [timeout])
	activated = true
	platform_activated.emit()

	Timeout.seconds(max(0, timeout - 0.6)).connect(_on_other_timeout)
	base.collision_shape_canvas.clear()

	if ArenaContext.hosting:
		rb.receive_impact.disconnect(handle_impacts)

	if not is_instance_valid(rb):
		push_error("RigidBody is not valid", rb)
		return

	var tween = fade_out(timeout)

	if ArenaContext.hosting:
		await tween.finished
		platform_vanished.emit()
		done = true
		rb.destroy()
