extends Node2D

class_name ArenaLevel

@export var collision_shape_canvas: CollisionShapeCanvas
## Defaults to EliminationGameMode
@export var game_mode: GameMode

@onready var background_shadow_canvas: BackgroundShadowCanvas = $BackgroundShadowCanvas
@onready var particle_canvas: ParticleCanvas = $ParticleCanvas
@onready var background = $Background
@onready var global_light: PointLight2D = $GlobalLight
@onready var fanfare: Fanfare = $Fanfare
@onready var color_palette = $ColorPalette
@onready var state_sync_manager: StateSyncManager = $StateSyncManager

var elimination_game_mode = preload("res://Gameplay/GameModes/EliminationGameMode.tscn")
var deathmatch_game_mode = preload("res://Gameplay/GameModes/DeathmatchGameMode.tscn")

var camera: ArenaCamera
var game_bounds: GameBounds

var active_palette: ColorPalette = null

# We oversize the background to allow camera shake without showing the edges
const BACKGROUND_OVERSIZE = 150


func _ready():
	RPC.register_method(self, "end", RPC.RELIABLE)

	ArenaContext.state_sync_manager = state_sync_manager
	state_sync_manager.set_node_path_root(get_parent().get_path())

	for child in get_children():
		if child is GameBounds:
			game_bounds = child
		elif child is ArenaCamera:
			camera = child

	ArenaContext.arena = self

	assert(game_bounds, "GameBounds not added")
	assert(camera, "ArenaCamera not added")

	if game_mode == null:
		if ArenaContext.match_data.game_mode == MatchData.GameModes.DEATHMATCH:
			game_mode = deathmatch_game_mode.instantiate() as DeathmatchGameMode
			add_child(game_mode, true)
		else:
			game_mode = elimination_game_mode.instantiate() as EliminationGameMode
			add_child(game_mode, true)

	assert(game_mode, "GameMode not set")

	game_mode.setup()

	var rect = game_bounds.get_rect()
	background_shadow_canvas.setup(rect.position, rect.size)
	particle_canvas.setup(rect.position, rect.size)
	camera.setup(rect.position, rect.size)

	global_light.setup(rect.position, rect.size)

	var oversized_rect = rect.grow(BACKGROUND_OVERSIZE)
	var oversized_rect_position = oversized_rect.position

	active_palette = game_mode.choose_palette(color_palette)
	background.setup(oversized_rect_position, oversized_rect.size, active_palette)

	if collision_shape_canvas and not collision_shape_canvas.manual_setup:
		collision_shape_canvas.setup(active_palette)

	Audio.reset()
	EventBus.arena_ready.emit()


func end(winner_player_index: int):
	RPC.call_rpc_clients(self, "end", [winner_player_index])
	var winner = (
		get_tree()
		. get_nodes_in_group("characters")
		. filter(func(c): return c.player_index == winner_player_index)[0]
	)

	camera.zoom_and_follow(winner.body)

	await Timeout.seconds(0.15)

	var camera_rect: Rect2 = camera.get_rect()

	var left_bound = game_bounds.get_rect().position.x
	var right_bound = left_bound + game_bounds.get_rect().size.x

	var confetti_points = [
		camera_rect.position + Vector2(0, 300),
		camera_rect.position + Vector2(camera_rect.size.x, 300)
	]

	# Adjust for camera limits
	if confetti_points[0].x <= left_bound + 10:
		confetti_points[0] += Vector2.LEFT * 75
	if confetti_points[1].x >= right_bound - 10:
		confetti_points[1] += Vector2.RIGHT * 75

	(
		fanfare
		. set_confetti_points(
			confetti_points[0],
			confetti_points[1],
		)
	)

	fanfare.play()

	EventBus.arena_ended.emit(winner)


func get_character_by_index(player_index: int) -> Character:
	return (
		get_tree()
		. get_nodes_in_group("characters")
		. filter(func(c): return c.player_index == player_index)
		. pop_front()
	)


func destroy():
	EventBus.emit_signal("before_arena_destroyed")

	game_mode.teardown()
	ArenaContext.arena = null
	self.get_parent().queue_free()


static func arena_ready():
	if ArenaContext.arena:
		return

	await EventBus.arena_ready
	return
