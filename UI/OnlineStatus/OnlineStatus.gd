extends CanvasLayer

var OnlinePlayerNameScene = preload("res://UI/OnlineStatus/OnlinePlayerName.tscn")

@onready
var connection_problem_animation_player := %ConnectionProblemAnimationPlayer as AnimationPlayer

var bad_connection_time := 0.0
var good_connection_time := 0.0
var showing_connection_problem := false


func _ready():
	update_ping()
	update_players()
	update_connection_problem()

	LobbyManager.player_joined_slot.connect(func(_slot): update_players())
	LobbyManager.player_left_slot.connect(func(_slot): update_players())
	LobbyManager.created_lobby.connect(func(): update_players())
	LobbyManager.joined_lobby.connect(func(): update_players())
	SteamLobby.player_joined_lobby.connect(func(_steam_id): update_players())
	SteamLobby.player_left_lobby.connect(func(_steam_id): update_players())


func update_ping():
	if ArenaContext.hosting:
		return

	var ping = RPC.get_ping_ms()
	%PingLabel.show()
	%PingLabel.text = (
		"%s ms"
		% [
			str(RPC.get_ping_ms()),
		]
	)
	if ping > 120:
		%PingLabel.modulate = Color("E85586")
	elif ping > 60:
		%PingLabel.modulate = Color("FCD570")
	else:
		%PingLabel.modulate = Color.WHITE

	await Timeout.seconds(0.1)
	update_ping()


func update_players():
	if not ArenaContext.online:
		return

	for child in %PlayerNameList.get_children():
		child.queue_free()

	var slots = ArenaContext.match_data.player_slots.duplicate()
	slots.sort_custom(func(a, b): return a.player_index < b.player_index)

	for slot in slots:
		var player_name = OnlinePlayerNameScene.instantiate()
		player_name.player_name = slot.player_steam_username
		player_name.is_host = slot.player_steam_id == RPC.host_id
		player_name.color = Character.FILL_COLORS[slot.player_index]
		player_name.player_steam_id = slot.player_steam_id
		%PlayerNameList.add_child(player_name, true)

	for peer in LobbyManager.get_connected_peers():
		if slots.any(func(slot): return slot.player_steam_id == peer.steam_id):
			continue

		var player_name = OnlinePlayerNameScene.instantiate()
		player_name.player_name = Steam.getFriendPersonaName(peer.steam_id)
		player_name.is_host = peer.host
		player_name.color = Color("dcd9c4")
		player_name.player_steam_id = peer.steam_id
		%PlayerNameList.add_child(player_name, true)


func update_connection_problem():
	if (
		ArenaContext.state_sync_manager
		and is_instance_valid(ArenaContext.state_sync_manager)
		and not ArenaContext.hosting
	):
		var delay = ArenaContext.state_sync_manager.get_delay()
		if delay < 0:
			good_connection_time = 0.0
			bad_connection_time += 0.1
		else:
			good_connection_time += 0.1
			bad_connection_time = 0.0

		if bad_connection_time > 0.3 and not showing_connection_problem:
			showing_connection_problem = true
			connection_problem_animation_player.play("blink")
		elif good_connection_time > 1.0 and showing_connection_problem:
			connection_problem_animation_player.play("RESET")
			showing_connection_problem = false

	await Timeout.seconds(0.1)
	update_connection_problem()
