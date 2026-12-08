extends Node

@onready var player = %Player

signal song_changed
signal player_started
signal player_stopped

signal playlist_finished

signal fade_out_finished
signal fade_in_finished

var original_volume
var highpass_filter_freq = 0
var highpass_effect_instance: AudioEffect

const HP_FILTER_ON_HZ = 700

var playlist = []
var current_playing_song_index = 0

var last_used_params = {}
var last_played_playlist_song = null

var bus_index = -1


func _ready():
	original_volume = player.volume_db

	var bus_name = player.bus
	bus_index = AudioServer.get_bus_index(bus_name)
	highpass_effect_instance = AudioServer.get_bus_effect(bus_index, 0)

	player.finished.connect(_on_player_finished)


func play_songs(songs: Array[SongResource], params = {}):
	songs.shuffle()

	if params.get("prevent_cross_playlist_repeats", false) and songs.size() > 1:
		while songs[0] == last_played_playlist_song:
			songs.shuffle()

	playlist = songs
	current_playing_song_index = 0

	params.merge({keep_playlist_context = true}, true)

	play_song(songs[0], params)


func play_song(song: SongResource, params = {}):
	var default_params = {fade_time = .5, keep_playlist_context = false}

	params.merge(default_params, false)

	if not params.get("keep_playlist_context"):
		playlist = [song]
		current_playing_song_index = 0

	if playlist.size() > 1:
		last_played_playlist_song = song

	last_used_params = params

	var fade_time = params.get("fade_time")

	if params.get("fade_time") > 0.0 and player.is_playing():
		fade_out(fade_time)
		await fade_out_finished
		player.stop()

	player.stream = song.song_stream
	player.volume_db = original_volume + song.relative_db
	player.play()

	song_changed.emit(song)


func start_playing():
	player.play()


func stop_playing():
	player.stop()


func _on_player_finished():
	if playlist.size() > 0:
		current_playing_song_index += 1

		if current_playing_song_index < playlist.size():
			play_song(playlist[current_playing_song_index], last_used_params)
		else:
			playlist_finished.emit()

	player_stopped.emit()


func fade_out(time: float = 1.5):
	var tween = create_tween()
	tween.tween_property(player, "volume_db", -80, time)

	await tween.finished

	fade_out_finished.emit()


func fade_in(time: float = .5):
	var tween = create_tween()

	tween.tween_property(player, "volume_db", original_volume, time)

	await tween.finished

	fade_in_finished.emit()


func enable_highpass_filter(time: float = 0.3):
	highpass_effect_instance.cutoff_hz = 3000
	var tween = create_tween()
	AudioServer.set_bus_effect_enabled(bus_index, 0, true)
	tween.tween_property(highpass_effect_instance, "cutoff_hz", HP_FILTER_ON_HZ, time)
	# breakpoint

	await tween.finished


func disable_highpass_filter(time: float = 0.3):
	var tween = create_tween()
	tween.tween_property(highpass_effect_instance, "cutoff_hz", 3000, time)

	await tween.finished
	AudioServer.set_bus_effect_enabled(bus_index, 0, false)
