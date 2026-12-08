extends ExtendedRigidBody2D

# Charge presets in [time ms, impulse]
const CHARGE_PRESETS = [
	[100, 200],
	[400, 800],
	[500, 1200],
]

var BulletScene = preload("res://Entities/GrenadeLauncher/GrenadeLauncherBullet.tscn")

@onready var sprite = %Sprite2D
@onready var sprite_flip = %SpriteFlip
@onready var shooting_particles := $ShootingParticles as GPUParticles2D
@onready var shooting_cooldown := $ShootingCooldown as Timer
@onready var shoot_squash := %ShootSquash as Node2D
@onready var shoot_sound := $AudioStreamPlayer2D as AudioStreamPlayer2D

var auto_shoot = false
var last_damage_source = null
var active_bullet: GrenadeLauncherBullet = null
var charge_shot_start_time := -1

var shoot_squash_spring := Spring.new(
	{
		add_to = self,
		start = Vector2.ONE,
		target = Vector2.ONE,
		stiffness = Vector2(170, 200),
		damping = Vector2(10, 12)
	}
)

static var shoot_prompt = (
	CharacterActionPrompt
	. ActionTrigger
	. new(
		{
			text = "Shoot / Hold to charge",
		}
	)
)

static var detonate_prompt = (
	CharacterActionPrompt
	. ActionTrigger
	. new(
		{
			text = "Detonate",
		}
	)
)

@onready var grab_trigger_node = CharacterActionPrompt.GrabActionTriggerContainer.new(
	{trigger = shoot_prompt, rigid_body = self, reset_triggers = [shoot_prompt, detonate_prompt]}
)


func _ready():
	super._ready()
	RPC.register_method(self, "play_shoot_effect", RPC.RELIABLE)
	ZIndex.set_layer(self, ZIndex.WEAPON)

	add_child(grab_trigger_node)

	ArenaContext.particle_canvas.register_particle_system(self, "shooting_particles")
	ArenaContext.background_shadow_canvas.add_shadow_node(sprite)

	health_component.receive_damage.connect(_on_receive_damage)

	impact_sound = Audio.get_fx_source(Audio.sfx.METALLIC_CLINK_SHORT)


func _process(delta: float):
	super._process(delta)

	shoot_squash.scale = shoot_squash_spring.get_value()
	if ArenaContext.hosting:
		if auto_shoot:
			auto_shoot = false
			if active_bullet:
				if not active_bullet.auto_detonate:
					active_bullet.detonate()
			else:
				var shooter = null
				if is_instance_valid(last_damage_source) and last_damage_source is Character:
					shooter = last_damage_source

				shoot(shooter)


func action_held(hands):
	charge_shot(hands)


func charge_shot(hands):
	if active_bullet or shooting_cooldown.time_left > 0:
		return

	if charge_shot_start_time < 0:
		charge_shot_start_time = Time.get_ticks_msec()
		for hand in hands:
			hand.start_charge(CHARGE_PRESETS[-1][0])
	else:
		var charge_time = Time.get_ticks_msec() - charge_shot_start_time
		# Force shoot after charging for max time
		if charge_time > CHARGE_PRESETS[-1][0]:
			var shooting_character = hands[0].parent if hands.size() else null
			shoot(shooting_character, charge_time)
			charge_shot_start_time = -1


func action_released(hands):
	if charge_shot_start_time > 0:
		var shooting_character = hands[0].parent if hands.size() else null
		shoot(shooting_character, Time.get_ticks_msec() - charge_shot_start_time)
	charge_shot_start_time = -1
	for hand in hands:
		hand.end_charge()


func action_pressed(hands):
	if active_bullet:
		active_bullet.detonate()

		var shooting_character = hands[0].parent if hands.size() else null

		if shooting_character:
			shooting_character.action_prompt.disable_trigger(detonate_prompt)
			shooting_character.action_prompt.disappear()


func shoot(shooting_character: Character, charge_time: int = -1):
	if active_bullet or shooting_cooldown.time_left > 0 or not ArenaContext.hosting:
		return

	active_bullet = BulletScene.instantiate()
	active_bullet.name = "GrenadeLauncherBullet_%s" % RPC.get_unique_child_id()
	active_bullet.global_rotation = self.global_rotation
	if shooting_character:
		active_bullet.color = shooting_character.initial_player_color
		active_bullet.shooter_player_index = shooting_character.player_index
	else:
		if is_instance_valid(last_damage_source) and last_damage_source.has_meta("body_color"):
			active_bullet.color = last_damage_source.get_meta("body_color").lightened(.2)
		active_bullet.auto_detonate = true

	active_bullet.position = $ShootPoint.global_position - ArenaContext.arena.global_position
	RPC.synced_add_child(ArenaContext.arena, active_bullet, ["color", "shooter_player_index"])

	var shoot_impulse = CHARGE_PRESETS[-1][1]
	if charge_time > 0:
		for charge in CHARGE_PRESETS:
			if charge_time < charge[0]:
				shoot_impulse = charge[1]
				break

	active_bullet.add_collision_exception_with(self)

	active_bullet.apply_impulse(shoot_impulse * Vector2.RIGHT.rotated(self.rotation))
	active_bullet.before_destroyed.connect(_on_bullet_destroyed)

	var recoil_multiplier = 3.0
	if shooting_character and held_by(shooting_character.player_index, "ANY"):
		if (
			grab_points.steadily_held_by_character(shooting_character)
			and held_by(shooting_character.player_index, "BOTH")
		):
			recoil_multiplier = 3.0
		else:
			recoil_multiplier = 10.0

	self.apply_impulse(-shoot_impulse * recoil_multiplier * Vector2.RIGHT.rotated(self.rotation))

	if shooting_character:
		grab_trigger_node.trigger = detonate_prompt

		shooting_character.action_prompt.trigger(detonate_prompt)
		shooting_character.action_prompt.disable_trigger(shoot_prompt)

		for hand in shooting_character.hands:
			hand.end_charge()

	play_shoot_effect(shooting_character.player_index if shooting_character else -1, charge_time)


func _on_bullet_destroyed():
	grab_trigger_node.trigger = shoot_prompt
	active_bullet = null
	shooting_cooldown.start()


func play_shoot_effect(shooter_player_index: int, charge_time: float):
	RPC.call_rpc_clients(self, "play_shoot_effect", [shooter_player_index, charge_time])

	if shooter_player_index != -1:
		var shooting_character = ArenaContext.arena.get_character_by_index(shooter_player_index)

		var rumble_amount = Math.stepped_remapped_clamped(
			charge_time, 0, CHARGE_PRESETS[-1][0], 0.1, 1.0, 1.0 / 4
		)

		shooting_character.input.start_joy_vibration(rumble_amount, rumble_amount, 0.1)

	shooting_particles.emitting = true
	shoot_sound.play()
	shoot_squash_spring.add_velocity(Vector2(-0.125, 0.075))


func destroy():
	super.destroy()
	ArenaContext.particle_canvas.unregister_particle_system(self, "shooting_particles")
	ArenaContext.background_shadow_canvas.remove_shadow_node(sprite)


func set_last_damage_source(source: Node):
	last_damage_source = source


func _on_receive_damage(damage: DamageEntity):
	if not auto_shoot:
		set_last_damage_source(
			damage.source_character if damage.source_character != null else damage.source_object
		)
		auto_shoot = true
		await Timeout.seconds(.5)
		auto_shoot = false
