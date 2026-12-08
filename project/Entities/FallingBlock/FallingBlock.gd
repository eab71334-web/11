extends StaticBody2D

@onready var area = $Area2D
@onready var platform = $CollisionShape2D

@export var fuse_time = 0.75

var fuse_started = false
var polygon: Polygon2D
var opacity = 1
var curr_fuse_time = 0


# Called when the node enters the scene tree for the first time.
func _ready():
	area.body_entered.connect(_on_area_entered)

	pass  # Replace with function body.


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta):
	if fuse_started:
		curr_fuse_time += delta
	if fuse_started and polygon is Polygon2D:
		opacity = 1 - curr_fuse_time / fuse_time
		polygon.color = Color(Color.FLORAL_WHITE, opacity)

	pass


func start_fuse():
	fuse_started = true
	polygon = platform.get_child(0)

	await Timeout.seconds(fuse_time)
	platform.disabled = true

	await Timeout.seconds(0.1)
	call_deferred("queue_free")


func _on_area_entered(body):
	if body is StaticBody2D:
		return

	start_fuse()
