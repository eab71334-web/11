extends Node2D

class_name FallingPlatforms

# @onready var falling_platform = %FallingPlatform
@onready var game_bounds = $ArenaLevel/GameBounds
@onready var game_bounds_collision_shape = $ArenaLevel/GameBounds/GameBoundsCollisionShape2D
@onready var starting_platform_container = %StartingPlatforms

@onready var platform_base = preload("res://Levels/FallingPlatforms/Platform/PlatformBase.tscn")
@onready var platform_scene = preload("res://Levels/FallingPlatforms/Platform/Platform.tscn")
@onready var rope_scene = preload("res://Entities/Rope/Rope.tscn")
@onready var phantom_platform_scene = preload(
	"res://Levels/FallingPlatforms/Platform/PhantomPlatform/PhantomPlatform.tscn"
)

@onready var crate = preload("res://Entities/Crate/Crate.tscn")
@onready var explosive_crate = preload("res://Entities/ExplodingCrate/ExplodingCrate.tscn")
@onready var item_spawner = preload("res://Entities/ItemSpawnPoint/ItemSpawnPoint.tscn")
@onready var balloon_spawner = $ArenaLevel/BalloonSpawner

@export_group("Level configuration")
@export var speed = 150
@export var spawn_rate = 1.35
@export var allowed_phases: Array[Phases] = [
	Phases.BALANCED,
	Phases.BALLOONS,
	Phases.ROPES,
	Phases.WIDE_PLATFORMS,
	Phases.REALLY_WIDE_PLATFORMS
]

@export var starting_phase := Phases.BALANCED

var static_body
var bodies = []
var starting_platforms = []

enum PlatformType {
	REGULAR, REGULAR_WIDE, REGULAR_REALLY_WIDE, ROPE, DISAPPEAR, BALLOON, REGULAR_MEGA_WIDE
}
enum PlatformDecoration { NONE, CRATE, EXPLOSIVE_CRATE, ITEM_SPAWNER }
enum Phases { BALANCED, BALLOONS, ROPES, WIDE_PLATFORMS, REALLY_WIDE_PLATFORMS }

var current_phase = Phases.BALANCED

var phase_transition_probabilities = {
	Phases.BALANCED:
	{
		Phases.BALANCED: 3.5,
		Phases.BALLOONS: 0.1,
		Phases.ROPES: 0.1,
		Phases.WIDE_PLATFORMS: 0.1,
		Phases.REALLY_WIDE_PLATFORMS: .1
	},
	Phases.BALLOONS:
	{
		Phases.BALANCED: 0.25,
		Phases.BALLOONS: 3,
		Phases.ROPES: 0.1,
		Phases.WIDE_PLATFORMS: 0.1,
		Phases.REALLY_WIDE_PLATFORMS: .1
	},
	Phases.ROPES:
	{
		Phases.BALANCED: 0.3,
		Phases.BALLOONS: 0.1,
		Phases.ROPES: 3,
		Phases.WIDE_PLATFORMS: 0.1,
		Phases.REALLY_WIDE_PLATFORMS: .1
	},
	Phases.WIDE_PLATFORMS:
	{
		Phases.BALANCED: 0.1,
		Phases.BALLOONS: 0.1,
		Phases.ROPES: 0.1,
		Phases.WIDE_PLATFORMS: 2,
		Phases.REALLY_WIDE_PLATFORMS: 0.1
	},
	Phases.REALLY_WIDE_PLATFORMS:
	{
		Phases.BALANCED: 0.1,
		Phases.REALLY_WIDE_PLATFORMS: 3,
		Phases.BALLOONS: 0.1,
		Phases.ROPES: 0.1,
		Phases.WIDE_PLATFORMS: 0.1
	}
}

var platform_type_probability = {
	Phases.BALANCED:
	{
		PlatformType.REGULAR: 70.0,
		PlatformType.REGULAR_WIDE: 30.0,
		PlatformType.DISAPPEAR: 50.0,
		PlatformType.ROPE: 25.0,
		PlatformType.BALLOON: 10.0
	},
	Phases.BALLOONS: {PlatformType.BALLOON: 1.0},
	Phases.ROPES: {PlatformType.ROPE: 1.0, PlatformType.BALLOON: 0.15},
	Phases.WIDE_PLATFORMS:
	{
		PlatformType.REGULAR_WIDE: 100.0,
		PlatformType.REGULAR: 10,
		PlatformType.DISAPPEAR: 50.0,
		PlatformType.ROPE: 25.0,
		PlatformType.BALLOON: 10.0
	},
	Phases.REALLY_WIDE_PLATFORMS:
	{
		PlatformType.REGULAR_REALLY_WIDE: 1.0,
		PlatformType.REGULAR_WIDE: .2,
	},
}

