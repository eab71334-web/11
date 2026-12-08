extends OPGPUParticles2D


func _ready():
	super._ready()
	self.process_material = self.process_material.duplicate()
