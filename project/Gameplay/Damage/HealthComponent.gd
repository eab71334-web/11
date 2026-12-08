extends Node
class_name HealthComponent

signal receive_damage(damage: DamageEntity)
signal health_changed(new_health: float, old_health: float)
signal health_depleted
signal health_disabled_changed(new_disabled: bool)

var registered_callbacks: Array[Callable] = []
var silent = false

@export var max_health := 100.0
## Seconds without taking damage until health goes back to max, 0 to disable.
@export var regeneration_timeout := 0.0

## Useful if you want to trigger damage events, but don't care about health going to 0.
@export var infinite_health := false

@onready var regen_timer := Timer.new()
@onready var _health: float = max_health:
	set(value):
		if value != _health and not silent:
			health_changed.emit(value, _health)
		_health = value
	get:
		return _health

var _disabled: bool = false:
	set(value):
		if value != _disabled:
			_disabled = value
			health_disabled_changed.emit(_disabled)
	get:
		return _disabled

enum CallbackEvents {
	BEFORE_APPLY_DAMAGE,
	# BEFORE_HEALTH_CHANGED,
	# BEFORE_HEALTH_DEPLETED,
	# BEFORE_HEALTH_DISABLED_CHANGED
}

var callbacks = {
	CallbackEvents.BEFORE_APPLY_DAMAGE: [],
	# Events.BEFORE_HEALTH_CHANGED: [],
	# Events.BEFORE_HEALTH_DEPLETED: [],
	# Events.BEFORE_HEALTH_DISABLED_CHANGED: []
}


func _ready():
	regen_timer.timeout.connect(_on_regen_timer_timeout)
	add_child(regen_timer)


func register_callback(event: CallbackEvents, callback: Callable):
	callbacks[event].append(callback)


func unregister_callback(event: CallbackEvents, callback: Callable):
	callbacks[event].erase(callback)


func get_health_percentage() -> float:
	return _health / max_health


func apply_damage(damage_entity: DamageEntity):
	var damage = damage_entity.damage
	var damage_type = damage_entity.damage_type

	if _disabled:
		return

	# Just an idea, not sure if it's a good one.
	# Use it to cancel out damage (by returning false) or change data before it's applied.
	for callback in callbacks[CallbackEvents.BEFORE_APPLY_DAMAGE]:
		var result = callback.call(damage, damage_type, self)

		if result is bool and result == false:
			print("Callback returned false, stopping damage propagation")
			return

	if not infinite_health and _health <= 0:
		# print("Health is already depleted, can't apply damage")
		return

	_health = max(0, _health - damage) if not infinite_health else _health - damage

	receive_damage.emit(damage_entity)

	if not infinite_health and _health <= 0:
		health_depleted.emit()
		regen_timer.stop()
	else:
		if regeneration_timeout > 0:
			regen_timer.start(regeneration_timeout)


func set_health(new_health: float, _silent = false):
	silent = _silent
	_health = max(0, new_health)
	silent = false


func get_health() -> float:
	return _health


func reset_health():
	_health = max_health


func set_disabled(new_disabled: bool):
	_disabled = new_disabled


func get_disabled() -> bool:
	return _disabled


func _on_regen_timer_timeout():
	reset_health()
