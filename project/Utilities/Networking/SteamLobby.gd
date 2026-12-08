# Based on https://github.com/JDare/GodotSteamHL/blob/master/steam_lobby.gd
extends Node

signal player_joined_lobby(steam_id)
signal player_left_lobby(steam_id)
signal lobby_created(lobby_id)
signal lobby_joined(lobby_id, error)
signal lobby_join_requested(lobby_id)
signal lobby_owner_changed(previous_owner, new_owner)
signal lobby_data_updated(steam_id)
signal chat_message_received(sender_steam_id, message)
signal disconnected

var _my_steam_id := 0
var _steam_lobby_id := 0
var _steam_lobby_host := 0
var _members = {}

var _loading = false

var command_line_checked := false


func _ready():
	_my_steam_id = Steam.getSteamID()
	if _my_steam_id == 0:
		push_warning("Unable to get steam id of user, check steam has been initialized first.")
		return
	Steam.lobby_created.connect(_on_lobby_created)
	Steam.lobby_joined.connect(_on_lobby_joined)
	Steam.lobby_chat_update.connect(_on_lobby_chat_update)
	Steam.lobby_message.connect(_on_lobby_message)
	Steam.lobby_data_update.connect(_on_lobby_data_update)
	Steam.lobby_invite.connect(_on_lobby_invite)
	Steam.join_requested.connect(_on_lobby_join_requested)
	Steam.p2p_session_connect_fail.connect(_on_p2p_session_connect_fail)


func get_lobby_id():
	return _steam_lobby_id


func in_lobby() -> bool:
	return not _steam_lobby_id == 0


func is_owner(steam_id = -1) -> bool:
	if get_lobby_owner() == null:
		return false
	if steam_id > 0:
		return get_lobby_owner() == steam_id
	return get_lobby_owner() == _my_steam_id


func get_lobby_owner():
	return Steam.getLobbyOwner(_steam_lobby_id)


func is_loading():
	return _loading


func create_lobby(lobby_type: int, max_players: int):
	if _loading:
		return
	_loading = true
	if _steam_lobby_id == 0:
		print("Trying to create lobby of type %s" % lobby_type)
		Steam.createLobby(lobby_type, max_players)


func join_lobby(lobby_id: int):
	if _loading:
		return
	_loading = true
	print("Trying to join lobby %s" % lobby_id)
	_members.clear()
	Steam.joinLobby(lobby_id)


func set_lobby_data(key: String, value: String):
	if _steam_lobby_id != 0:
		Steam.setLobbyData(_steam_lobby_id, key, value)


func get_lobby_data(key: String):
	if _steam_lobby_id != 0:
		return Steam.getLobbyData(_steam_lobby_id, key)

	return null


func set_lobby_joinable(joinable: bool):
	if _steam_lobby_id != 0:
		Steam.setLobbyJoinable(_steam_lobby_id, joinable)


func activate_invite_dialog():
	if _steam_lobby_id != 0:
		Steam.activateGameOverlayInviteDialog(_steam_lobby_id)


func kick_lobby_member(steam_id: int, timeout := 0.5):
	if _steam_lobby_id != 0:
		# Leave a little time for a last kick reason message to be sent before
		# terminating the connection
		await Timeout.seconds(timeout)
		player_left_lobby.emit(steam_id)


func leave_lobby():
	SteamNetwork.clear_node_path_cache()
	# If in a lobby, leave it
	if _steam_lobby_id != 0:
		print("Leaving Lobby %s" % _steam_lobby_id)
		# Send leave request to Steam
		Steam.leaveLobby(_steam_lobby_id)
		# Wipe the Steam lobby ID then display the default lobby ID and player list title
		_steam_lobby_id = 0
		# Close session with all users
		# This is a bit of a hack for now to keep SteamNetwork isolated
		for steam_id in _members.keys():
			var session_state = Steam.getP2PSessionState(steam_id)
			if session_state.has("connection_active") and session_state["connection_active"]:
				Steam.closeP2PSessionWithUser(steam_id)
		# Clear the local lobby list
		_members.clear()
		emit_signal("player_left_lobby", _my_steam_id)


func get_lobby_members() -> Dictionary:
	_update_lobby_members()
	return _members


func send_chat_message(message: String) -> bool:
	return Steam.sendLobbyChatMsg(_steam_lobby_id, message)


func _on_lobby_created(connection, lobby_id):
	print("Lobby Created called")
	_loading = false
	if connection == 1:
		_steam_lobby_id = lobby_id
		print("Created Steam Lobby with id: %s" % lobby_id)

		var relay = Steam.allowP2PPacketRelay(true)
		print("Relay configuration response: %s" % relay)

		emit_signal("lobby_created", lobby_id)
	else:
		push_error("Failed to create lobby: %s" % connection)


