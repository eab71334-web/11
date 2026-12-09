extends Node

const MAX_PLAYERS = 4
const JOIN_TIMEOUT = 30

var joining_lobby := false
var creating_lobby := false
var requesting_slot := false
var lobby_join_nonce := 0

signal created_lobby
signal joined_lobby
signal player_joined_lobby(player_id: int)
signal player_left_lobby(player_id: int)
signal player_joined_slot(slot: Dictionary)
signal player_left_slot(slot: Dictionary)


func _ready():
	RPC.register_method(self, "setup_client_lobby", RPC.RELIABLE)
	RPC.register_method(self, "add_player", RPC.RELIABLE)
	RPC.register_method(self, "request_slot", RPC.RELIABLE, RPC.ANY_PEER)
	RPC.register_method(self, "deny_slot", RPC.RELIABLE)
	RPC.register_method(self, "start_game", RPC.RELIABLE)
	RPC.register_method(self, "kick_from_lobby", RPC.RELIABLE)

	SteamLobby.lobby_join_requested.connect(_on_lobby_join_requested)
	SteamLobby.player_left_lobby.connect(_on_player_left_lobby)
	SteamLobby.player_joined_lobby.connect(_on_player_joined_lobby)
	SteamLobby.lobby_owner_changed.connect(_on_lobby_owner_changed)
	SteamLobby.disconnected.connect(_on_disconnected)

	# Direct IP games (no Steam)
	DirectNet.peer_joined.connect(_on_player_joined_lobby)
	DirectNet.peer_left.connect(_on_player_left_lobby)
	DirectNet.host_lost.connect(_on_disconnected)


func _on_lobby_join_requested(lobby_id: int):
	Router.start_transition()
	await Router.transition_screen_covered
	Modal.show_message(
		{
			text = "Joining game...",
			spinner = true,
			dismissable = false,
			allow_during_navigation = true
		}
	)

	if ArenaContext.arena:
		ArenaContext.arena.destroy()

	joining_lobby = true
	lobby_join_nonce += 1
	var prev_nonce = lobby_join_nonce
	start_lobby_join_timeout(lobby_join_nonce)
	var join_error = await join_lobby(lobby_id)
	if join_error == null:
		var client_game_version = ProjectSettings.get_setting("application/config/game_version")
		var host_game_version = SteamLobby.get_lobby_data("game_version")
		if client_game_version != host_game_version and prev_nonce == lobby_join_nonce:
			self.leave_lobby()
			cancel_join_with_message(
				(
					"Your game version (v%s) is not \ncompatible with the host's game version (v%s)."
					% [client_game_version, host_game_version]
				)
			)
	else:
		self.leave_lobby()
		cancel_join_with_message("Failed to join game: %s" % join_error)


func _on_player_joined_lobby(player_id: int):
	if ArenaContext.hosting:
		Console.log("Player joined, awaiting connection")
		if DirectNet.active:
			await Timeout.seconds(0.5)
		else:
			await SteamNetwork.all_peers_connected
		Console.log("Sending setup_client_lobby")
		RPC.call_rpc_id(
			self,
			player_id,
			"setup_client_lobby",
			[
				Steam.getSteamID(),
				ArenaContext.match_data.num_rounds,
				ArenaContext.match_data.player_slots
			]
		)

	player_joined_lobby.emit(player_id)


func _on_player_left_lobby(user_id: int):
	var player_was_host = RPC.get_host_id() == user_id

	if ArenaContext.hosting:
		var removed_slots = ArenaContext.match_data.player_slots.filter(
			func(s): return s.player_steam_id == user_id
		)
		ArenaContext.match_data.player_slots = ArenaContext.match_data.player_slots.filter(
			func(s): return s.player_steam_id != user_id
		)
		player_left_lobby.emit(user_id)
		for slot in removed_slots:
			player_left_slot.emit(slot)
	elif player_was_host:
		Modal.show_message({text = "The host left the game.", title = "Disconnected"})
		Router.navigate_to_main_menu()


func start_lobby_join_timeout(nonce):
	await Timeout.seconds(JOIN_TIMEOUT)
	if joining_lobby and nonce == lobby_join_nonce:
		self.leave_lobby()
		cancel_join_with_message("Failed to join game.")


func cancel_join_with_message(message: String):
	joining_lobby = false
	Modal.close()
	Router.replace_scene(Router.MainMenuScene.instantiate())
	Router.finish_transition()
	await Timeout.seconds(0.25)
	Modal.show_message({text = message, title = "Disconnected"})


