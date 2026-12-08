extends Node2D

class_name ExplosionManager

@export var ExplosionScene: PackedScene

signal exploded(explosion: Dictionary)

const MAX_IMPULSE_POWER = 5 * 10 ** 3

var time_since_last_explosion = 0.0
var chain_explosion_counter = 0

var semi_tone = 1.0 / 12.0

var minor_third = semi_tone * 3.0
var major_third = semi_tone * 4.0

var major_scale = [0, 2, 4, 5, 7, 9, 11, 12]


func _ready():
	RPC.register_method(self, "create_explosion", RPC.RELIABLE)

	ZIndex.set_layer(self, ZIndex.EXPLOSION)
	ArenaContext.explosion_manager = self


func _process(delta):
	time_since_last_explosion += delta


func get_chain_explosion_pitch_increase():
	var pitch_increase = 0.0

	for i in range(chain_explosion_counter):
		if i == 0:
			continue

		var pitch = minor_third if i % 2 == 0 else major_third
		pitch_increase += pitch

	return pitch_increase


func explode_at(opts := {}):
	var pos: Vector2 = opts.get("position")
	var radius: int = opts.get("radius", 300)
	var power: int = opts.get("power", 300)
	var apply_damage: bool = opts.get("apply_damage", true)
	var uniform_power: bool = opts.get("uniform_power", true)
	var direction: Vector2 = opts.get("direction", Vector2.ZERO).normalized()
	var shade: Variant = opts.get("shade", null)
	var source_object: Node = opts.get("source_object", null)
	var source_character: Node = opts.get("source_character", null)
	var immune_characters: Array = opts.get("immune_characters", [])
	var explosion_sound = opts.get("explosion_sound", null)
	var damage_override: int = opts.get("damage_override", -1)
	var explosion_type = opts.get("explosion_type", null)
	var excluded_rids = opts.get("excluded_rids", [])
	var character_impulse_override = opts.get("character_impulse_override", null)
	var silent = opts.get("silent", false)

	if ArenaContext.hosting:
		var has_damage_taken_this_explosion = {}
		var collisions = CollisionCheck.circle(
			pos, radius, ["Collidable", "Explodable", "Player Body", "Grabbable"], excluded_rids
		)

		explosion_sound = (
			Audio.sfx.BOINK
			if explosion_sound == null and explosion_type == ExplosionEffect.ExplosionType.SLAM
			else explosion_sound
		)

		for collision in collisions:
			var body = collision.collider
			var explosion_vector = body.global_position - pos
			var distance = explosion_vector.length()
			var impact = {
				"direction": explosion_vector.normalized(),
				"distance": distance,
			}
			var max_power = power * 10 ** 4
			# TODO: Change the distance power calculation here
			var total_power = (
				max_power / 300.0 if uniform_power else min(max_power / distance, MAX_IMPULSE_POWER)
			)
			var impulse = (
				impact["direction"] * total_power
				if direction == Vector2.ZERO
				else direction * total_power
			)

			var closest_ray = null
			var impulse_offset = Vector2.ZERO

			var num_raycasts = 12
			# raycast in a circle around the explosion to check where to apply the impulse
			if direction == Vector2.ZERO:
				for i in range(num_raycasts):
					var angle = explosion_vector.angle() + 2 * PI * i / num_raycasts
					var ray_direction = Vector2(cos(angle), sin(angle))
					var result = CollisionCheck.ray(
						pos, pos + ray_direction * radius, ["Collidable"], excluded_rids
					)

					if not result.is_empty():
						if result.collider == body:
							var length = (result.position - pos).length()
							if closest_ray == null or length < closest_ray["length"]:
								closest_ray = {
									"length": length,
									"result": result,
									"ray_direction": ray_direction,
								}

								# This is close enough, we don't need more raycasts
								if length < 15:
									break

			if closest_ray:
				impulse_offset = closest_ray.result.position - body.global_position
				# DebugCanvas.debug_point(closest_ray.result.position, Color.BLUE)
				# DebugCanvas.debug_line([pos, closest_ray.result.position], Color.PURPLE)

			var parent = body.get_parent()
			var damage = int(power * 10 ** 2 / distance)
			var damage_target = null

			if parent is Character and not has_damage_taken_this_explosion.has(parent):
				var character := parent as Character
				has_damage_taken_this_explosion[character] = true
				if not immune_characters.has(character):
					damage_target = character
				if character.dead:
					impulse *= 0.55

				if character_impulse_override:
					character_impulse_override.call(character, impulse, impact["direction"])
				else:
					character.set_velocity(impulse / 1.25, 0.25)

			elif apply_damage and not has_damage_taken_this_explosion.has(body.get_path()):
				damage_target = body
				has_damage_taken_this_explosion[body.get_path()] = true

			if damage_target:
				var damage_entity = (
					DamageEntity
					. new(
						{
							target = damage_target,
							source_object =
							source_object if is_instance_valid(source_object) else self,
							source_character = source_character,
							damage = damage if damage_override == -1 else damage_override,
							damage_type = Damage.DamageType.EXPLOSION,
						}
					)
				)

				if apply_damage:
					Damage.apply_damage(damage_entity)

			if body is ExtendedRigidBody2D:
				body.set_damaging_time(0.5)
				impulse *= max(0, body.explosion_power_multiplier)

			if body is RigidBody2D and not parent is Character:
				# DebugCanvas.debug_point(body.global_position + impulse_offset, Color.RED)
				body.apply_impulse(impulse, impulse_offset)

	create_explosion(pos, radius, power, direction, shade, explosion_sound, silent, explosion_type)


func create_explosion(
	pos: Vector2,
	radius: float,
	power: float,
	direction: Vector2,
	shade: Variant,
	explosion_sound,
	silent: bool,
	explosion_type
):
	RPC.call_rpc_clients(
		self,
		"create_explosion",
		[pos, radius, power, direction, shade, explosion_sound, silent, explosion_type]
	)

	if time_since_last_explosion > 1.0:
		chain_explosion_counter = 1
	else:
		chain_explosion_counter += 1

	time_since_last_explosion = 0.0
	(
		exploded
		. emit(
			{
				"position": pos,
				"radius": radius,
				"power": power,
			}
		)
	)

	var explosion = ExplosionScene.instantiate()

	# Consider playing the sound from this manager instead of the explosion effect
	if explosion_sound != null and explosion_sound is Audio.sfx:
		explosion.set_explosion_sound(Audio.get_fx_source(explosion_sound))

	if explosion_type != null:
		explosion.set_explosion_type(explosion_type)

	if silent == true:
		explosion.set_explosion_sound(null)

	add_child(explosion, true)
	explosion.set_power(power)
	explosion.set_radius(radius)

	if direction != Vector2.ZERO:
		explosion.set_directed(direction)
	if shade:
		explosion.set_shade(shade)

	explosion.global_position = pos

	var characters = Groups.get_characters_from_group()

	for character in characters:
		var distance = (character.global_position - pos).length()
		var rumble_amount = Math.remap_clamped(500 - distance, 0, 500, 0.1, 1.0)
		character.input.start_joy_vibration(rumble_amount, rumble_amount, 0.1)