func _on_lobby_joined(lobby_id: int, _permissions, _locked: bool, response):
	var error = null
	match response:
		Steam.CHAT_ROOM_ENTER_RESPONSE_SUCCESS:
			Console.log("Joined lobby %s" % lobby_id)
		Steam.CHAT_ROOM_ENTER_RESPONSE_DOESNT_EXIST:
			error = "Lobby does not exist."
		Steam.CHAT_ROOM_ENTER_RESPONSE_NOT_ALLOWED:
			error = "You don't have permission to join this lobby."
		Steam.CHAT_ROOM_ENTER_RESPONSE_FULL:
			error = "Lobby is full."
		Steam.CHAT_ROOM_ENTER_RESPONSE_ERROR:
			error = "Unexpected error."
		Steam.CHAT_ROOM_ENTER_RESPONSE_BANNED:
			error = "You are banned from this lobby."
		Steam.CHAT_ROOM_ENTER_RESPONSE_LIMITED:
			error = "You don't have permission to join this lobby."
		Steam.CHAT_ROOM_ENTER_RESPONSE_MEMBER_BLOCKED_YOU:
			error = "A member in this lobby has blocked you."
		Steam.CHAT_ROOM_ENTER_RESPONSE_YOU_BLOCKED_MEMBER:
			error = "You have blocked a member in this lobby."
		_:
			error = "Unknown error (%s)." % response

	if error:
		Console.log("Failed to join lobby:", error)

	_loading = false
	_steam_lobby_id = lobby_id
	_update_lobby_members()
	emit_signal("lobby_joined", lobby_id, error)


func _on_lobby_join_requested(lobby_id: int, _friend_id):
	print("Attempting to join lobby %s from request" % lobby_id)
	# Attempt to join the lobby
	emit_signal("lobby_join_requested", lobby_id)


# join_lobby(lobby_id)


func _update_lobby_members():
	# Clear your previous lobby list
	_members.clear()

	_steam_lobby_host = Steam.getLobbyOwner(_steam_lobby_id)

	# Get the number of members from this lobby from Steam
	var num_members: int = Steam.getNumLobbyMembers(_steam_lobby_id)

	# Get the data of these players from Steam
	for member_index in range(0, num_members):
		# Get the member's Steam ID
		var member_steam_id = Steam.getLobbyMemberByIndex(_steam_lobby_id, member_index)

		# Get the member's Steam name
		var member_steam_name = Steam.getFriendPersonaName(member_steam_id)

		# Add them to the list
		_members[member_steam_id] = member_steam_name


func _on_lobby_invite(_inviter, _lobby, _game):
	pass


func _on_lobby_data_update(success, _lobby_id, member_id):
	if success:
		# check for host change
		var host = Steam.getLobbyOwner(_steam_lobby_id)
		if host != _steam_lobby_host and host > 0:
			_owner_changed(_steam_lobby_host, host)
			_steam_lobby_host = host
		emit_signal("lobby_data_updated", member_id)


#	print("Lobby Updated %s %s %s %s" % [success, lobby_id, member_id])


func _owner_changed(was_steam_id, now_steam_id):
	emit_signal("lobby_owner_changed", was_steam_id, now_steam_id)


func _on_lobby_message(result, sender_steam_id, message, chat_type):
	if result == 0:
		push_error("Received lobby message, but 0 bytes were retrieved!")
	match chat_type:
		Steam.CHAT_ENTRY_TYPE_CHAT_MSG:
			if not _members.has(sender_steam_id):
				push_error("Received a message from a user we dont have locally!")
			var profile_name = _members[sender_steam_id]
			emit_signal("chat_message_received", sender_steam_id, profile_name, message)
		_:
			push_warning("Unhandled chat message type received: %s" % chat_type)


func _on_lobby_chat_update(_lobby_id, changed_user_steam_id, user_made_change_steam_id, chat_state):
	match chat_state:
		Steam.CHAT_MEMBER_STATE_CHANGE_ENTERED:
			print("Player joined lobby %s" % changed_user_steam_id)
			emit_signal("player_joined_lobby", changed_user_steam_id)
		Steam.CHAT_MEMBER_STATE_CHANGE_LEFT:
			print("Player left the lobby %s" % changed_user_steam_id)
			emit_signal("player_left_lobby", changed_user_steam_id)
		Steam.CHAT_MEMBER_STATE_CHANGE_KICKED:
			print("Player %s was kicked by %s" % [changed_user_steam_id, user_made_change_steam_id])
			emit_signal("player_left_lobby", changed_user_steam_id)
		Steam.CHAT_MEMBER_STATE_CHANGE_BANNED:
			print("Player %s was banned by %s" % [changed_user_steam_id, user_made_change_steam_id])
			emit_signal("player_left_lobby", changed_user_steam_id)
		Steam.CHAT_MEMBER_STATE_CHANGE_DISCONNECTED:
			print("Player disconnected %s" % [changed_user_steam_id, user_made_change_steam_id])
			emit_signal("player_left_lobby", changed_user_steam_id)


func _on_p2p_session_connect_fail(steam_id: int, _session_error):
	if _my_steam_id == _steam_lobby_host:
		emit_signal("player_left_lobby", steam_id)
	else:
		emit_signal("disconnected")


func check_command_line():
	if command_line_checked:
		return
	var args = OS.get_cmdline_args()
	command_line_checked = true

	# There are arguments to process
	if args.size() > 0:
		var _lobby_invite_arg := false
		# Loop through them and get the useful ones
		for arg in args:
			# An invite argument was passed
			if _lobby_invite_arg:
				call_deferred("emit_signal", "lobby_join_requested", int(arg))

			# A Steam connection argument exists
			if arg == "+connect_lobby":
				_lobby_invite_arg = true


func _exit_tree():
	leave_lobby()
