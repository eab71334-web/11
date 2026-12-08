extends Node

enum DamageType { BLUNT, SHARP, EXPLOSION, ENERGY, INSTANT_DEATH, GENERIC, NOT_SPECIFIED }


func get_health_component(body: Node):
	if body == null:
		print("no body?", body)
		return null

	if body.get("health_component") != null and body.health_component is HealthComponent:
		return body.health_component

	var parent

	if body.has_method("get_node_owner"):
		parent = body.get_node_owner()

	if parent == null or parent == body:
		return null

	return get_health_component(parent)


func apply_damage_to_health_component(health_component, damage_entity: DamageEntity):
	health_component.apply_damage(damage_entity)
	pass


# Tries to find a health component from a node
func apply_damage(damage_entity: DamageEntity):
	var health_component = get_health_component(damage_entity.target)

	if health_component == null:
		return

	apply_damage_to_health_component(health_component, damage_entity)
