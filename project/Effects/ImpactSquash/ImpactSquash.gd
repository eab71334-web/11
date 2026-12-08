extends Node2D

class_name ImpactSquash

var IMPACT_THRESHOLD = 300
var SQUASH_COOLDOWN = 0.15

@export var parent_body: ExtendedRigidBody2D
@export var offset_radius := 30
@export var max_squash = 0.15
@export var skew_damping := 0.0
@export var impact_divider := 2000

var impact_spring: Spring = Spring.new(
	{
		add_to = self,
		start = Vector2.ONE,
		target = Vector2.ONE,
		damping = Vector2(25, 20),
		stiffness = Vector2(170, 250)
	}
)

var squashing := false
var squash_impulse: Vector2
var squash_offset: Vector2


func _ready():
	name = "ImpactSquash"
	assert(
		parent_body.contact_monitor and parent_body.max_contacts_reported > 0,
		(
			"ImpactSquash: parent_body must have contact_monitor = true and max_contacts_reported > 0. Check the parameters for "
			+ parent_body.name
		)
	)

	RPC.register_method(self, "squash", RPC.UNRELIABLE)

	if ArenaContext.hosting:
		parent_body.receive_impact.connect(_on_impact)


func _process(_delta):
	if squash_impulse:
		var t := Transform2D()
		var squash_angle = squash_impulse.angle_to(Vector2.DOWN)
		t = (
			t
			. translated(squash_offset)
			. rotated(squash_angle)
			. scaled(impact_spring.get_value())
			. rotated(-squash_angle)
			. translated(-squash_offset)
		)
		self.transform = t


func _on_impact(impacts):
	if squashing:
		return

	var max_impulse = Vector2.ZERO

	# Filter out impacts that are in the same direction as current movement,
	# mostly relevant for making the player body not squash all the time when running on ground.
	var relevant_impacts = impacts.filter(
		func(imp): return (
			parent_body.linear_velocity.length_squared() < 1000
			or imp.velocity.normalized().dot(parent_body.linear_velocity.normalized()) < 0.75
		)
	)
	for impact in relevant_impacts:
		if impact.velocity.length_squared() > max_impulse.length_squared():
			max_impulse = impact.velocity

	if max_impulse.length() > IMPACT_THRESHOLD:
		squash(max_impulse)


func squash(impulse: Vector2, offset: Variant = null):
	RPC.call_rpc_clients(self, "squash", [impulse, offset])

	squashing = true
	squash_impulse = (-impulse).rotated(-parent_body.rotation)
	squash_offset = impulse.limit_length(offset_radius) if offset == null else offset as Vector2
	var skew_ratio = abs(sin(squash_impulse.angle_to(Vector2.RIGHT) * 2))
	var intensity = (
		clamp(impulse.length() * 1 / impact_divider, 0, max_squash)
		* (1 - skew_ratio * skew_damping)
	)
	impact_spring.add_velocity(Vector2(intensity, -intensity))
	await Timeout.seconds(SQUASH_COOLDOWN)
	squashing = false