func setup_client_lobby(
	host_id: int,
	num_rounds: int,
	player_slots,
):
	if not joining_lobby:
		return

	RPC.set_host_id(host_id)
	for input in InputManager.get_player_inputs():
		input.set_input_mode(InputManager.InputMode.DISABLED)

	RPC.start_ping_measurement()

	var lobby_scene = Router.LobbyScene.instantiate()
	ArenaContext.match_data.player_slots = player_slots
	ArenaContext.match_data.num_rounds = num_rounds
	Router.replace_scene(lobby_scene)
	Router.finish_transition()
	joining_lobby = false
	Modal.close()
	joined_lobby.emit()


func start_lobby():
	creating_lobby = true
	SteamLobby.create_lobby(Steam.LOBBY_TYPE_FRIENDS_ONLY, 4)
	RPC.set_host_id(Steam.getSteamID())

	await SteamLobby.lobby_created

	SteamLobby.set_lobby_data(
		"game_version", ProjectSettings.get_setting("application/config/game_version")
	)

	ArenaContext.hosting = true
	ArenaContext.online = true
	creating_lobby = false
	created_lobby.emit()


## Real offline game: no Steam, no network. Uses the same lobby as hosting a game,
## but nobody else can connect. More players join with controllers on this device.
func start_offline_lobby():
	ArenaContext.hosting = true
	ArenaContext.online = false
	RPC.set_host_id(Steam.getSteamID())
	created_lobby.emit()


## Host a game other devices can join by IP (same Wi-Fi, or a forwarded port).
func start_direct_host() -> bool:
	var err := DirectNet.host()
	if err != OK:
		Modal.show_message(
			{text = "Could not start the game (error %d).\nIs the port already in use?" % err, title = "Host Game"}
		)
		return false

	RPC.set_host_id(Steam.getSteamID())
	ArenaContext.hosting = true
	ArenaContext.online = true
	created_lobby.emit()
	return true


## Join a game hosted by another device, given its IP address.
func join_direct(ip: String):
	Router.start_transition()
	await Router.transition_screen_covered
	Modal.show_message(
		{
			text = "Joining game...",
			spinner = true,
			dismissable = false,
			allow_during_navigation = true
		}
	)

	if ArenaContext.arena:
		ArenaContext.arena.destroy()

	leave_lobby()
	var err := DirectNet.join(ip)
	if err != OK:
		cancel_join_with_message("Could not connect to %s" % ip)
		return

	ArenaContext.hosting = false
	ArenaContext.online = true
	joining_lobby = true
	lobby_join_nonce += 1
	start_lobby_join_timeout(lobby_join_nonce)
	DirectNet.connection_failed.connect(
		func():
			if joining_lobby:
				leave_lobby()
				cancel_join_with_message(
					"Could not reach the host.\nCheck the IP and that you are on the same Wi-Fi."
				),
		CONNECT_ONE_SHOT
	)


func kick_peer(peer_id: int, delay := 0.5):
	if DirectNet.active:
		await Timeout.seconds(delay)
		DirectNet.kick(peer_id)
	else:
		SteamLobby.kick_lobby_member(peer_id, delay)


func join_lobby(lobby_id: int):
	self.leave_lobby()
	SteamLobby.join_lobby(lobby_id)
	var result = await SteamLobby.lobby_joined
	var error = result[1]
	if error != null:
		return error
	else:
		ArenaContext.hosting = false
		ArenaContext.online = true

	return null


func request_slot(device: int, steam_id: int, steam_username: String):
	var next_player_index = get_next_available_player_index()
	Console.log("request slot", ArenaContext.match_data.player_slots, next_player_index)
	if next_player_index != null:
		add_player(
			{
				device = device,
				player_steam_id = steam_id,
				player_index = next_player_index,
				player_steam_username = steam_username,
			}
		)
		return true

	var is_local_player = steam_id == Steam.getSteamID()
	if not is_local_player:
		RPC.call_rpc_id(self, steam_id, "deny_slot")

	return false


func request_online_slot(device: int, steam_id: int, steam_username: String):
	requesting_slot = true
	RPC.call_rpc_host(self, "request_slot", [device, steam_id, steam_username])


func deny_slot():
	requesting_slot = false


