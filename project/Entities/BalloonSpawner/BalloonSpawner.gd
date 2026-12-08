extends Node2D

var BalloonScene = preload("res://Entities/Balloon/Balloon.tscn")

var spawn_areas = []

var spawn_count := 0

@export_range(0, 60.0, 0.5) var initial_min_spawn_timeout := 0.0
@export_range(0, 60.0, 0.5) var initial_max_spawn_timeout := 0.0
@export_range(1.0, 60.0, 0.5) var min_spawn_frequency := 10.0
@export_range(1.0, 60.0, 0.5) var max_spawn_frequency := 15.0

@export_range(0, 100) var max_spawn_count := 100

@export var manual_spawn := false
@export var descending := false
@export var spawnable_items_override: Array[ItemSpawnEntry] = []

var spawn_infinitely := false


func _ready():
	spawn_infinitely = max_spawn_count == 0
	if ArenaContext.hosting:
		await ArenaLevel.arena_ready()
		register_spawn_areas()
		spawn_balloon()


func register_spawn_areas():
	var areas = get_children().filter(func(c): return c is Area2D)
	for area in areas:
		var collision_shapes = area.get_children().filter(func(c): return c is CollisionShape2D)
		for collision_shape in collision_shapes:
			assert(
				collision_shape.shape is SegmentShape2D,
				"CollisionShape2D shape needs to be a SegmentShape2D"
			)
			spawn_areas.append(
				[
					collision_shape.global_position + collision_shape.shape.a,
					collision_shape.global_position + collision_shape.shape.b
				]
			)


func spawn_balloon():
	if spawn_count >= max_spawn_count and not spawn_infinitely:
		return

	if not manual_spawn:
		var timeout = (
			randf_range(min_spawn_frequency, max_spawn_frequency)
			if spawn_count > 0
			else randf_range(initial_min_spawn_timeout, initial_max_spawn_timeout)
		)
		await Timeout.seconds(timeout)

	var balloon = BalloonScene.instantiate()
	var spawn_area = spawn_areas.pick_random()
	balloon.position = spawn_area[0].lerp(spawn_area[1], randf())
	balloon.spawnable_items_override = spawnable_items_override
	balloon.descending = descending
	if balloon.descending:
		balloon.position -= Vector2(0, 150)

	RPC.synced_add_child(ArenaContext.arena, balloon)
	spawn_count += 1

	if not manual_spawn:
		spawn_balloon()
