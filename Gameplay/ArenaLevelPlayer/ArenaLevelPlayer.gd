extends Node2D

@export var level_list: LevelList
var levels = []

var songs: Array[SongResource] = [
	preload("res://Utilities/Music/Songs/WobblinOblin.tres"),
	preload("res://Utilities/Music/Songs/Zorsy.tres"),
	preload("res://Utilities/Music/Songs/OblinBlues.tres")
]

var RoundEndScreenScene = preload("res://UI/RoundEndScreen/RoundEndScreen.tscn")
var LevelTransitionScene = preload("res://UI/LevelTransition/LevelTransition.tscn")
var DemoEndScreen = load("res://UI/ThanksForPlayingDemo/ThanksForPlayingDemo.tscn")
var TouchControlsScript = preload("res://UI/TouchControls/TouchControls.gd")

var CrownScene = preload("res://Entities/Hats/Crown/Crown.tscn")

var active_arena_level: ArenaLevel = null
var active_end_screen: RoundEndScreen = null
var active_transition: LevelTransition = null
var players_ready := 0
var current_round := 0

var unacked_clients = []

var NUM_DEBUG_PLAYERS = 2

# var winner_of_last_round: int = -1

signal all_clients_ready


func _ready():
	initialize_levels()

	if ArenaContext.match_data.player_slots.size() == 0:
		add_debug_players()
		ArenaContext.match_data.shuffle_player_positions()

	RPC.register_method(self, "start_level", RPC.RELIABLE)
	RPC.register_method(self, "show_end_screen", RPC.RELIABLE)
	RPC.register_method(self, "end_level", RPC.RELIABLE)
	RPC.register_method(self, "sync_match_data", RPC.RELIABLE)
	RPC.register_method(self, "transition_to_end_of_demo_screen", RPC.RELIABLE)
	RPC.register_method(self, "transition_to_next_level", RPC.RELIABLE)
	RPC.register_method(self, "mark_ready_for_next_round", RPC.RELIABLE, RPC.ANY_PEER)

	MusicManager.play_songs(songs, {prevent_cross_playlist_repeats = true})

	# تفعيل التحكم اللمسي على الجوال تلقائياً
	if Build.is_mobile:
		_setup_touch_controls()

	shuffle_levels()
	ArenaContext.match_data.reset_scores()

	load_level()

	%InGameMenuLink.pressed.connect(_on_in_game_menu_pressed)
	Modal.closed_stack.connect(_on_modal_closed_stack)

	if ArenaContext.hosting:
		EventBus.arena_ended.connect(_on_arena_ended)


# Prevents the same level from being played twice in a row, made by github copilot
func shuffle_levels():
	var shuffled = []
	var last_scene = null

	while levels.size() > 0:
		var valid_levels = []
		for level in levels:
			if typeof(level) == TYPE_ARRAY:
				if level[0] != last_scene:
					valid_levels.append(level)
			else:
				if level != last_scene:
					valid_levels.append(level)
		if valid_levels.size() == 0:
			valid_levels = levels
			last_scene = null
		var selected_level = valid_levels[ArenaContext.seeded_rng.randi() % valid_levels.size()]
		shuffled.append(selected_level)
		levels.erase(selected_level)

		if typeof(selected_level) == TYPE_ARRAY:
			last_scene = selected_level[0]
		else:
			last_scene = selected_level

	levels = shuffled


