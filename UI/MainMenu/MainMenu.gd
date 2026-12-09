extends Control

@export var start_game_scene: PackedScene

@onready var wishlist_button: LinkButton = %Wishlist
@onready var menu_item_container: VBoxContainer = %MenuItemContainer
@onready var landing_screen: Control = %LandingScreen

var main_menu_song: SongResource = preload("res://Utilities/Music/Songs/MenuMusic.tres")
var menu_items: Array[Node]

var landing_screen_offset = Vector2(1000, 0)
var original_landing_screen_position

var menu_item_springs := []
var online_menu_spring = null

@onready var intro_animation_springs = [
	Spring.new(
		{
			start = %Background.position + Vector2(100, 0),
			target = %Background.position,
			animated_node = %Background,
			animated_prop = "position",
			damping = 50
		}
	),
	Spring.new(
		{
			start = Vector2.ONE * 0.5 * %Logo.scale.x,
			target = Vector2.ONE * %Logo.scale.x,
			stiffness = Vector2(200, 140),
			damping = Vector2(12, 8),
			delay = 0.75,
			animated_node = %Logo,
			animated_prop = "scale"
		}
	),
	Spring.new({animated_node = %Logo, animated_prop = "modulate:a", delay = 0.75}),
	(
		Spring
		. new(
			{
				animated_node = %MainDudes,
				animated_prop = "position",
				start = %MainDudes.position - Vector2(0, 2000),
				target = %MainDudes.position,
				stiffness = 100,
				damping = 14,
			}
		)
	),
	(
		Spring
		. new(
			{
				animated_node = %LeftDudes,
				animated_prop = "position",
				start = %LeftDudes.position + Vector2(0, 750),
				target = %LeftDudes.position,
				delay = 0.10,
				stiffness = 150,
				damping = 25,
			}
		)
	),
	(
		Spring
		. new(
			{
				animated_node = %RightDudes,
				animated_prop = "position",
				start = %RightDudes.position + Vector2(2500, 0),
				target = %RightDudes.position,
				delay = 0.20,
				stiffness = 250,
				damping = 30,
			}
		)
	),
	(
		Spring
		. new(
			{
				animated_node = %SlingshotDude,
				animated_prop = "position",
				start = %SlingshotDude.position + Vector2(1080, 1800),
				target = %SlingshotDude.position,
				delay = 0.65,
				stiffness = 250,
				damping = 35,
			}
		)
	),
]


# Called when the node enters the scene tree for the first time.
func _ready():
	set_version_label()

	original_landing_screen_position = landing_screen.position

	menu_items = menu_item_container.get_children() as Array[Node]
	menu_items.append_array(
		%OnlineMenuItems.get_children().filter(func(child): return child is LinkButton)
	)

	%Play.pressed.connect(_on_play_pressed)
	%SettingsLink.pressed.connect(_on_settings_pressed)
	%OnlineLink.pressed.connect(_on_online_pressed)
	%OnlineBack.pressed.connect(_on_online_back_pressed)
	%HostGame.pressed.connect(_on_host_game_pressed)
	%HostIp.pressed.connect(_on_host_ip_pressed)
	%JoinGame.pressed.connect(_on_join_game_pressed)
	%Exit.pressed.connect(_on_quit_pressed)
	%Wishlist.pressed.connect(_on_wishlist_pressed)
	%Feedback.pressed.connect(_on_feedback_pressed)
	%Credits.pressed.connect(_on_credits_pressed)

	%DiscordButton.pressed.connect(func(): OS.shell_open("https://discord.gg/MphgwFbYWM"))
	%TikTokButton.pressed.connect(func(): OS.shell_open("https://www.tiktok.com/@minmax_games"))

	if MusicManager.player.stream != main_menu_song.song_stream:
		MusicManager.play_song(main_menu_song)

	for item in menu_items:
		item.mouse_entered.connect(func(): _on_mouse_entered(item))

	animate_intro()
	animate_main_menu()

	# SteamLobby.check_command_line()


func _process(_delta):
	%LogoContainer.position.y = sin(Time.get_ticks_msec() / 500.) * 10


# Treat hover as focus to make hover/focus + controller more seamless
func _on_mouse_entered(item):
	item.call_deferred("grab_focus")


func animate_intro():
	await Timeout.seconds(0.25)
	for spring in intro_animation_springs:
		add_child(spring, true)


func animate_main_menu():
	var social_items = %Social.get_children()
	var animated_items = menu_items + social_items

	for spring in menu_item_springs:
		spring.queue_free()

	menu_item_springs.clear()

	menu_item_container.modulate.a = 0
	await Timeout.next_process_frame()

	menu_items[0].suppress_next_focus_sound = true
	menu_items[0].call_deferred("grab_focus")

	for i in animated_items.size() - social_items.size():
		var menu_item = animated_items[i]
		if menu_item is LinkButton:
			menu_item.set_focus_mode(FocusMode.FOCUS_ALL)

		menu_item_container.modulate.a = 1.0
		menu_item_springs.append(
			Spring.new(
				{
					add_to = self,
					animated_node = menu_item,
					animated_prop = "position:x",
					start = menu_item.position.x - landing_screen_offset.x,
					target = menu_item.position.x,
					delay = 0.065 * i + 0.25,
					damping = 18
				}
			)
		)


