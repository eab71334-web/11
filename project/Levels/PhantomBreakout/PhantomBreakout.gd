extends Node2D

# var columns = 4.0
# var rows = 6.0

var phantom_platform_scene = preload(
	"res://Levels/FallingPlatforms/Platform/PhantomPlatform/PhantomPlatform.tscn"
)

const X_MIN = -950
const X_MAX = 950

const COLUMN_MIN = 4
const COLUMN_MAX = 6

const ROW_MIN = 4
const ROW_MAX = 6

const RESPAWN_TIME = 5.0


# Called when the node enters the scene tree for the first time.
func _ready():
	if ArenaContext.hosting:
		var columns = float(randi_range(COLUMN_MIN, COLUMN_MAX))
		var rows = float(randi_range(ROW_MIN, ROW_MAX))

		create_platforms(columns, rows)


func create_platform(coords: Vector2, width):
	var platform = phantom_platform_scene.instantiate()
	platform.global_position = coords
	platform.platform_vanished.connect(
		func(): respawn_platform(
			{width = platform.width, height = platform.radius, coords = coords}
		)
	)

	platform.time_to_activate = 2.5
	platform.width = width
	RPC.synced_add_child(ArenaContext.arena, platform, ["width", "time_to_activate"])


func create_platforms(columns, rows):
	for x in range(columns):
		for y in range(rows):
			var even = y % 2 == 0
			var coords = Vector2(lerp(X_MIN, X_MAX, x / columns), lerp(-600, 250, y / rows))
			# columns plus gap
			var width = (abs(X_MIN) + abs(X_MAX)) / columns - 50.0

			coords.x += width / 2 if even else 0

			create_platform(coords, width)


func respawn_platform(params := {}, timeout = RESPAWN_TIME):
	if not ArenaContext.hosting:
		return

	var width = params.get("width", 0)
	var height = params.get("height", 0)
	var coords = params.get("coords", Vector2.ZERO)

	await Timeout.seconds(timeout)

	# Let's shape cast and see if anything is blocking the way.
	# If not, spawn a new platfrom in the same spot
	var space_state = get_world_2d().direct_space_state
	var shape_rid = PhysicsServer2D.rectangle_shape_create()

	PhysicsServer2D.shape_set_data(shape_rid, Vector2(width / 2 + 20, height / 2 + 20))

	var query = PhysicsShapeQueryParameters2D.new()
	query.shape_rid = shape_rid
	query.transform.origin = Vector2(coords)

	var result = space_state.intersect_shape(query)

	if result.is_empty():
		create_platform(coords, width)
	else:
		respawn_platform(params, .5)
