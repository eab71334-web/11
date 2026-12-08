extends ExtendedNode2D

var RopeScene = preload("res://Entities/Rope/Rope.tscn")
var ItemSpawnPointScene = preload("res://Entities/ItemSpawnPoint/ItemSpawnPoint.tscn")

signal deflated
signal deflation_started

const ROPE_LENGTH := 100
const ITEM_MASS_FORCE_MULTIPLIER := 1250
const DEFAULT_ASCENDING_FORCE := Vector2(0, -62500)
const DEFAULT_DESCENDING_FORCE := Vector2(0, -40000)

const DEFLATION_TIME := 10

@onready var body := $Body as ExtendedRigidBody2D
@onready var neck := $Neck as ExtendedRigidBody2D
@onready var body_sprite := $Body/Sprite2D as Sprite2D
@onready var neck_sprite := $Neck/Sprite2D as Sprite2D
@onready var body_collision_shape := $Body/CollisionShape2D as CollisionShape2D
@onready var animation_player := $AnimationPlayer as AnimationPlayer
@onready var blink_animation_player := $BlinkAnimationPlayer as AnimationPlayer
@onready var fizzle_particles := %FizzleParticles as GPUParticles2D

@export var descending := false
@export var spawnable_items_override: Array[ItemSpawnEntry] = []

var has_item = true

var rope: Rope = null
var default_force := Vector2.ZERO

var attached_item_default_angular_damp := 0.0
var attached_item: ExtendedRigidBody2D = null
var attached_item_pin_joint: PinJoint2D = null

var has_detached = false
var deflating = false
var is_deflated = false
var default_scale = Vector2.ONE * 0.5
var last_fizzle_direction := -1
var fizzle_rotation := 0.0
var fizzle_rotation_speed := 0.0


func _ready():
	ZIndex.set_layer(self, ZIndex.OBJECT)

	var exploding_crate_spawn = ItemSpawnEntry.new()
	exploding_crate_spawn.item_scene_name = "ExplodingCrate"
	spawnable_items_override.push_front(exploding_crate_spawn)

	RPC.register_method(self, "destroy", RPC.RELIABLE)
	RPC.register_method(self, "start_deflation", RPC.RELIABLE)

	ArenaContext.background_shadow_canvas.add_shadow_node(body.get_node("Sprite2D"))
	ArenaContext.background_shadow_canvas.add_shadow_node(neck.get_node("Sprite2D"))

	default_force = DEFAULT_DESCENDING_FORCE if descending else DEFAULT_ASCENDING_FORCE
	body.constant_force = default_force
	create_rope()
	if has_item:
		create_item()

	body.node_owner = self
	neck.node_owner = self

	body.grab.connect(_on_balloon_grabbed)
	rope.rope_grabbed.connect(_on_rope_grabbed)

	health_component.receive_damage.connect(_on_receive_damage)
	health_component.health_depleted.connect(_on_health_depleted)

	default_scale = body_sprite.scale

	ArenaContext.particle_canvas.register_particle_system(self, "fizzle_particles")


# TODO: Unused, might be useful later
func apply_character_counter_force(delta):
	var characters = []
	if body.get_holding_characters():
		characters.append_array(body.get_holding_characters())
	if rope.get_holding_characters():
		characters.append_array(
			rope.get_holding_characters().filter(func(c): return characters.find(c) == -1)
		)

	if characters.size() > 0:
		body.constant_force.y = min(0, body.constant_force.y - delta / 15 * default_force.y)
		for character in characters:
			if character.body.linear_velocity.y < 0:
				body.apply_force(Vector2(0, -character.body.linear_velocity.y) * delta * 10 ** 4)
	else:
		body.constant_force = default_force


func _local_physics_process(delta):
	super._local_physics_process(delta)

	if is_deflated and is_instance_valid(body):
		fizzle_rotation += fizzle_rotation_speed * delta
		body.apply_force(delta * Vector2.UP.rotated(fizzle_rotation) * 8 * 10 ** 5)


func create_rope():
	rope = RopeScene.instantiate()
	var start_marker = Marker2D.new()
	var end_marker = Marker2D.new()
	start_marker.position = neck.position + Vector2(0, 3)
	end_marker.position = neck.position + ROPE_LENGTH * Vector2.DOWN

	rope.start_node = neck.get_path()
	rope.add_child(start_marker, true)
	rope.add_child(end_marker, true)
	rope.width = 8
	rope.add_screws = false

	add_child(rope, true)
	await Timeout.next_process_frame()
	ZIndex.set_layer(rope, ZIndex.OBJECT, -1)
	if has_item:
		for segment in rope.segments.slice(-2):
			CollisionLayers.set_layer_value(segment, "Grabbable", false)