#	%Resolution.value = user_prefs.resolution
func set_version_label():
	%Version.text = Build.readable_version


func _on_quit_pressed():
	get_tree().root.propagate_notification(NOTIFICATION_WM_CLOSE_REQUEST)
	Steam.steamShutdown()
	await Timeout.seconds(0.1)
	get_tree().quit()


func _on_play_pressed():
	Router.navigate_to_lobby()


func _on_host_game_pressed():
	# Offline game: the Steam lobby is not used, so this works without internet.
	LobbyManager.start_offline_lobby()
	Router.navigate_to_lobby()


func _on_host_ip_pressed():
	# Host a game that other phones join by typing this device's IP
	if LobbyManager.start_direct_host():
		Router.navigate_to_lobby()


const IP_SAVE_PATH := "user://last_ip.txt"


func _on_join_game_pressed():
	_open_ip_dialog()


func _ip_button(text: String, color: Color) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(380, 130)
	button.add_theme_font_size_override("font_size", 64)
	button.add_theme_color_override("font_color", Color(0.15, 0.13, 0.1))
	for state in ["normal", "hover", "pressed", "focus"]:
		var box := StyleBoxFlat.new()
		box.bg_color = color.darkened(0.15) if state == "pressed" else color
		box.set_corner_radius_all(24)
		box.border_width_bottom = 10
		box.border_color = color.darkened(0.35)
		button.add_theme_stylebox_override(state, box)
	return button


func _open_ip_dialog():
	var layer := CanvasLayer.new()
	layer.layer = 50
	add_child(layer)

	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(center)

	var panel := PanelContainer.new()
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.839216, 0.831373, 0.760784, 1)
	panel_style.set_corner_radius_all(40)
	panel_style.set_content_margin_all(50)
	panel.add_theme_stylebox_override("panel", panel_style)
	center.add_child(panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 30)
	panel.add_child(box)

	var title := Label.new()
	title.text = "Join Game"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 96)
	title.add_theme_color_override("font_color", Color(0.15, 0.13, 0.1))
	box.add_child(title)

	var hint := Label.new()
	hint.text = "Type the host's IP address\n(shown in the host's lobby)"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 48)
	hint.add_theme_color_override("font_color", Color(0.3, 0.27, 0.22))
	box.add_child(hint)

	var edit := LineEdit.new()
	edit.placeholder_text = "192.168.1.5"
	edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	edit.custom_minimum_size = Vector2(900, 150)
	edit.add_theme_font_size_override("font_size", 90)
	edit.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_URL
	var edit_style := StyleBoxFlat.new()
	edit_style.bg_color = Color(1, 1, 1, 0.85)
	edit_style.set_corner_radius_all(24)
	edit.add_theme_stylebox_override("normal", edit_style)
	edit.add_theme_stylebox_override("focus", edit_style)
	edit.add_theme_color_override("font_color", Color(0.15, 0.13, 0.1))
	box.add_child(edit)
	if FileAccess.file_exists(IP_SAVE_PATH):
		edit.text = FileAccess.get_file_as_string(IP_SAVE_PATH).strip_edges()

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 40)
	box.add_child(row)

	var cancel := _ip_button("Cancel", Color(0.92, 0.55, 0.45))
	var join := _ip_button("Join", Color(0.55, 0.85, 0.5))
	row.add_child(cancel)
	row.add_child(join)

	var close := func(): layer.queue_free()
	var do_join := func():
		var ip := edit.text.strip_edges()
		if ip.is_empty():
			return
		var file := FileAccess.open(IP_SAVE_PATH, FileAccess.WRITE)
		if file:
			file.store_string(ip)
			file.close()
		layer.queue_free()
		LobbyManager.join_direct(ip)
	cancel.pressed.connect(close)
	join.pressed.connect(do_join)
	edit.text_submitted.connect(func(_t): do_join.call())
	edit.call_deferred("grab_focus")


func _on_wishlist_pressed():
	(
		OS
		. shell_open(
			"https://store.steampowered.com/app/2643290/Oblin_Party?utm_source=ingame&utm_campaign=mainmenu&utm_medium=app#game_area_purchase"
		)
	)


func _on_feedback_pressed():
	OS.shell_open("https://tally.so/r/317qB1")


func _on_settings_pressed():
	Modal.open_settings()


func _on_credits_pressed():
	Modal.open_credits()


func _on_online_pressed():
	%MainMenuContainer.hide()
	%OnlineContainer.show()
	%OnlineContainer.modulate.a = 0

	if online_menu_spring:
		online_menu_spring.queue_free()

	await Timeout.next_process_frame()

	online_menu_spring = (
		Spring
		. new(
			{
				add_to = self,
				animated_node = %OnlineContainer,
				animated_prop = "position",
				start = -landing_screen_offset,
				delay = 0.1,
				target = Vector2.ZERO,
			}
		)
	)

	await Timeout.seconds(0.1)
	%OnlineContainer.modulate.a = 1
	%HostGame.suppress_next_focus_sound = true
	%HostGame.call_deferred("grab_focus")


func _on_online_back_pressed():
	%MainMenuContainer.show()
	animate_main_menu()
	%OnlineContainer.hide()
