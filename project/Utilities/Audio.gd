extends Node

const MIN_TIME_SINCE_LAST_SAME_SOUND = 0.1
const SFX_BUSES = ["SFX", "Oblinterator", "Rocket"]

var time_since_last_sound = {}

# Add source here
var fx_sources = {
	boop = preload("res://UI/Lobby/boop cropped.wav"),
	metallic_clink = preload("res://Sound/sfx/metallic_hit_2_post.wav"),
	metallic_clink_short = preload("res://Sound/sfx/metallic_hit_short_post.wav"),
	throw_swoosh = preload("res://Entities/Character/Sounds/swoosh-throw.wav"),
	punch = preload("res://Entities/Character/Sounds/punch_synth.wav"),
	rocket_lock_on = preload("res://Entities/RocketLauncher/lock_on_sfx.wav"),
	boink = preload("res://Entities/Hammer/boink_4.wav")
}

var fx_board = {}

# Add typed sfx key here
enum sfx { BOOP, METALLIC_CLINK, METALLIC_CLINK_SHORT, THROW_SWOOSH, PUNCH, ROCKET_LOCK_ON, BOINK }


func _ready():
	RPC.register_method(self, "play_fx", RPC.RELIABLE)
	for effect in fx_sources:
		var sfx_stream_player = AudioStreamPlayer2D.new()
		sfx_stream_player.stream = fx_sources[effect]
		add_child(sfx_stream_player)
		sfx_stream_player.bus = "SFX"

		fx_board[effect] = sfx_stream_player


# Map typed key to sfx source here
func get_fx_source(sfx_key: sfx):
	match sfx_key:
		sfx.BOOP:
			return fx_board.boop
		sfx.METALLIC_CLINK:
			return fx_board.metallic_clink
		sfx.METALLIC_CLINK_SHORT:
			return fx_board.metallic_clink_short
		sfx.THROW_SWOOSH:
			return fx_board.throw_swoosh
		sfx.PUNCH:
			return fx_board.punch
		sfx.ROCKET_LOCK_ON:
			return fx_board.rocket_lock_on
		sfx.BOINK:
			return fx_board.boink

	return null


func play_fx(sound_effect: sfx, _opts = {}):
	var opts = {
		"pitch": 1,
		"pan": 0,
		"bus": "SFX",
		"global_position": Vector2.ZERO,
		"sync": false,
	}

	var player: AudioStreamPlayer2D

	opts.merge(_opts, true)

	if opts.sync:
		RPC.call_rpc_clients(self, "play_fx", [sound_effect, opts])

	# Validate volume db
	if "volume_db" in opts:
		assert(opts.volume_db < 24, "Volume db should range from -80 to 24")

	player = get_fx_source(sound_effect)

	if player == null:
		push_warning("Sound effect %s not found", sound_effect)
		return

	for key in opts:
		player.set(key, opts[key])

	play(player, "fx_" + str(sound_effect))


func play(sound: AudioStreamPlayer2D, key: String):
	if key not in time_since_last_sound:
		time_since_last_sound[key] = 0

	if time_since_last_sound[key] + MIN_TIME_SINCE_LAST_SAME_SOUND * 1000 > Time.get_ticks_msec():
		return

	time_since_last_sound[key] = Time.get_ticks_msec()

	sound.play()


func reset():
	time_since_last_sound = {}


static func map_percent_to_dbs(percent):
	const MIN_DB = -80
	const MAX_DB = 0

	return clamp(linear_to_db(percent / 100), MIN_DB, MAX_DB)
