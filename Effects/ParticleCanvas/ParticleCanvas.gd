extends Node2D

class_name ParticleCanvas

@onready var subview = $SubViewport
@onready var node_container = $SubViewport/NodeContainer
@onready var shadow_texture = $ShadowTexture
@onready var particle_texture = $ParticleTexture

var occluders: Array[Dictionary] = []
var particle_systems: Array[Dictionary] = []


func _ready():
	ArenaContext.particle_canvas = self


func setup(pos, size):
	ZIndex.set_layer(shadow_texture, ZIndex.BACKGROUND_SHADOW)
	ZIndex.set_layer(particle_texture, ZIndex.PARTICLES)

	self.global_position = pos
	node_container.position = -pos
	subview.size = size


func _process(_delta):
	shadow_texture.position = Gravity.get_animated_vector().rotated(-PI / 4) * 15

	process_registered_particle_systems(_delta)
	update_occluders()


func add_particles(particles: GPUParticles2D, destroy_after_lifetime := true):
	node_container.add_child(particles, true)
	if destroy_after_lifetime:
		await Timeout.seconds(particles.lifetime + 0.5)
		particles.queue_free()


func add_node(node: Node2D):
	node_container.add_child(node, true)


func process_registered_particle_systems(_delta):
	for particle_system in particle_systems:
		# check if the particle system is still in the scene
		if not particle_system["clone"]:
			particle_systems.erase(particle_system)
			continue

		if not particle_system["particle_system"]:
			particle_systems.erase(particle_system)
			continue

		particle_system["clone"].global_rotation = (
			particle_system["particle_system"].global_rotation
		)
		particle_system["clone"].global_position = (
			node_container.position + particle_system["particle_system"].global_position
		)


func register_particle_system(parent: Node, variable_name: String):
	var particle_system = parent.get(variable_name)
	var clone = particle_system.duplicate()
	var was_emitting = particle_system.emitting

	particle_systems.append(
		{
			clone = clone,
			particle_system = particle_system,
			parent = parent,
			variable_name = variable_name
		}
	)

	parent.set(variable_name, clone)

	particle_system.set_process(false)
	particle_system.emitting = false
	particle_system.visible = false

	node_container.add_child(clone, true)

	if was_emitting:
		# We need to re-set the emitting property after duplication, for some reason
		clone.emitting = false
		await Timeout.next_physics_frame()
		if is_instance_valid(clone):
			clone.emitting = true


func unregister_particle_system(parent: Node, variable_name: String):
	var particle_system = parent.get(variable_name)
	var particle_system_to_remove = (
		particle_systems.filter(func(p): return p.clone == particle_system).pop_front()
	)

	if particle_system_to_remove:
		parent.set(variable_name, particle_system_to_remove.particle_system)
		particle_system_to_remove.clone.queue_free()
		particle_systems.erase(particle_system_to_remove)


func register_occluder(occluder: ParticleOccluder):
	var clone = occluder.duplicate()
	clone.cloned = true

	node_container.add_child(clone, true)
	occluders.append({source = occluder, clone = clone})


func unregister_occluder(occluder: ParticleOccluder):
	var occluder_to_remove = occluders.filter(func(o): return o.source == occluder).pop_front()
	if occluder_to_remove:
		node_container.remove_child(occluder_to_remove.clone)
		occluders.erase(occluder_to_remove)


func update_occluders():
	for occluder in occluders:
		if not occluder.source:
			occluders.erase(occluder)
			continue

		occluder.clone.global_position = occluder.source.global_position - self.global_position
		occluder.clone.global_rotation = occluder.source.global_rotation
		occluder.clone.global_scale = occluder.source.global_scale
