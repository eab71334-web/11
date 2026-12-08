extends Node2D

@onready var center_rotator: RigidBody2D = $%CenterRotator
@onready var arena_level: ArenaLevel = $ArenaLevel
@onready var collision_shape_canvas = $ArenaLevel/CollisionShapeCanvas
@onready var rope_fall_timer = $ArenaLevel/RopeFallTimer

var WarningSignScene = preload("res://Entities/WarningSign/WarningSign.tscn")
var RopeScene = preload("res://Entities/Rope/Rope.tscn")

var characters: Array[Character]
var ropes: Array[Rope]

const NUM_ROPES := 10
const HALF_NUM_ROPES := NUM_ROPES / 2.0
const ROPE_WARNING_TIME = 3

var num_rope_falls = [1, 2, 3, 3, 1]
var rope_fall_order = range(NUM_ROPES)


func _ready():
	RPC.register_method(self, "show_warning", RPC.RELIABLE)
	create_ropes()

	await ArenaLevel.arena_ready()
	collision_shape_canvas.setup(ArenaContext.arena.active_palette)

	if ArenaContext.hosting:
		rope_fall_order.shuffle()
		rope_fall_timer.timeout.connect(_on_rope_fall_timeout)

		wiggle_ropes()
		await Timeout.next_physics_frame()

		for child in arena_level.get_children():
			if child is Character:
				characters.append(child as Character)
		launch_characters()


func create_ropes():
	for i in NUM_ROPES:
		var x = i % int(HALF_NUM_ROPES)
		var y = floor(i / HALF_NUM_ROPES)

		var coords = Vector2(lerp(-950, 950, x / (HALF_NUM_ROPES - 1)), lerp(-600, 100, y))

		var rope = RopeScene.instantiate()
		rope.position = coords
		var start = Marker2D.new()
		rope.add_child(start, true)
		var end = Marker2D.new()
		end.position = Vector2(0, 350)
		rope.add_child(end, true)
		ropes.append(rope)
		rope.start_node = center_rotator.get_path()
		arena_level.add_child(rope, true)


func wiggle_ropes():
	for rope in ropes:
		var dir = randi_range(0, 1) * 2 - 1
		var power = randf_range(50, 100)
		rope.wiggle(Vector2(dir * power, 0))


func launch_characters():
	for character in characters:
		# Launch toward center
		character.set_velocity(Vector2(-character.body.global_position.x / 2, -2500), 0.25)


func eliminate_rope(index: int):
	var rope = ropes[index]

	show_warning(rope.position)
	await Timeout.seconds(ROPE_WARNING_TIME)

	rope.detach_ends(Rope.End.BOTH)


func show_warning(pos):
	RPC.call_rpc_clients(self, "show_warning", [pos])
	var warning = WarningSignScene.instantiate()
	$ArenaLevel/CenterRotator.add_child(warning, true)
	warning.global_position = pos + Vector2.UP * 100

	await Timeout.seconds(ROPE_WARNING_TIME)
	warning.destroy()


func _on_rope_fall_timeout():
	var num_ropes = num_rope_falls.pop_front()
	for i in num_ropes:
		var rope_index = rope_fall_order.pop_front()
		eliminate_rope(rope_index)

	if num_rope_falls.size() == 0:
		rope_fall_timer.stop()
