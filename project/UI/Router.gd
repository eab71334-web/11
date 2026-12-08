extends Node

enum Route { MAIN_MENU, LOBBY, ARENA_GAME, DEMO_SCREEN, NOT_ASSIGNED }

var LobbyScene = preload("res://UI/Lobby/Lobby.tscn")
var MainMenuScene = preload("res://UI/MainMenu/MainMenu.tscn")
var LevelTransitionScene = preload("res://UI/LevelTransition/LevelTransition.tscn")
var ArenaLevelPlayer = preload("res://Gameplay/ArenaLevelPlayer/ArenaLevelPlayer.tscn")
var DemoOverScreen = load("res://UI/ThanksForPlayingDemo/ThanksForPlayingDemo.tscn")

@onready var active_scene = get_tree().current_scene
var navigating := false
var active_transition: LevelTransition
var transition_nonce := 0

signal transition_screen_covered
signal navigation_completed(route: Route)


func navigate_to_lobby():
	navigate_to_scene(LobbyScene, Route.LOBBY)


func navigate_to_main_menu():
	navigate_to_scene(MainMenuScene, Route.MAIN_MENU)

	LobbyManager.leave_lobby()
	await navigation_completed
	InputManager.reset()
	if is_instance_valid(ArenaContext.arena):
		ArenaContext.arena.destroy()
	ArenaContext.hosting = true


func navigate_to_demo_over_screen():
	navigate_to_scene(DemoOverScreen, Route.DEMO_SCREEN)
	await navigation_completed

	if is_instance_valid(ArenaContext.arena):
		ArenaContext.arena.destroy()


func start_arena_game(player_slots):
	ArenaContext.match_data.player_slots = player_slots
	navigate_to_scene(ArenaLevelPlayer, Route.ARENA_GAME)
	await navigation_completed
	if is_instance_valid(ArenaContext.arena):
		ArenaContext.arena.destroy()


func navigate_to_scene(scene: PackedScene, route: Route = Route.NOT_ASSIGNED):
	if navigating:
		return

	start_transition()

	await transition_screen_covered

	navigation_completed.emit(route)
	replace_scene(scene.instantiate())
	finish_transition()


func navigate_to_scene_instance(scene: Node, route: Route = Route.NOT_ASSIGNED):
	if navigating:
		return

	start_transition()

	await transition_screen_covered

	navigation_completed.emit(route)
	replace_scene(scene)
	finish_transition()


func replace_scene(new_scene: Node):
	active_scene.queue_free()
	active_scene = new_scene
	await Timeout.next_process_frame()
	get_parent().add_child(active_scene, true)


func start_transition():
	navigating = true
	if active_transition:
		active_transition.queue_free()
	active_transition = LevelTransitionScene.instantiate()
	get_parent().add_child(active_transition, true)
	await active_transition.screen_covered
	transition_screen_covered.emit()


func finish_transition():
	if not active_transition:
		return

	navigating = false
	active_transition.transition_out()
	transition_nonce += 1
	var prev_nonce = transition_nonce
	await active_transition.completed
	if not prev_nonce == transition_nonce:
		return

	active_transition.queue_free()
	active_transition = null
