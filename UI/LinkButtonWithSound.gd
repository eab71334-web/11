extends LinkButton

class_name LinkButtonWithSound

@export var focus_sound: AudioStreamPlayer
@export var press_sound: AudioStreamPlayer
@export var disable_on_press := false

var suppress_next_focus_sound = false


func _ready():
	if focus_sound != null:
		self.focus_entered.connect(_on_focus_entered)

	if press_sound != null:
		self.pressed.connect(_on_pressed)

	self.shortcut_in_tooltip = false


func _on_pressed():
	if disable_on_press:
		self.disabled = true

	press_sound.play()


func _on_focus_entered():
	if suppress_next_focus_sound:
		suppress_next_focus_sound = false
	else:
		focus_sound.play()


func make_unselectable():
	self.focus_mode = FOCUS_NONE
	self.modulate = Color("d0cebb")
