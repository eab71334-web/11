extends Crate

@export var fuse_time := 3.0
@export var short_fuse_time := 0.25
@export var power := 100
## if the impact is greater than this value, the crate will start its fuse.
## 0 means it will not explode on impact
@export var impact_required_to_explode := 700
@export var start_fuse_on_grab := true

@onready var color_overlay = %ColorOverlay

const Y_OFFSET_EXPLOSION = 10

var fuse_started = false
var curr_fuse_time = 0.0

var sfx_played_current_second = false

# var pitch_increase = 0.0

var semi_tone = 1.0 / 12.0

var minor_third = semi_tone * 3.0
var major_third = semi_tone * 4.0

var major_scale = [0, 2, 4, 5, 7, 9, 11, 12]

var blink_tween = null


func _ready():
	super._ready()
	RPC.register_method(self, "start_countdown", RPC.RELIABLE)

	health_component.health_depleted.connect(_on_health_depleted)
	health_component.receive_damage.connect(_on_damage_received)

	self.modulate = Color(1, 1, 1, 1)
	
	await Timeout.seconds(0.5)
	receive_impact.connect(_on_impact)


func _process(delta):
	super._process(delta)
	if fuse_started:
		curr_fuse_time += delta


func start_countdown(fuse):
	RPC.call_rpc_clients(self, "start_countdown", [fuse])
	fuse_started = true
	countdown(fuse)


func countdown(fuse):
	if fuse > short_fuse_time:
		$FuseTickSFX.play()

	$AnimationPlayer.play("tick")

	var blink_time = max(1 - curr_fuse_time / fuse, 0.15)
	$FuseTickSFX.pitch_scale += major_third

	await Timeout.seconds(blink_time)

	countdown(fuse)


func apply_punch(velocity: Vector2, punch_power: float, _source: Node = null):
	super.apply_punch(velocity, punch_power, _source)
	start_fuse()


func explode():
	# slightly offset the explosion so the player flies more upwards
	var offset_position = global_position + Vector2(0, 1) * Y_OFFSET_EXPLOSION
	ArenaContext.explosion_manager.explode_at(
		{position = offset_position, radius = 300, power = power, source_object = self.duplicate()}
	)

	self.destroy()


func start_fuse(fuse := fuse_time):
	if fuse_started:
		return

	start_countdown(fuse)

	await Timeout.seconds(fuse)

	explode()


func _on_grab(_player_index, _hand_name):
	if start_fuse_on_grab and not fuse_started:
		start_fuse()


func _on_health_depleted():
	start_fuse(short_fuse_time)


func _on_damage_received(damage: DamageEntity):
	if (
		damage.damage_type == Damage.DamageType.SHARP
		or damage.damage_type == Damage.DamageType.EXPLOSION
	):
		start_fuse(short_fuse_time)


func _on_impact(impacts):
	if fuse_started:
		return

	var impact = impacts[0]

	if impact.velocity.length() < 100:
		return

	var val = Math.remap_clamped(
		impact.velocity.length(), 100, impact_required_to_explode, 0.0, 1.0
	)

	if blink_tween != null:
		blink_tween.kill()

	blink_tween = create_tween()

	blink_tween.tween_property(color_overlay, "color:a", val, 0.1)
	blink_tween.tween_property(color_overlay, "color:a", 0.0, 0.1)

	if impact_required_to_explode != 0 and impact.velocity.length() > impact_required_to_explode:
		start_fuse(fuse_time)
