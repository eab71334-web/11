extends Camera2D

class_name ArenaCamera

var shake_spring: Spring = Spring.new(
	{add_to = self, start = Vector2.ZERO, target = Vector2.ZERO, damping = 10, stiffness = 200}
)
var zoom_spring: Spring = Spring.new(
	{add_to = self, start = 0.0, target = 0.0, damping = 30, stiffness = 150}
)

var time_since_last_shake: float = INF
var follow_node: Node2D = null
var zoom_completed := false
var limits: Array[int] = []

const FOLLOW_NODE_OFFSET = Vector2(0, -100)


func _ready():
	ArenaContext.explosion_manager.exploded.connect(_on_explosion)


func setup(arena_position, arena_size):
	limits = [
		arena_position.x,
		arena_position.y,
		arena_position.x + arena_size.x,
		arena_position.y + arena_size.y
	]
	self.limit_left = limits[0]
	self.limit_top = limits[1]
	self.limit_right = limits[2]
	self.limit_bottom = limits[3]


func _process(delta):
	time_since_last_shake += delta
	self.offset = shake_spring.value

	var prev_zoom = self.zoom.x
	var next_zoom = zoom_spring.get_value()
	var zoom_change = next_zoom - prev_zoom

	if follow_node != null:
		if next_zoom > 3.9:
			self.drag_horizontal_enabled = true
			self.drag_vertical_enabled = true
			self.position_smoothing_enabled = true
			self.global_position = follow_node.global_position + FOLLOW_NODE_OFFSET
		else:
			var clamped_follow_node_position = follow_node.global_position.clamp(
				Vector2(limits[0], limits[1]), Vector2(limits[2], limits[3])
			)
			var zoom_pos = (
				(clamped_follow_node_position - self.global_position + FOLLOW_NODE_OFFSET)
				* prev_zoom
			)
			self.global_position += Vector2(
				zoom_pos.x * zoom_change / next_zoom, zoom_pos.y * zoom_change / next_zoom
			)

	if next_zoom != 0:
		self.zoom = Vector2.ONE * next_zoom


func _on_explosion(explosion: Dictionary):
	shake((self.global_position - explosion.position).normalized(), explosion.power / 7.5)


func shake(direction, intensity):
	if not Settings.user_prefs.screenshake:
		return

	shake_spring.add_velocity(direction * intensity)
	time_since_last_shake = 0


func get_rect() -> Rect2:
	var size = get_viewport_rect().size / self.zoom
	return Rect2(get_target_position() - size / 2, size)


func zoom_and_follow(node: Node2D):
	follow_node = node

	self.process_callback = Camera2D.CAMERA2D_PROCESS_PHYSICS

	zoom_spring.skip_to(self.zoom.x)
	zoom_spring.set_target(4.0)
