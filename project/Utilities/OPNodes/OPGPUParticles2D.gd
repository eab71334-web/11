extends GPUParticles2D

class_name OPGPUParticles2D

var actual_amount := -1
var skip_next_set := false

@export var respect_particle_density_setting := true


func _ready():
	if respect_particle_density_setting:
		self.amount = self.amount
		if Settings.user_prefs.particle_density == 0:
			self.emitting = false


func _set(property, value):
	if not respect_particle_density_setting:
		return false

	if property == "emitting" and value == true and Settings.user_prefs.particle_density == 0:
		return true

	if property == "amount":
		if skip_next_set:
			skip_next_set = false
			return false
		else:
			skip_next_set = true
			self.amount = max(1, ceil(value * (Settings.user_prefs.particle_density / 100.0)))

		return true

	return false