var platform_decoration_probability = {
	PlatformDecoration.NONE: 50,
	PlatformDecoration.CRATE: 25,
	PlatformDecoration.EXPLOSIVE_CRATE: 15,
	PlatformDecoration.ITEM_SPAWNER: 15
}

var filtered_phase_transition_probabilities = {}


func _ready():
	RPC.register_method(self, "spawn_platform", RPC.RELIABLE)
	RPC.register_method(self, "spawn_rope_platform", RPC.RELIABLE)
	RPC.register_method(self, "spawn_phantom_platform", RPC.RELIABLE)
	# TODO: Add platforms based on the number of players
	starting_platforms = starting_platform_container.get_children()

	game_bounds.body_entered_bounds.connect(_on_body_exited)

	filtered_phase_transition_probabilities = get_filtered_phase_transition_probabilities()

	assert(starting_phase in allowed_phases, "starting_phase must be in allowed_phases")

	current_phase = starting_phase

	if ArenaContext.hosting:
		# spawn_rate = get_weighted_random_item(spawn_rate_probability)

		# Let's start slow
		for child in starting_platforms:
			child.base.speed = 0

		spawn_platforms()
		Timeout.seconds(2).connect(_on_start_timeout)


func _on_body_exited(body, normal):
	if normal != Vector2.UP:
		return

	if (
		body is ExtendedRigidBody2D
		and is_instance_valid(body)
		and is_instance_valid(body.node_owner)
		and (body.node_owner is PlatformBase)
	):
		# ArenaContext.background_shadow_canvas.add_shadow_node()
		await Timeout.seconds(5.0)

		if is_instance_valid(body) and is_instance_valid(body.node_owner):
			body.node_owner.destroy()


# filter phase transition probabilities based on level configuration
func get_filtered_phase_transition_probabilities():
	var filtered_probabilities = {}
	for phase in phase_transition_probabilities.keys():
		if allowed_phases.has(phase):
			var filtered_transitions = {}
			for transition_phase in phase_transition_probabilities[phase].keys():
				if allowed_phases.has(transition_phase):
					filtered_transitions[transition_phase] = phase_transition_probabilities[phase][transition_phase]
			filtered_probabilities[phase] = filtered_transitions
	return filtered_probabilities


func _on_start_timeout():
	for platform in starting_platforms:
		platform.base.change_speed(speed)


func spawn_platforms():
	spawn_weighted_platform()

	# var _timeout = 2.5 - ((speed) / (2000.0 - 500) * (2.5 - 1.0) + 1.0)
	# 1.35
	# var _timeout = randf_range(0.5, 1.5)
	# print(_timeout)
	await Timeout.seconds(spawn_rate)

	spawn_platforms()


func update_speed(new_speed):
	speed = new_speed

	# for platform in starting_platforms:
	# 	platform.base.change_speed(speed)


func get_weighted_random_item(probability_dict):
	var total = 0
	for key in probability_dict.keys():
		total += probability_dict[key]

	var random = randf_range(0, total)

	var current = 0
	for key in probability_dict.keys():
		current += probability_dict[key]
		if random < current:
			return key