func initialize_players():
	for slot in ArenaContext.match_data.player_slots:
		add_player(slot, false, false)


func add_player(
	slot: Dictionary,
	sync := true,
	add_to_match_data := true,
):
	Console.log("add player", slot, sync, add_to_match_data)
	if sync:
		RPC.call_rpc_clients(self, "add_player", [slot, false, true])

	var input = InputManager.get_player_input(slot.player_index)

	var is_local_player = slot.player_steam_id == Steam.getSteamID()
	if is_local_player:
		requesting_slot = false
		if slot.device == -1:
			# On phones device -1 is the touchscreen, not a keyboard + mouse.
			if Build.is_mobile:
				input.set_input_type(InputManager.InputType.TOUCH)
			else:
				input.set_input_type(InputManager.InputType.KEYBOARD_MOUSE)
		else:
			input.set_device_index(slot.device)

		if ArenaContext.online and not ArenaContext.hosting:
			input.set_input_mode(InputManager.InputMode.SYNCED_OUT)
	else:
		if ArenaContext.hosting:
			input.set_input_mode(InputManager.InputMode.SYNCED_IN)
		else:
			input.set_input_mode(InputManager.InputMode.DISABLED)

	Console.log("player input", input.input_mode, input.device_index, input.input_type)
	if add_to_match_data:
		ArenaContext.match_data.player_slots.append(slot)

	var sameClientPlayers = ArenaContext.match_data.player_slots.filter(
		func(s): return s.player_steam_id == slot.player_steam_id
	)

	if sameClientPlayers.size() > 1 and add_to_match_data:
		slot.player_steam_username += " (%s)" % str(sameClientPlayers.size())

	player_joined_slot.emit(slot)


func start_game(serialized_match_data, rng_seed := -1):
	if not ArenaContext.hosting:
		ArenaContext.match_data.parse(serialized_match_data)

	var player_slots = ArenaContext.match_data.player_slots

	if ArenaContext.hosting and player_slots.size() == 0:
		return

	if ArenaContext.hosting:
		rng_seed = randi()
		SteamLobby.set_lobby_joinable(false)
		ArenaContext.match_data.shuffle_player_positions()

		var slotted_clients = []
		for slot in player_slots:
			if not slotted_clients.has(slot.player_steam_id):
				slotted_clients.append(slot.player_steam_id)

		for peer_id in RPC.get_peers():
			if peer_id == RPC.get_peer_id():
				continue

			if slotted_clients.has(peer_id):
				RPC.call_rpc_id(
					self, peer_id, "start_game", [ArenaContext.match_data.serialize(), rng_seed]
				)
			else:
				RPC.call_rpc_id(self, peer_id, "kick_from_lobby", ["unslotted"])
				kick_peer(peer_id)

	Modal.close()
	Router.start_arena_game(player_slots)
	await Router.navigation_completed
	ArenaContext.seeded_rng = RandomNumberGenerator.new()
	ArenaContext.seeded_rng.seed = rng_seed


func leave_lobby():
	DirectNet.stop()
	SteamLobby.leave_lobby()
	RPC.set_host_id(-1)
	ArenaContext.online = false
	ArenaContext.match_data.player_slots = []


func kick_from_lobby(reason: String):
	if reason == "unslotted":
		Modal.show_message(
			{
				text = "The host started the game without you.",
				title = "Disconnected",
				allow_during_navigation = true
			}
		)
	elif reason == "timeout":
		Modal.show_message(
			{
				text = "You timed out from the game.",
				title = "Disconnected",
				allow_during_navigation = true
			}
		)

	Router.navigate_to_main_menu()


func _on_lobby_owner_changed(previous_owner: int, _new_owner: int):
	if previous_owner != Steam.getSteamID():
		Modal.show_message(
			{
				text = "The host left the game.",
				title = "Disconnected",
				allow_during_navigation = true
			}
		)
		Router.navigate_to_main_menu()


func _on_disconnected():
	Modal.show_message(
		{
			text = "You lost connection to the host.",
			title = "Disconnected",
			allow_during_navigation = true
		}
	)
	Router.navigate_to_main_menu()


func get_connected_peers():
	return SteamNetwork.get_peers().values()


func get_next_available_player_index():
	var available = range(0, MAX_PLAYERS)

	for slot in ArenaContext.match_data.player_slots:
		available.erase(slot.player_index)

	if available.size() > 0:
		return available[0]
	else:
		return null
