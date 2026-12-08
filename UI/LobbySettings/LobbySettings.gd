extends VBoxContainer


func _ready():
	%RoundsSlider.call_deferred("grab_focus")

	%RoundsSlider.value_changed.connect(_on_rounds_slider_changed)
	%PlayOnline.toggled.connect(_on_play_online_toggled)
	%InviteFriends.pressed.connect(invite_friend)

	%DeathmatchCheckBox.pressed.connect(func(): set_game_mode(MatchData.GameModes.DEATHMATCH))
	%EliminationCheckBox.pressed.connect(func(): set_game_mode(MatchData.GameModes.ELIMINATION))

	var is_online = ArenaContext.online or LobbyManager.creating_lobby
	%OnlineSection.visible = is_online
	%PlayOnline.set_pressed_no_signal(is_online)
	%RoundsSlider.set_value(ArenaContext.match_data.num_rounds)
	set_game_mode(ArenaContext.match_data.game_mode)


func _on_rounds_slider_changed(value: int):
	%RoundsValueLabel.text = str(value)
	ArenaContext.match_data.num_rounds = value


func _on_play_online_toggled(toggled_on: bool):
	if toggled_on:
		start_lobby()
	else:
		close_lobby()


func set_game_mode(game_mode: MatchData.GameModes):
	ArenaContext.match_data.game_mode = game_mode
	if game_mode == MatchData.GameModes.DEATHMATCH:
		%DeathmatchCheckBox.button_pressed = true
		%DeathmatchInfo.visible = true
		%EliminationInfo.visible = false
	else:
		%EliminationCheckBox.button_pressed = true
		%DeathmatchInfo.visible = false
		%EliminationInfo.visible = true


func start_lobby():
	%PlayOnline.disabled = true
	%OnlineSpinner.start()

	await LobbyManager.start_lobby()

	%OnlineSpinner.stop()
	%OnlineSection.visible = true
	%PlayOnline.disabled = false


func close_lobby():
	%OnlineSection.visible = false
	LobbyManager.leave_lobby()


func invite_friend():
	SteamLobby.activate_invite_dialog()