func spawn_weighted_platform():
	var next_phase = get_weighted_random_item(
		filtered_phase_transition_probabilities[current_phase]
	)

	if next_phase != current_phase:
		var phase_name = ""
		match next_phase:
			Phases.BALANCED:
				phase_name = "Balanced"
			Phases.BALLOONS:
				phase_name = "Balloons"
			Phases.ROPES:
				phase_name = "Ropes"
			Phases.WIDE_PLATFORMS:
				phase_name = "Wide Platforms"

		current_phase = next_phase
		print("changing phase!", phase_name)

	var platform_type = get_weighted_random_item(platform_type_probability[next_phase])

	match platform_type:
		PlatformType.REGULAR:
			spawn_platform(
				randf_range(150, 300), get_weighted_random_item(platform_decoration_probability)
			)
		PlatformType.REGULAR_WIDE:
			spawn_platform(
				randf_range(400, 550), get_weighted_random_item(platform_decoration_probability)
			)

		PlatformType.REGULAR_REALLY_WIDE:
			spawn_platform(
				randf_range(700, 950), get_weighted_random_item(platform_decoration_probability)
			)
		PlatformType.DISAPPEAR:
			spawn_phantom_platform(randf_range(150, 300))
		PlatformType.ROPE:
			spawn_rope_platform(randf_range(150, 250))
		PlatformType.BALLOON:
			balloon_spawner.spawn_balloon()


func spawn_phantom_platform(platform_width: float):
	RPC.call_rpc_clients(self, "spawn_phantom_platform", [platform_width])

	var new_platform = create_platform({width = platform_width, scene = phantom_platform_scene})

	add_child(new_platform, true)

	new_platform.base.change_speed(speed)
	new_platform.base.stretch_movement = true


func spawn_rope_platform(rope_length: float):
	RPC.call_rpc_clients(self, "spawn_rope_platform", [rope_length])
	var rope = rope_scene.instantiate()
	var marker = Marker2D.new()
	var marker2 = Marker2D.new()

	rope.add_child(marker, true)
	rope.add_child(marker2, true)

	var new_platform = create_platform({width = 50})

	marker2.global_position = Vector2(
		marker2.global_position.x, marker2.global_position.y + rope_length
	)

	add_child(new_platform, true)

	rope.start_node = new_platform.base.rigid_body.get_path()

	new_platform.base.change_speed(speed)
	new_platform.base.stretch_movement = true
	new_platform.add_child(rope, true)


func spawn_platform(platform_width: float, item_type):
	RPC.call_rpc_clients(self, "spawn_platform", [platform_width, item_type])
	var new_platform = create_platform({width = platform_width})

	add_child(new_platform, true)

	new_platform.base.change_speed(speed)

	var center = new_platform.get_center()

	match item_type:
		PlatformDecoration.NONE:
			pass
		PlatformDecoration.CRATE:
			var crate_instance = crate.instantiate()
			crate_instance.global_position = center
			add_child(crate_instance, true)
		PlatformDecoration.EXPLOSIVE_CRATE:
			var crate_instance = explosive_crate.instantiate()
			# crate_instance.explosive = true
			crate_instance.global_position = center
			add_child(crate_instance, true)
		PlatformDecoration.ITEM_SPAWNER:
			var item_spawner_instance = item_spawner.instantiate()
			item_spawner_instance.global_position = center
			add_child(item_spawner_instance, true)


func create_platform(
	opts = {
		scene = platform_scene,
	}
):
	var scene = opts.get("scene", platform_scene)
	var width = opts.width

	var new_platform = scene.instantiate()

	new_platform.width = opts.width

	if ArenaContext.hosting:
		var spawn_position
		var found_spot = false

		var space_state = get_world_2d().direct_space_state
		var no_tries = 0

		while not found_spot:
			if no_tries > 10:
				break

			var ranges = [[-940, -470], [-470, 0], [0, 470], [470, 940]]
			var selected_range = ranges[randi() % ranges.size()]
			spawn_position = Vector2(randf_range(selected_range[0], selected_range[1]), 300)

			# var space_state = get_world_2d().direct_space_state
			var shape_rid = PhysicsServer2D.rectangle_shape_create()

			PhysicsServer2D.shape_set_data(shape_rid, Vector2(width / 2 + 20, (24.0 + 20) / 2))

			var bits = CollisionLayers.get_combined_layer_bit_value(["Steppable", "Grabbable"])

			var _query = PhysicsShapeQueryParameters2D.new()
			_query.shape_rid = shape_rid
			_query.transform.origin = Vector2(spawn_position)
			_query.collision_mask = bits

			var _result = space_state.intersect_shape(_query)

			if _result.is_empty():
				found_spot = true

			no_tries += 1

		new_platform.global_position = spawn_position
	else:
		new_platform.global_position = Vector2(99999, 99999)

	return new_platform
