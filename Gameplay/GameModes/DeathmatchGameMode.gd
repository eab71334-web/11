extends GameMode

class_name DeathmatchGameMode

var characters: Array[Character] = []

signal finished(winner: Character)

var is_finished = false


func teardown():
	super.teardown()
	Groups.remove_all_nodes_from_group("characters")


func setup():
	if not ArenaContext.hosting:
		return

	characters.assign(get_tree().get_nodes_in_group("characters"))

	for character in characters:
		character.death.connect(func(params): return await _on_character_death(character, params))
		character.health_component.health_depleted.connect(
			func(): character.die({reason = Character.DeathReason.KILLED})
		)

	is_finished = false

	# ArenaContext.match_data.player_scores = [0, 3]

	# ArenaContext.match_data.crowns_rightful_owner = characters[1].player_index
	# ArenaContext.match_data.won_with_stolen_crown = true

	# print(characters)

	# ArenaContext.arena.end(characters[0].player_index)


func kill_explosion(character: Character, params: Dictionary):
	var reason = params.get("reason", null)
	var direction = -params.get("edge_normal", Vector2.ZERO)

	await Timeout.next_physics_frame()

	if reason == Character.DeathReason.OUT_OF_BOUNDS:
		ArenaContext.explosion_manager.explode_at(
			{
				position = character.body.global_position + direction * 50,
				radius = 300,
				power = 50,
				apply_damage = false,
				direction = direction,
				uniform_power = true,
				shade = character.initial_player_color.lightened(0.55)
			}
		)

	elif reason == Character.DeathReason.SPIKES:
		ArenaContext.explosion_manager.explode_at(
			{
				position = character.body.global_position,
				radius = 50,
				power = 50,
				apply_damage = false,
				direction = direction,
				uniform_power = true,
				shade = character.initial_player_color.lightened(0.55)
			}
		)


func _on_character_death(character: Character, params: Dictionary):
	kill_explosion(character, params)

	if is_finished:
		return

	var remaining_characters = get_tree().get_nodes_in_group("characters").filter(
		func(c): return c.dead == false
	)

	if remaining_characters.size() <= 1:
		var winner = remaining_characters[0] if remaining_characters.size() > 0 else character
		finished.emit(winner)
		is_finished = true
		ArenaContext.arena.end(winner.player_index)
