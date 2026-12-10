extends GameMode

class_name LobbyGameMode

var CharacterScene = preload("res://Entities/Character/Character.tscn")
@export var forced_palette: ColorPalette = null
var SpawnParticleScene = preload("res://Effects/Particles/SpawnParticles.tscn")


func _ready():
	RPC.register_method(self, "create_spawn_particles", RPC.RELIABLE)


func setup():
	ArenaContext.arena.background.hide()


func teardown():
	Groups.remove_all_nodes_from_group("characters")


func choose_palette(_palette):
	return forced_palette


func spawn_player(player_index: int, position: Vector2):
	var character = CharacterScene.instantiate()
	character.name = "Character_%s" % player_index
	character.player_index = player_index
	ArenaContext.arena.add_child(character, true)
	character.position = position
	create_spawn_particles(character.position, character.initial_player_color)


func despawn_player(player_index: int):
	var character = (
		get_tree()
		. get_nodes_in_group("characters")
		. filter(func(c): return c.player_index == player_index)
		. pop_front()
	)

	if character:
		character.destroy()


func create_spawn_particles(position: Vector2, color: Color):
	RPC.call_rpc_clients(self, "create_spawn_particles", [position, color])

	var particles = SpawnParticleScene.instantiate()
	particles.position = position
	particles.emitting = true
	particles.process_material.color = color.lightened(0.4)
	particles.one_shot = true

	ArenaContext.particle_canvas.add_particles(particles)
