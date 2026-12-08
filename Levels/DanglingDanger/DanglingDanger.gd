extends Node2D

var RopeScene = preload("res://Entities/Rope/Rope.tscn")

var detached_characters = {}


func _ready():
	await Timeout.next_physics_frame()
	create_ropes()


func create_ropes():
	var included_characters = ArenaContext.match_data.player_slots.map(
		func(s): return s.player_index
	)
	var character_nodes = get_tree().get_nodes_in_group("characters")
	for character in character_nodes:
		if included_characters.has(character.player_index) or included_characters.size() == 0:
			create_rope(character)


func _physics_process(delta):
	if ArenaContext.hosting:
		var character_nodes = get_tree().get_nodes_in_group("characters")
		for character in character_nodes:
			if detached_characters.has(character.player_index):
				continue

			var combined_velocity = character.hands.reduce(
				func(acc, hand): return acc + hand.get_movement(), Vector2.ZERO
			)

			var limited_velocity = (
				combined_velocity.normalized()
				if combined_velocity.length() > 1
				else combined_velocity
			)

			character.body.apply_force(limited_velocity * character.BODY_PULL_SPEED / 3.0 * delta)


func create_rope(attached_to_character: Character):
	var rope: Rope = RopeScene.instantiate()
	rope.position = attached_to_character.global_position
	var start_marker = Marker2D.new()
	start_marker.position.y = -135
	start_marker.position.x = sign(attached_to_character.global_position.x) * -150
	var end_marker = Marker2D.new()
	rope.add_child(start_marker, true)
	rope.add_child(end_marker, true)
	rope.start_node = %CenterRotator.get_path()
	rope.end_node = attached_to_character.body.get_path()

	ArenaContext.arena.add_child(rope, true)

	if ArenaContext.hosting:
		rope.wiggle()
		attached_to_character.slingshot_started.connect(func(): rope.detach_ends(Rope.End.END))
		attached_to_character.stun_change.connect(func(stunned, manual): detach_rope(rope, stunned))
		rope.rope_end_detached.connect(
			func(_node, _end): detached_characters[attached_to_character.player_index] = true
		)

		# Temporary fix to make sure you're not stuck forever when playing alone
		if get_tree().get_nodes_in_group("characters").size() == 1:
			Timeout.seconds(10).connect(func(): detach_rope(rope))


func detach_rope(rope, should_detach := true):
	if is_instance_valid(rope) and should_detach:
		rope.detach_ends(Rope.End.END)
