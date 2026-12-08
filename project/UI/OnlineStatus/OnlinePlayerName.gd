extends HBoxContainer

var player_name := ""
var player_steam_id := -1
var color := Color.WHITE
var is_host := false
var avatar_loaded := false


func _ready():
	%Name.text = ("%s%s" % [player_name, " (Host)" if is_host else ""])
	%Name.modulate = color

	Steam.avatar_loaded.connect(_on_loaded_avatar)
	Steam.getPlayerAvatar(2, player_steam_id)


func _on_loaded_avatar(user_id: int, avatar_size: int, avatar_buffer: PackedByteArray) -> void:
	if user_id != player_steam_id or avatar_loaded:
		return

	var avatar_image: Image = Image.create_from_data(
		avatar_size, avatar_size, false, Image.FORMAT_RGBA8, avatar_buffer
	)

	avatar_image.resize(50, 50, Image.INTERPOLATE_LANCZOS)

	var avatar_texture: ImageTexture = ImageTexture.create_from_image(avatar_image)
	avatar_loaded = true

	%Sprite2D.set_texture(avatar_texture)