func load_level():
	var current_level_index = (current_round) % levels.size()
	current_round += 1

	Console.log("Loading level", current_round)

	var level = levels[current_level_index]
	var props = {}

	if level is Array:
		props = level[1]
		level = level[0]

	var level_container = level.instantiate()

	for prop in props.keys():
		level_container[prop] = props[prop]

	add_child(level_container, true)

	active_arena_level = (
		level_container.get_children().filter(func(c): return c is ArenaLevel).pop_front()
	)
	active_arena_level.get_tree().paused = true

	var characters: Array[Character] = []
	var character_nodes = get_tree().get_nodes_in_group("characters")
	character_nodes.sort_custom(func(a, b): return a.player_index < b.player_index)
	var character_positions = character_nodes.map(func(c): return c.global_position)

	# Remove characters that are not slotted
	var included_characters = ArenaContext.match_data.player_slots.map(
		func(s): return s.player_index
	)
	for i in range(character_nodes.size() - 1, -1, -1):
		var character = character_nodes[i]
		if not included_characters.has(character.player_index):
			character.queue_free()
			character_nodes.remove_at(i)

	for i in range(ArenaContext.match_data.player_index_order.size()):
		var player_index = ArenaContext.match_data.player_index_order[i]
		var player_indices = character_nodes.map(func(c): return c.player_index)
		var index = player_indices.find(player_index)

		if i >= character_nodes.size():
			break

		character_nodes[i].global_position = (character_positions[index])

	characters.assign(character_nodes)

	# Should probably happen somewhere else
	for slot in ArenaContext.match_data.player_slots:
		ArenaContext.match_data.player_data[slot.player_index] = {
			player_index = slot.player_index,
			player_steam_id = slot.player_steam_id,
			player_steam_username = slot.player_steam_username,
			player_color = Character.get_color(slot.player_index),
		}

	# give the leader a crown
	if ArenaContext.match_data.crown_variant:
		var leader = ArenaContext.match_data.get_leader()
		if leader != -1:
			for character in character_nodes:
				if character.player_index == leader:
					var crown = CrownScene.instantiate()
					active_arena_level.call_deferred("add_child", crown)
					crown.set_rightful_owner(character)

					character.hat_slot.call_deferred("equip", crown)
					ArenaContext.match_data.crowns_rightful_owner = character.player_index

	start_level()


func _on_arena_ended(winner: Character):
	players_ready = 0
	var leader_before = ArenaContext.match_data.get_leader()

	# Game mode should control scoring
	ArenaContext.match_data.player_scores[winner.player_index] += 1
	ArenaContext.match_data.winner_of_last_round = winner.player_index

	if ArenaContext.match_data.crown_variant:
		var hat = winner.hat_slot.equipped_hat
		var won_with_stolen_crown = false

		if hat is Crown and hat.rightful_owner != winner:
			won_with_stolen_crown = true

		ArenaContext.match_data.player_scores[winner.player_index] += (
			1 if won_with_stolen_crown else 0
		)

		var leader = ArenaContext.match_data.get_leader()

		ArenaContext.match_data.won_with_stolen_crown = won_with_stolen_crown

		# This makes sure that the end screen renders the crown on the correct player,
		# including when it was stolen
		if leader != leader_before and not won_with_stolen_crown:
			ArenaContext.match_data.crowns_rightful_owner = leader

	if (
		true
		or (
			ArenaContext.match_data.player_scores[winner.player_index]
			>= ArenaContext.match_data.num_rounds
		)
	):
		pass

	ArenaContext.match_data.shuffle_player_positions()

	show_end_screen(ArenaContext.match_data.serialize())


func transition_to_end_of_demo_screen():
	RPC.call_rpc_clients(self, "transition_to_end_of_demo_screen", [])

	MusicManager.disable_highpass_filter()
	MusicManager.fade_out()

	Router.navigate_to_demo_over_screen()
	await Router.transition_screen_covered
	active_arena_level.destroy()


func start_level():
	Console.log("Starting round", current_round)
	active_arena_level.get_tree().paused = false
	clear_transition()


func show_end_screen(serialized_match_data: Dictionary):
	Console.log("Ending round", current_round)
	if ArenaContext.hosting:
		unacked_clients = RPC.get_peers().filter(func(p): return not p == RPC.get_peer_id())
		RPC.call_rpc_clients(self, "show_end_screen", [serialized_match_data])
	else:
		ArenaContext.match_data.parse(serialized_match_data)
		RPC.call_rpc_host(self, "mark_ready_for_next_round", [RPC.get_peer_id(), current_round])

	active_end_screen = RoundEndScreenScene.instantiate()

	add_child(active_end_screen, true)
	RPC.clear_synced_add_child_queue()
	MusicManager.enable_highpass_filter()

	await active_end_screen.setup()

	if ArenaContext.hosting:
		await Timeout.seconds(0.75)

		# - Proceed if all clients have acked, or wait for remaining clients to ack
		# - If 5 seconds pass, proceed anyway with acked clients, kick unacked clients
		if ArenaContext.online and unacked_clients.size() > 0:
			var kick_round = current_round
			Timeout.seconds(5).connect(func(): kick_unacked_clients(kick_round))
			await all_clients_ready

		var winner_of_last_round = ArenaContext.match_data.winner_of_last_round
		if (
			ArenaContext.match_data.player_scores[winner_of_last_round]
			>= ArenaContext.match_data.num_rounds
		):
			transition_to_end_of_demo_screen()
			return

		transition_to_next_level(ArenaContext.match_data.serialize())