func create_item():
	var item_spawn_point = ItemSpawnPointScene.instantiate()
	item_spawn_point.spawnable_items_override = spawnable_items_override
	item_spawn_point.position = neck.position + ROPE_LENGTH * Vector2.DOWN
	item_spawn_point.item_rotation = randf() * TAU
	item_spawn_point.randomize_flip = false
	add_child(item_spawn_point, true)
	if ArenaContext.hosting:
		await Timeout.next_physics_frame()
		var item = item_spawn_point.item
		var main_item_body = (
			item
			if item is PhysicsBody2D
			else item.get_children().filter(func(c): return c is PhysicsBody2D)[0]
		)
		attached_item_pin_joint = PinJoint2D.new()
		attached_item_pin_joint.node_a = main_item_body.get_path()
		attached_item_pin_joint.node_b = rope.segments[-1].get_path()
		rope.segments[-1].add_child(attached_item_pin_joint, true)

		attached_item_default_angular_damp = main_item_body.angular_damp
		if attached_item_default_angular_damp < 15:
			main_item_body.angular_damp = 15

		body.constant_force += main_item_body.mass * ITEM_MASS_FORCE_MULTIPLIER * Vector2.UP
		default_force = body.constant_force

		for erb in ([item] + item.get_children()).filter(func(c): return c is ExtendedRigidBody2D):
			erb.grab.connect(_on_item_grabbed)

		attached_item = main_item_body

		var item_health_component = Damage.get_health_component(attached_item)

		if item_health_component != null:
			item_health_component.receive_damage.connect(_on_attached_item_receive_damage)


func detach_item():
	if is_instance_valid(attached_item) and not has_detached:
		attached_item.angular_damp = attached_item_default_angular_damp
		attached_item_pin_joint.queue_free()
		if is_instance_valid(body):
			body.constant_force = DEFAULT_ASCENDING_FORCE
			default_force = body.constant_force

		has_detached = true
		for segment in rope.segments.slice(-2):
			CollisionLayers.set_layer_value(segment, "Grabbable", true)


func start_blink(speed_scale = 0.3):
	if is_deflated:
		return

	blink_animation_player.play("blink", -1, speed_scale)
	await blink_animation_player.animation_finished
	start_blink(min(1.0, speed_scale + 0.1))


func start_deflation():
	if deflating:
		return

	RPC.call_rpc_clients(self, "start_deflation")

	deflating = true
	deflation_started.emit()
	animation_player.play("deflate", -1, 1.0 / DEFLATION_TIME)
	await animation_player.animation_finished

	await Timeout.seconds(1.0)

	if ArenaContext.hosting:
		destroy()


func deflate():
	if is_deflated:
		return

	blink_animation_player.stop()

	is_deflated = true

	if ArenaContext.hosting:
		rope.detach_ends(Rope.End.START)
		rope.wiggle()
		detach_item()
		if is_instance_valid(body):
			body.constant_force = Vector2.ZERO
			body.mass = 5

		randomize_fizzle_rotation()

	deflated.emit()
	if is_instance_valid(neck):
		neck.hide()
		ArenaContext.background_shadow_canvas.remove_shadow_node(neck.get_node("Sprite2D"))
	fizzle_particles.emitting = true


func make_ungrabbable():
	if not is_instance_valid(body):
		return

	CollisionLayers.set_layer_value(body, "Grabbable", false)
	await Timeout.next_physics_frame()
	for hand in body.get_holding_hands():
		hand.release_grab()
		hand.set_grab_cooldown(0.15)


func randomize_fizzle_rotation():
	last_fizzle_direction *= -1
	fizzle_rotation_speed = randf_range(PI * 0.75, PI * 1.5) * last_fizzle_direction
	await Timeout.seconds(randf_range(0.15, 1.5))
	randomize_fizzle_rotation()


func _on_balloon_grabbed(_character, _hand):
	start_deflation()


func _on_rope_grabbed(_node, _character, _hand):
	start_deflation()


func _on_item_grabbed(_character, _hand):
	start_deflation()
	detach_item()


func _on_health_depleted():
	detach_item()
	destroy()


func destroy():
	RPC.call_rpc_clients(self, "destroy")
	blink_animation_player.stop()
	animation_player.stop()

	if ArenaContext.hosting:
		if health_component.get_disabled():
			return

		detach_item()
		health_component.set_disabled(true)
		ArenaContext.explosion_manager.explode_at(
			{
				position = body.global_position,
				radius = 5,
				power = 5,
				apply_damage = false,
				source_object = self,
				explosion_sound = Audio.sfx.BOOP,
				shade = Color.PLUM.lightened(.65)
			}
		)
		body.destroy()
		neck.destroy()

	ArenaContext.background_shadow_canvas.remove_shadow_node(body.get_node("Sprite2D"))
	ArenaContext.background_shadow_canvas.remove_shadow_node(neck.get_node("Sprite2D"))

	fizzle_particles.emitting = false


func _on_receive_damage(damage: DamageEntity):
	if damage.damage_type == Damage.DamageType.SHARP:
		detach_item()
		destroy()


func _on_attached_item_receive_damage(_damage: DamageEntity):
	detach_item()
