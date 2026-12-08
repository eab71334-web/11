extends Node2D

class_name ExtendedNode2D

@export_group("Health")
@export var health_component: HealthComponent


func _physics_process(delta):
	if ArenaContext.hosting:
		_local_physics_process(delta)
	else:
		_synced_physics_process(delta)


func _local_physics_process(_delta):
	pass


func _synced_physics_process(_delta):
	pass
