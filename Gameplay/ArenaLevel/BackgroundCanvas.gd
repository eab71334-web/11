extends Node2D

var blobs = []

@export var blobScene: PackedScene
@onready var subview = $SubViewport
@onready var blobShaderTextureRect = $ViewportTexture
@onready var blobShaderTextureRectShadows = $ViewportTextureShadows
@onready var background_rect = $%Background
@onready var noise_rect = $Noise

var numBlobs = 100

@onready var blobsNode = $%Blobs


# Called when the node enters the scene tree for the first time.
func _ready():
	create_blobs()


func setup(pos, size):
	ZIndex.set_layer(self, ZIndex.BACKGROUND_SHADOW)
	self.global_position = pos
	self.visible = true
	subview.size = size
	blobShaderTextureRect.size = size
	blobShaderTextureRectShadows.size = size
	background_rect.size = size
	noise_rect.size = size


func create_blobs():
	for blob in range(numBlobs):
		var blobInstance = blobScene.instantiate()
		blobInstance.scale = 20.0 * Vector2.ONE
		blobInstance.position = Vector2(
			randf_range(0, get_viewport().get_visible_rect().size.x),
			randf_range(0, get_viewport().get_visible_rect().size.y)
		)
		blobsNode.add_child(blobInstance, true)
		blobs.append(blobInstance)
