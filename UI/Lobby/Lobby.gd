extends Node2D

var local_joined_devices = []
var ui_player_card_nodes = []
var keyboard_mouse_joined := false
var input_disabled := false

var LobbyPlayerCardScene = preload("res://UI/Lobby/LobbyPlayerCard.tscn")
var ArenaLevelPlayer = preload("res://Gameplay/ArenaLevelPlayer/ArenaLevelPlayer.tscn")
var LevelTransitionScene = preload("res://UI/LevelTransition/LevelTransition.tscn")

var players_holding_rope_with_both_hands = []

@onready var slingshot_tutorial := %SlingshotTutorial as Node2D
@onready var slingshot_rope := %SlingshotRope as Rope

@onready var control_prompts = {
	controller =
	[
		%BackPromptController,
		%LobbySettingsPromptController,
		%ViewControlsPromptController,
		%StartGamePromptController,
		%SlingshotPromptController,
	],
	keyboard =
	[
		%BackPromptKeyboard,
		%LobbySettingsPromptKeyboard,
		%ViewControlsPromptKeyboard,
		%StartGamePromptKeyboard,
		%SlingshotPromptKeyboard,
	]
}

@onready var tutorial_spring = Spring.new(
	{
		target = 0.0,
		add_to = self,
		animated_node = slingshot_tutorial,
		animated_prop = "self_modulate:a",
		damping = 25,
		synced = true
	}
)


func _ready():
	InputManager.reset()

	if Build.is_mobile:
		var pinput: PlayerInput = InputManager.get_player_input(0)
		pinput.set_input_type(InputManager.InputType.TOUCH)
		var touch_layer = preload("res://UI/TouchControls/TouchControls.gd").new()
		add_child(touch_layer)
		touch_layer.bind_player_input(pinput)

	%StartGame.pressed.connect(before_start_game)
	%ViewControls.pressed.connect(view_controls)
	%LobbySettings.pressed.connect(open_lobby_settings)

	slingshot_rope.rope_grabbed.connect(_on_slingshot_rope_grabbed)
	slingshot_rope.rope_released.connect(_on_slingshot_rope_released)

	%Back.pressed.connect(_on_back_pressed)
	Modal.closed.connect(_on_modal_closed)
	Modal.opened.connect(_on_modal_opened)

	for i in range(LobbyManager.MAX_PLAYERS):
		var player_card = LobbyPlayerCardScene.instantiate()

		%PlayerCardContainer.add_child(player_card)
		player_card.get_node("%PlayerNumberLabel").text = "P%s" % (i + 1)
		player_card.get_node("%PlayerNumberLabel").set_meta(
			"player_color", Character.FILL_COLORS[i]
		)
		if i == 0:
			player_card.get_node("%PlayerNumberLabel").modulate = Character.FILL_COLORS[i]
		else:
			player_card.get_node("%PlayerNumberLabel").modulate = Color("#999")
			player_card.get_node("%JoinInfo").hide()

		player_card.modulate = Color(1, 1, 1, 0)
		ui_player_card_nodes.append(player_card)

	if ArenaContext.online and not ArenaContext.hosting:
		%LobbySettings.disabled = true
		%LobbySettingsContainer.hide()
		%StartGame.disabled = true
		%StartGameContainer.hide()

	animate_player_cards()

	LobbyManager.player_joined_slot.connect(create_player)
	LobbyManager.player_left_slot.connect(remove_player)
	LobbyManager.initialize_players()

	if Build.is_mobile and (ArenaContext.hosting or ArenaContext.online):
		_auto_join_touch_player()

	if DirectNet.active and DirectNet.hosting:
		_show_host_ip()


# On phones the touchscreen player joins by itself (a tap-to-join gesture can't reach this
# node because the lobby UI consumes touches). Controllers can still join with the A button.
func _auto_join_touch_player():
	await Timeout.seconds(0.8)  # let the player cards finish animating in
	if not is_inside_tree() or LobbyManager.requesting_slot:
		return

	var steam_id = Steam.getSteamID()
	var already_joined = ArenaContext.match_data.player_slots.any(
		func(slot): return slot.device == -1 and slot.player_steam_id == steam_id
	)
	if not already_joined:
		if ArenaContext.hosting:
			LobbyManager.request_slot(-1, steam_id, Steam.getPersonaName())
		else:
			# A joining phone must ask the host for its slot (host decides the player number)
			LobbyManager.request_online_slot(-1, steam_id, Steam.getPersonaName())


# Shows the address other phones must type in "Join Game"
func _show_host_ip():
	var ips := DirectNet.local_ips()
	var label := Label.new()
	label.text = "Friends: Join Game > IP\n%s" % (ips[0] if not ips.is_empty() else "no Wi-Fi found")
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 56)
	label.add_theme_color_override("font_color", Color.WHITE)
	label.add_theme_color_override("font_outline_color", Color(0.1, 0.1, 0.1))
	label.add_theme_constant_override("outline_size", 14)
	label.position = Vector2(560, 20)
	var layer := CanvasLayer.new()
	layer.layer = 2
	layer.add_child(label)
	add_child(layer)


func animate_player_cards():
	await Timeout.seconds(0.2)
	for i in ui_player_card_nodes.size():
		var player_card = ui_player_card_nodes[i]

		Spring.new(
			{
				add_to = self,
				animated_node = player_card,
				animated_prop = "position",
				start = player_card.position - Vector2(0, 100),
				target = player_card.position,
				damping = 12,
				delay = i * 0.025,
				auto_destroy = true
			}
		)

		Spring.new(
			{
				add_to = self,
				animated_node = player_card,
				animated_prop = "modulate:a",
				start = 0,
				target = 1,
				delay = i * 0.05,
				damping = 40,
				stiffness = 300,
				auto_destroy = true
			}
		)


