extends Node2D

class_name ExplosionEffect

enum ExplosionType {
	EXPLOSION,
	SLAM,
}

const CIRCLE_EFFECT_DURATION = 0.5

var shaded_particle_texture = preload(
	"res://Effects/Particles/Sprites/ConfettiParticleSheetShaded.png"
)

@export var explosion_sound = default_explosion_sound
@export var explosion_type: ExplosionType = ExplosionType.EXPLOSION

@onready var default_explosion_sound = $ExplosionSound
@onready var explosion_circle = $ExplosionCircle
@onready var confetti_particles = $ConfettiParticles
@onready var slam_particles = $SlamParticles

var active_particle_effect: GPUParticles2D

var time := 0.0

signal finished


func _ready():
	initialize_active_particle_effect()

	active_particle_effect.emitting = true
	ArenaContext.particle_canvas.register_particle_system(self, "active_particle_effect")

	# We need to do this so that particle parameters stay unique to this instance
	active_particle_effect.process_material = active_particle_effect.process_material.duplicate()

	if explosion_type == ExplosionType.EXPLOSION:
		explosion_sound.pitch_scale = 1.0 + randf_range(-0.3, 0.3)

	if explosion_sound != null:
		explosion_sound.play()

	destroy_after_lifetime()


func set_power(power: float):
	# factors are based on the default particle settings:
	# initial_velocity_min = 160
	# initial_velocity_max = 720
	if explosion_type == ExplosionType.EXPLOSION:
		active_particle_effect.process_material.initial_velocity_min = 100 + power * .53
		active_particle_effect.process_material.initial_velocity_max = min(900, 350 + power * 2.4)


func set_radius(radius: float):
	explosion_circle.size = Vector2(radius * 2, radius * 2)
	explosion_circle.position = -explosion_circle.size * Vector2.ONE / 2
	explosion_circle.material.set_shader_parameter("size", int(radius * 2))

	if explosion_type == ExplosionType.EXPLOSION:
		# amount should be proportional to the radius
		active_particle_effect.amount = max(20, min(100, int(radius * 1)))


func set_directed(direction: Vector2):
	if explosion_type == ExplosionType.EXPLOSION:
		active_particle_effect.process_material.direction = Vector3(direction.x, direction.y, 0)
		active_particle_effect.process_material.spread = 25
		active_particle_effect.amount = 100
		active_particle_effect.process_material.initial_velocity_min = 500
		active_particle_effect.process_material.initial_velocity_max = 1250


func set_explosion_sound(sound: AudioStreamPlayer2D):
	explosion_sound = sound


func initialize_active_particle_effect():
	match self.explosion_type:
		ExplosionType.EXPLOSION:
			active_particle_effect = confetti_particles
		ExplosionType.SLAM:
			active_particle_effect = slam_particles


func set_explosion_type(type: ExplosionType):
	self.explosion_type = type


func set_shade(shade: Color):
	if explosion_type == ExplosionType.EXPLOSION:
		active_particle_effect.texture = shaded_particle_texture

	active_particle_effect.process_material.color = shade
	var circle_color = Color(shade)
	circle_color.a = 0.27
	explosion_circle.material.set_shader_parameter("color", circle_color)


func _process(delta):
	time += delta
	explosion_circle.material.set_shader_parameter("time", time * 1 / CIRCLE_EFFECT_DURATION)


func destroy_after_lifetime():
	await Timeout.seconds(active_particle_effect.lifetime)
	destroy()


func destroy():
	ArenaContext.particle_canvas.unregister_particle_system(self, "active_particle_effect")
	finished.emit()
	self.queue_free()