func mark_ready_for_next_round(peer_id: int, client_round: int):
	# Discard messages from previous rounds
	if client_round != current_round:
		return

	unacked_clients.erase(peer_id)
	Console.log("Client", peer_id, "acked round", client_round)
	if unacked_clients.size() == 0:
		all_clients_ready.emit()


func kick_unacked_clients(kick_round):
	if current_round != kick_round:
		return

	for client in unacked_clients:
		Console.log("Kicking client", client, "for not acking round", kick_round)
		RPC.call_rpc_id(LobbyManager, client, "kick_from_lobby", ["timeout"])
		LobbyManager.kick_peer(client, 0.25)

	unacked_clients = []
	await Timeout.seconds(0.5)
	all_clients_ready.emit()


func transition_to_next_level(serialized_match_data: Dictionary):
	Console.log("Transitioning to next level")
	RPC.call_rpc_clients(self, "transition_to_next_level", [serialized_match_data])

	if not ArenaContext.hosting:
		ArenaContext.match_data.parse(serialized_match_data)

	active_transition = LevelTransitionScene.instantiate()
	# var winner = players.filter(func(p): return p.just_won)[0]
	active_transition.set_main_color(
		(
			ArenaContext
			. match_data
			. player_data[ArenaContext.match_data.winner_of_last_round]
			. player_color
		)
	)
	add_child(active_transition, true)

	await active_transition.screen_covered

	active_end_screen.queue_free()
	active_arena_level.destroy()

	load_level()


func clear_transition():
	if not active_transition:
		return
	active_transition.transition_out()
	MusicManager.disable_highpass_filter()
	await active_transition.completed
	active_transition.queue_free()


func seeded_shuffle(array: Array, rng: RandomNumberGenerator):
	for i in array.size():
		var rand_idx = rng.randi_range(0, array.size() - 1)
		if rand_idx == i:
			pass
		else:
			var temp = array[rand_idx]
			array[rand_idx] = array[i]
			array[i] = temp
	return array


func _setup_touch_controls():
	# The touchscreen belongs to this phone's own player (a joined phone is not player 0)
	var local_index := 0
	for slot in ArenaContext.match_data.player_slots:
		if slot.player_steam_id == Steam.getSteamID() and slot.device == -1:
			local_index = slot.player_index
			break
	var pinput: PlayerInput = InputManager.get_player_input(local_index)
	pinput.set_input_type(InputManager.InputType.TOUCH)

	var touch_layer = TouchControlsScript.new()
	add_child(touch_layer)
	touch_layer.bind_player_input(pinput)
	touch_layer.add_menu_button(_on_in_game_menu_pressed)


func add_debug_players():
	for i in NUM_DEBUG_PLAYERS:
		ArenaContext.match_data.player_slots.append(
			{
				device = i,
				player_steam_id = Steam.getSteamID(),
				player_index = i,
				player_steam_username = ""
			}
		)


func initialize_levels():
	var any_forced = level_list.levels.any(func(l): return l.forced)
	levels = (
		level_list
		. levels
		. filter(
			func(l): return (
				(Build.is_demo and l.included_in_demo or not Build.is_demo)
				and not l.disabled
				and (not any_forced or l.forced)
			)
		)
		. map(
			func(l): return [
				load("res://Levels/%s/%s.tscn" % [l.level_scene_name, l.level_scene_name]),
				l.properties
			]
		)
	)


func _on_in_game_menu_pressed():
	if Modal.is_open():
		Modal.close()
		Modal.close_stack()
		return

	Modal.open_in_game_menu()
	MusicManager.enable_highpass_filter()
	InputManager.disable_all_local_inputs()
	if not ArenaContext.online:
		get_tree().paused = true
		ArenaContext.particle_canvas.hide()


func _on_modal_closed_stack():
	InputManager.restore_all_inputs()
	MusicManager.disable_highpass_filter()
	if not ArenaContext.online:
		get_tree().paused = false
		ArenaContext.particle_canvas.show()
