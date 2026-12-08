extends Node2D

@onready var spike_ball = %SpikeBall
@onready var spike_ball_rope = %SpikeBallRope

@onready var planes = [%MainPlatform]

var spike_ball_spinning = false
var oblinterator_hit_count = 0
var direction
var torquing_towards_players = false

const DESIRED_TANGENTIAL_VELOCITY = 400.0
var current_tangential_velocity = 0.0


func _ready():
	spike_ball_rope.rope_end_detached.connect(_on_rope_end_detached)
	spike_ball.rb.receive_stuck.connect(_on_spike_ball_stuck)
	spike_ball.health_component.receive_damage.connect(_on_spike_ball_receive_damage)

	spike_ball.health_component.health_depleted.connect(_on_spike_ball_health_depleted)

	direction = 1 if randf() > 0.5 else -1

	spike_ball_rope.end_marker.global_position = spike_ball.global_position

	EventBus.character_died.connect(_on_character_death)
	spike_ball_spinning = true

	# await Timeout.seconds(1.5)
	create_tween().tween_property(
		self, "current_tangential_velocity", DESIRED_TANGENTIAL_VELOCITY, 1.5
	)


func _physics_process(delta):
	spin_ball(delta)

	if torquing_towards_players:
		pass


func spin_ball(delta):
	if not spike_ball_spinning:
		return

	var radius_vector = spike_ball.rb.global_position - spike_ball_rope.start_marker.global_position
	var current_velocity = spike_ball.rb.linear_velocity.dot(
		radius_vector.normalized().rotated(direction * PI / 2)
	)

	var velocity_difference = current_tangential_velocity - current_velocity
	var required_acceleration = velocity_difference / delta

	var force_direction = radius_vector.normalized().rotated(direction * PI / 2)

	var force_magnitude = 100 * spike_ball.rb.mass * required_acceleration

	if (
		force_direction.dot(Vector2.UP) > -0.5
		and spike_ball.rb.linear_velocity.length() < current_tangential_velocity
	):
		spike_ball.rb.apply_force(Vector2(1, 2.0) * force_direction * force_magnitude * delta)


func _on_spike_ball_stuck(_node):
	spike_ball_spinning = false


func _on_character_death(_character, reason):
	if spike_ball_spinning:
		spike_ball_rope.detach_ends(Rope.End.END)
		return

	if reason == Character.DeathReason.SPIKES:
		torque_towards_players()


func _on_rope_end_detached(_node, _end):
	torque_towards_players()


func _on_spike_ball_receive_damage(_damage: DamageEntity):
	if (
		spike_ball_spinning
		and spike_ball.health_component.get_health() <= spike_ball.health_component.max_health * .8
	):
		spike_ball_rope.detach_ends(Rope.End.END)
		return

func set_direction(_direction):
	direction = _direction
	spike_ball.rb.constant_torque = spike_ball.rb.mass * 50000 * direction


func torque_towards_players():
	torquing_towards_players = true

	spike_ball.health_component.max_health = 30
	spike_ball.health_component.reset_health()

	spike_ball_spinning = false
	var characters = get_tree().get_nodes_in_group("characters")

	# count how many characters are on each side of the spike_ball
	var left_count = 0
	var right_count = 0

	for character in characters:
		if character.dead:
			continue

		if character.body.global_position.x < spike_ball.global_position.x:
			left_count += 1
		else:
			right_count += 1

	var dir = 1.0 if left_count < right_count else -1.0

	set_direction(dir)

	
func _on_spike_ball_health_depleted():
	set_direction(-direction)
	spike_ball.health_component.reset_health()
	spike_ball.health_component.set_disabled(true)

	await Timeout.seconds(1.5)

	spike_ball.health_component.set_disabled(false)