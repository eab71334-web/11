extends Control
@onready var fanfare: Fanfare = $Fanfare
@onready var game_bounds: GameBounds = $GameBounds
@onready var particle_canvas: ParticleCanvas = $ParticleCanvas
@onready var confetti_particles = $ConfettiParticles
@onready var confetti_left = $ConfettiLeft
@onready var confetti_right = $ConfettiRight

@onready var menu_item_container: VBoxContainer = %MenuItemContainer

@onready var background: Control = $Background

var menu_items: Array[Node]
var menu_item_springs := []

var main_menu_song: SongResource = preload("res://Utilities/Music/Songs/MenuMusic.tres")

const HOLD_MENU_TIME = 6.0


func _ready():
	RPC.register_method(self, "go_to_lobby", RPC.RELIABLE)
	InputManager.disable_all_local_inputs()
	menu_items = menu_item_container.get_children() as Array[Node]

	MusicManager.fade_out()

	var old_pos = %ThankYouLabel.position
	%ThankYouLabel.position = Vector2(0, -1400)
	%ThankYouLabel.modulate.a = 0

	var winner = ArenaContext.match_data.player_data.get(
		ArenaContext.match_data.winner_of_last_round
	)

	if winner:
		%Congrats.position = Vector2(0, -1200)
		%Congrats.modulate.a = 0
		%Congrats.text = (
			"%s won!"
			% (
				winner.player_steam_username
				if ArenaContext.online
				else "Player %s" % str(winner.player_index + 1)
			)
		)

	%Wishlist.pressed.connect(_on_wishlist_pressed)
	%Feedback.pressed.connect(_on_feedback_pressed)
	%Play.pressed.connect(_on_play_pressed)
	%Exit.pressed.connect(_on_exit_pressed)

	if WindowManager.get_aspect_ratio() < (16.0 / 9.0):
		%Images.global_position += Vector2(0, 300)

	for item in menu_items:
		item.mouse_entered.connect(func(): _on_mouse_entered(item))

	var springs = [
		Spring.new(
			{
				start = Vector2.ONE * 0.0 * %Logo.scale.x,
				target = Vector2.ONE * %Logo.scale.x,
				stiffness = Vector2(200, 140),
				damping = Vector2(12, 8),
				delay = 1.9,
				animated_node = %Logo,
				animated_prop = "scale"
			}
		),
		Spring.new(
			{
				start = %Images.global_position + Vector2(0, 600),
				target = %Images.global_position,
				stiffness = 100,
				damping = 14,
				delay = 0.5,
				animated_node = %Images,
				animated_prop = "global_position"
			}
		),
		Spring.new(
			{
				start = old_pos + Vector2(0, -1400),
				target = old_pos,
				stiffness = 100,
				damping = 8,
				delay = 1.9,
				animated_node = %ThankYouLabel,
				animated_prop = "position"
			}
		),
		Spring.new(
			{
				start = old_pos + Vector2(0, 600),
				target = old_pos,
				stiffness = 100,
				damping = 8,
				delay = 0,
				animated_node = %Congrats,
				animated_prop = "position"
			}
		),
	]

	for spring in springs:
		add_child(spring)

	animate_menu()

	var rect = game_bounds.get_rect()

	particle_canvas.setup(rect.position, rect.size)

	confetti_particles.emitting = false

	ArenaContext.particle_canvas.register_particle_system(self, "confetti_particles")
	ArenaContext.particle_canvas.register_particle_system(self, "confetti_left")
	ArenaContext.particle_canvas.register_particle_system(self, "confetti_right")

	await Timeout.next_process_frame()

	%ThankYouLabel.position += Vector2(0, -1400)
	%ThankYouLabel.modulate.a = 1

	%Congrats.position += Vector2(0, -1200)
	%Congrats.modulate.a = 1

	Timeout.seconds(1.6).connect(
		func(): springs[3].set_target(%Congrats.position + Vector2(0, 1600))
	)

	Timeout.seconds(HOLD_MENU_TIME).connect(
		func(): springs[2].set_target(%ThankYouLabel.position + Vector2(0, -1400))
	)

	await Timeout.seconds(2.4)
	shoot_confetti()

	await Timeout.seconds(2.0)

	MusicManager.play_song(main_menu_song)


# Treat hover as focus to make hover/focus + controller more seamless
func _on_mouse_entered(item):
	item.call_deferred("grab_focus")


func animate_menu():
	menu_item_container.modulate.a = 0
	await Timeout.next_process_frame()

	var animated_items = menu_items

	for i in animated_items.size():
		var menu_item = animated_items[i]
		if menu_item is LinkButton:
			menu_item.disabled = true
			menu_item.set_focus_mode(FocusMode.FOCUS_ALL)

		menu_item_container.modulate.a = 1.0
		menu_item_springs.append(
			Spring.new(
				{
					add_to = self,
					animated_node = menu_item,
					animated_prop = "position:y",
					start = menu_item.position.y + 1600,
					target = menu_item.position.y,
					delay = 0.065 * i + HOLD_MENU_TIME,
					damping = 18
				}
			)
		)

	await Timeout.seconds(HOLD_MENU_TIME)

	var focus_index = 0 if ArenaContext.hosting else 1
	menu_items[focus_index].suppress_next_focus_sound = true
	menu_items[focus_index].call_deferred("grab_focus")

	for item in menu_items:
		item.disabled = false

	if not ArenaContext.hosting:
		menu_items[0].disabled = true
		menu_items[0].make_unselectable()


func shoot_confetti():
	confetti_particles.emitting = true
	confetti_left.emitting = true
	confetti_right.emitting = true


func _process(_delta):
	%LogoContainer.position.y = sin(Time.get_ticks_msec() / 500.) * 10


func _on_wishlist_pressed():
	(
		OS
		. shell_open(
			"https://store.steampowered.com/app/2643290/Oblin_Party?utm_source=ingame&utm_campaign=mainmenu&utm_medium=app#game_area_purchase"
		)
	)


func _on_play_pressed():
	go_to_lobby(ArenaContext.match_data.serialize())


func _on_exit_pressed():
	InputManager.reset()
	LobbyManager.leave_lobby()
	Router.navigate_to_main_menu()
	await Router.navigation_completed
	ArenaContext.hosting = true


func go_to_lobby(serialized_match_data: Dictionary):
	RPC.call_rpc_clients(self, "go_to_lobby", [serialized_match_data])

	if ArenaContext.hosting:
		SteamLobby.set_lobby_joinable(true)
	else:
		ArenaContext.match_data.parse(serialized_match_data)

	InputManager.restore_all_inputs()
	var lobby_scene = Router.LobbyScene.instantiate()
	Router.navigate_to_scene_instance(lobby_scene)


func _on_feedback_pressed():
	OS.shell_open("https://tally.so/r/317qB1")