func _unhandled_input(event):
	if input_disabled:
		return

	var touch_join: bool = event is InputEventScreenTouch and event.pressed
	if not event is InputEventKey and not event is InputEventJoypadButton and not touch_join:
		return

	if (touch_join or Input.is_action_just_pressed("JUMP")) and not LobbyManager.requesting_slot:
		var device = event.device if event is InputEventJoypadButton else -1
		var steam_id = Steam.getSteamID()
		var is_joined = ArenaContext.match_data.player_slots.any(
			func(slot): return slot.device == device and slot.player_steam_id == steam_id
		)

		if is_joined:
			return

		if ArenaContext.hosting:
			LobbyManager.request_slot(device, steam_id, Steam.getPersonaName())
		else:
			LobbyManager.request_online_slot(device, steam_id, Steam.getPersonaName())


func create_player(slot: Dictionary):
	var is_local_player = slot.player_steam_id == Steam.getSteamID()
	if is_local_player:
		local_joined_devices.append(slot.device)

	var player_card = ui_player_card_nodes[slot.player_index]
	if is_local_player:
		if slot.device == -1:
			if Build.is_mobile:
				# The touchscreen takes the "keyboard" slot: don't show keyboard hints.
				keyboard_mouse_joined = true
			else:
				switch_to_keyboard_control_prompts()

	player_card.get_node("JoinPanel").modulate.a = 0

	var screen_size = %UIContainer.size
	var spawn_pos = (
		(
			((-screen_size / 2) + player_card.get_node("%PlayerNumberLabel").global_position)
			# Magic numbers to get player number to align
			+ Vector2(33, 309)
		)
		/ %ArenaCamera.zoom
	)

	%LobbyGameMode.spawn_player(slot.player_index, spawn_pos)

	if ArenaContext.match_data.player_slots.size() < LobbyManager.MAX_PLAYERS:
		var next_player_card = ui_player_card_nodes[LobbyManager.get_next_available_player_index()]

		next_player_card.get_node("%JoinInfo").show()
		next_player_card.get_node("%PlayerNumberLabel").modulate = (
			next_player_card.get_node("%PlayerNumberLabel").get_meta("player_color")
		)

		if keyboard_mouse_joined:
			next_player_card.get_node("%Slash").hide()
			next_player_card.get_node("%KeyboardPrompt").hide()

	if ArenaContext.hosting and is_local_player:
		%StartGame.disabled = false
		%StartGame.modulate = Color.WHITE
		%StartGamePromptController.enable()
		%StartGamePromptKeyboard.enable()


func remove_player(slot):
	ui_player_card_nodes[slot.player_index].get_node("JoinPanel").modulate.a = 1
	%LobbyGameMode.despawn_player(slot.player_index)


func before_start_game():
	var player_slots = ArenaContext.match_data.player_slots
	var serialized_match_data = ArenaContext.match_data.serialize()

	if ArenaContext.hosting and player_slots.size() == 1:
		InputManager.disable_all_local_inputs()
		input_disabled = true
		%Back.disabled = true

		var response = await Modal.open_play_solo().action_taken

		if (
			response[0] == Modal.ModalAction.CONFIRM
			and response[1] == Modal.ModalContent.START_SOLO_GAME_CONFIRMATION
		):
			LobbyManager.start_game(serialized_match_data)

		await Timeout.next_physics_frame()
		InputManager.restore_all_inputs()
		%Back.disabled = false
		%StartGame.disabled = false
		input_disabled = false

		return
	else:
		LobbyManager.start_game(serialized_match_data)


func kick_from_lobby(reason: String):
	if reason == "unslotted":
		Modal.show_message(
			{text = "The host started the game without you.", title = "Disconnected"}
		)

	go_back()


func view_controls():
	if Modal.current_content == Modal.ModalContent.CONTROLS:
		Modal.close()
		return

	Modal.open_controls(false)
	%Back.disabled = true


func open_lobby_settings():
	if Modal.current_content == Modal.ModalContent.LOBBY_SETTINGS:
		Modal.close()
		return

	Modal.open_lobby_settings()


func _on_back_pressed():
	var response = await Modal.open_leave_lobby_confirmation().action_taken

	if response[0] == Modal.ModalAction.CONFIRM:
		go_back()


func go_back():
	%Back.disabled = true
	Router.navigate_to_main_menu()


func can_start_game():
	return ArenaContext.match_data.player_slots.size() >= 1


func switch_to_keyboard_control_prompts():
	for prompt in control_prompts.controller:
		prompt.hide()

	for prompt in control_prompts.keyboard:
		prompt.show()


func _on_modal_closed(_content):
	await Timeout.next_physics_frame()

	%Back.disabled = false
	input_disabled = false
	InputManager.restore_all_inputs()

	if can_start_game():
		%StartGame.disabled = false
		%StartGamePromptController.enable()
		%StartGamePromptKeyboard.enable()


func _on_modal_opened(_content):
	%Back.disabled = true
	input_disabled = true
	%StartGame.disabled = true

	InputManager.disable_all_local_inputs()
	%StartGamePromptController.disable()
	%StartGamePromptKeyboard.disable()


func _on_slingshot_rope_grabbed(node, character, _hand):
	var is_held_by_both_hands = node.held_by(character.player_index, "BOTH")

	if is_held_by_both_hands:
		slingshot_tutorial.show()
		tutorial_spring.set_target(1.0)
		players_holding_rope_with_both_hands.append(character.player_index)


func _on_slingshot_rope_released(_node, character, _hand):
	players_holding_rope_with_both_hands.erase(character.player_index)

	if players_holding_rope_with_both_hands.size() == 0:
		# slingshot_tutorial.hide()
		tutorial_spring.set_target(0.0)
