extends Node2D

var blobs = []

@export var blobScene: PackedScene
@onready var subview = $SubViewport
@onready var blob_shader_texture_rect = $ViewportTexture
@onready var background_rect = $%Background
@onready var noise_rect = $Noise

var numBlobs = 20

@onready var blobsNode = $%Blobs


# Called when the node enters the scene tree for the first time.
func _ready():
	pass


func setup(pos, size, _palette: ColorPalette):
	ZIndex.set_layer(self, ZIndex.BACKGROUND)
	self.global_position = pos

	subview.set_deferred("size", size)
	blob_shader_texture_rect.set_deferred("size", size)

	if _palette.accent_color == Color.BLACK:
		blob_shader_texture_rect.material.set_shader_parameter(
			"blob_color",
			_palette.background_color_2.darkened(min(1.2 - _palette.light_opacity, 1.0))
		)
	else:
		blob_shader_texture_rect.material.set_shader_parameter("blob_color", _palette.accent_color)

	# blob_shader_texture_rect.material.set_shader_parameter(
	# 	"blob_color", _palette.background_color_2.darkened(1 - _palette.light_opacity)
	# )
	(
		background_rect
		. texture
		. gradient
		. set_colors(
			[
				_palette.background_color_2,
				_palette.background_color_1,
			]
		)
	)
	background_rect.set_deferred("size", size)
	noise_rect.set_deferred("size", size)

	call_deferred("create_blobs")


func create_blobs():
	var camera_zoom = ArenaContext.arena.camera.zoom if ArenaContext != null else Vector2.ONE

	for blob in range(numBlobs):
		var blobInstance = blobScene.instantiate()

		var blob_scale = 6.0 * Vector2.ONE / (camera_zoom * 2.0)

		var variant_scale = randf_range(0.5, 1.5)

		var new_scale = blob_scale.x * variant_scale

		blobInstance.scale = Vector2(new_scale, new_scale)

		blobInstance.global_position = Vector2(
			randf_range(0, background_rect.size.x), randf_range(0, background_rect.size.y)
		)

		blobsNode.add_child(blobInstance, true)
		blobs.append(blobInstance)
