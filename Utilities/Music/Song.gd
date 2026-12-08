extends Resource

class_name Song

@export var song_stream: AudioStream
@export var reference_key: String
@export var name: String
@export var artist: String

func _init(_song_path: AudioStream, _reference_key: String="", _name: String="", _artist: String=""):
	reference_key = _reference_key
	song_stream = _song_path
	artist = _artist
	name = _name
