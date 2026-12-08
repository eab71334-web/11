extends ExtendedRigidBody2D

class_name Crate

@onready var ground_cast: RayCast2D = $GroundCast
@onready var sprite: Sprite2D = $ImpactSquash/Sprite2D
@onready var particle_occluder: ParticleOccluder = $ParticleOccluder

var grounded := false
var shadow: Polygon2D

static var throw_prompt = CharacterActionPrompt.ActionTrigger.new({text = "Throw / Hold to charge"})

@onready var grab_trigger_node = CharacterActionPrompt.GrabActionTriggerContainer.new(
	{trigger = throw_prompt, rigid_body = self}
)


func _ready():
	super._ready()

	add_child(grab_trigger_node)

	ZIndex.set_layer(self, ZIndex.OBJECT)

	generate_shadow()


func _physics_process(delta):
	super._physics_process(delta)
	ground_cast.rotation = -rotation
	grounded = ground_cast.is_colliding()

	if held_by_anyone():
		self.angular_velocity *= 0.85 ** (delta / (1 / 60.0))


func action_pressed(_hands):
	var character = _hands[0].parent
	character.action_prompt.disable_trigger(throw_prompt)


func _on_gravity_change(vector: Vector2):
	super._on_gravity_change(vector)
	ground_cast.target_position = ground_cast.target_position.length() * vector


func generate_shadow():
	var size = sprite.texture.get_size() * sprite.scale
	shadow = Polygon2D.new()
	shadow.polygon = Shapes.rounded_rectangle(size.x, size.y, 5)
	shadow.visible = false
	add_child(shadow, true)
	ArenaContext.background_shadow_canvas.add_shadow_node(shadow)


func destroy():
	super.destroy()
	particle_occluder.unregister()
	ArenaContext.background_shadow_canvas.remove_shadow_node(shadow)


func get_climbable(character: Character):
	if held_by(character.player_index, "BOTH"):
		return false

	return grounded
