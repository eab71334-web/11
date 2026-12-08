extends Area2D

var bounds: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]
var spawn_timer: Timer = Timer.new()

var CrateScene = preload("res://Entities/Crate/Crate.tscn")


# Called when the node enters the scene tree for the first time.
func _ready():
	validate()
	var segment_shape := get_children()[0].shape as SegmentShape2D
	bounds[0] = segment_shape.a
	bounds[1] = segment_shape.b

	spawn_timer.one_shot = true
	spawn_timer.timeout.connect(_on_spawn)
	add_child(spawn_timer, true)
	start_spawn_timer()


func validate():
	var valid = true
	var children = get_children()

	valid = valid and children.size() == 1
	var child = children[0]
	valid = valid and child is CollisionShape2D

	var shape = child.shape
	valid = valid and shape is SegmentShape2D

	if not valid:
		push_error("CrateRain requires a single CollisionShape2D child with a SegmentShape2D")


func start_spawn_timer():
	spawn_timer.start(randf_range(0.5, 1.5))


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _on_spawn():
	var crate := CrateScene.instantiate() as Crate
	crate.position = bounds[0].lerp(bounds[1], randf())
	crate.rotation = randf_range(0, 2 * PI)
	crate.set_angular_velocity(randf_range(-1, 1))
	add_child(crate, true)
	start_spawn_timer()
