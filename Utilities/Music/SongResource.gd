extends Resource

class_name SongResource

@export var song_stream: AudioStream
@export var reference_key: String
@export var name: String
@export var artist: String
@export var relative_db := 0.0


func _init(
	_song_path: AudioStream = null,
	_reference_key: String = "",
	_name: String = "",
	_artist: String = ""
):
	reference_key = _reference_key
	song_stream = _song_path
	artist = _artist
	name = _name
