extends Node2D

@onready var body = $ExtendedRigidBody2D
@onready var target_particles = $ConfettiParticles
@onready var sprite = $ExtendedRigidBody2D/ImpactSquash/Sprite2D
@onready var target_break_sound: AudioStreamPlayer2D = $AudioStreamPlayer2D

signal target_destroyed

# change this when we have hp system
var oblinterator_hp = 3

var destroyed = false


# Called when the node enters the scene tree for the first time.
func _ready():
	ZIndex.set_layer(self, ZIndex.OBJECT)

	Groups.add_node_to_group(self, Groups.get_target_practice_group())

	ArenaContext.background_shadow_canvas.add_shadow_node(sprite)
	ArenaContext.particle_canvas.register_particle_system(self, "target_particles")

	# body.receive_punch.connect(_on_punched)
	body.receive_impact.connect(_on_impact)
	body.health_component.health_depleted.connect(destroy)
	body.health_component.receive_damage.connect(_on_damage_received)


func destroy():
	if destroyed:
		return

	target_particles.emitting = true
	target_break_sound.play()
	body.visible = false
	destroyed = true
	await Timeout.seconds(0.2)

	Groups.remove_node_from_group(self, Groups.get_target_practice_group())
	self.target_destroyed.emit()
	body.receive_oblinterator_beam.disconnect(_on_oblinterator_beam)
	ArenaContext.background_shadow_canvas.remove_shadow_node(sprite)
	body.destroy()
	call_deferred("queue_free")


func _on_punched(_velocity: Vector2, _power: float, _by: Character):
	destroy()


func _on_oblinterator_beam():
	oblinterator_hp -= 1

	if oblinterator_hp <= 0:
		destroy()


func _on_explosion():
	destroy()


func _on_impact(impacts):
	for impact in impacts:
		var vel
		# heavier object require less velocity to break:
		vel = 500000 / (impact.object.mass * 3)

		if impact.velocity.length_squared() > vel:
			# apply impulse from normal

			if impact.object is Hand:
				return
				print("hand impact")

			impact.object.apply_impulse(-impact.normal * impact.velocity.length() * 10)
			destroy()
			break


func _on_damage_received(damage: DamageEntity):
	print("damage taken")
