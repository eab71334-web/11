extends ExtendedNode2D

@onready var kill_area = %KillArea
@onready var rb = $Body
@onready var eyes: Node2D = %Eyes
@onready var mouth: Node2D = %Mouth
@onready var face = %Face

var eyes_spring: Spring
var mouth_spring: Spring
var face_position_spring: Spring = (
	Spring
	. new(
		{
			add_to = self,
			start = Vector2.ZERO,
			target = Vector2.ZERO,
		}
	)
)

var bodies_in_killing_area := []
var time_since_last_damage_tick := 999.0

const DAMAGE_TICK_COOLDOWN_S = .250


# TODO: Make the ball look at the player, and changing faces
func _ready():
	ZIndex.set_layer(self, ZIndex.ROPE, 1)

	eyes_spring = Spring.new(
		{add_to = self, start = Vector2.ZERO, target = Vector2.ZERO, stiffness = 225}
	)

	mouth_spring = (
		Spring
		. new(
			{
				add_to = self,
				start = Vector2.ZERO,
				target = Vector2.ZERO,
				stiffness = 120,
				damping = 18,
			}
		)
	)

	rb.node_owner = self

	mouth.modulate = Color(0, 0, 0, 1.0)
	eyes.modulate = Color(0, 0, 0, 1.0)

	kill_area.body_entered.connect(_on_kill_body_entered)
	kill_area.body_exited.connect(_on_kill_body_exited)


func _process(delta):
	eyes.position = eyes_spring.get_value()
	mouth.position = mouth_spring.get_value()
	face.position = face_position_spring.get_value()

	face.rotation = -rb.rotation

	time_since_last_damage_tick += delta

	if time_since_last_damage_tick > DAMAGE_TICK_COOLDOWN_S:
		time_since_last_damage_tick = 0
		for body in bodies_in_killing_area:
			if is_instance_valid(body) == false:
				bodies_in_killing_area.erase(body)
				continue

			var damage_entity = (
				DamageEntity
				. new(
					{
						damage = 5.0,
						target = body,
						source_object = self,
						damage_type = Damage.DamageType.SHARP,
					}
				)
			)

			Damage.apply_damage(damage_entity)

			if body is RigidBody2D:
				if body.linear_velocity.length() < 100:
					body.apply_force(
						(
							rb.linear_velocity.normalized().rotated(
								-sign(rb.linear_velocity.x) * PI / 4
							)
							* 100000000.0
							* delta
						)
					)
				body.apply_torque(-sign(rb.linear_velocity.x) * 100000000.0 * delta)


func _physics_process(_delta):
	eyes_spring.set_target(
		(rb.linear_velocity * Vector2(1, -1) / 10.0).limit_length(5.0) * Vector2(1, 0.5)
	)
	mouth_spring.set_target(
		(rb.linear_velocity * Vector2(1, -1) / 10.0).limit_length(5.0) * Vector2(1, 0.75)
	)


func _on_kill_body_exited(body):
	await Timeout.seconds(.1)
	bodies_in_killing_area.erase(body)


func _on_kill_body_entered(body):
	if body == rb:
		return

	bodies_in_killing_area.append(body)

	var damage_entity = (
		DamageEntity
		. new(
			{
				damage = 1.0,
				target = body,
				source = rb,
				damage_type = Damage.DamageType.SHARP,
			}
		)
	)

	Damage.apply_damage(damage_entity)

	if body.get_parent() is Character:
		var v = rb.global_position - body.global_position

		var edge_normal = v.normalized().rotated(PI / 2)

		(
			body
			. get_parent()
			. die(
				{
					reason = Character.DeathReason.SPIKES,
					edge_normal = v.normalized(),
				}
			)
		)

		rb.add_collision_exception_with(body)

		frown()


func get_body():
	return rb


func frown():
	mouth_spring.set_target(Vector2(mouth.scale.x, -1 * abs(mouth.scale.y)))


func smile():
	mouth_spring.set_target(Vector2(mouth.scale.x, abs(mouth.scale.y)))


func face_look_at(angle, distance = randf_range(0, 12.0)):
	face_position_spring.set_target(Vector2.UP.rotated(angle) * distance)
