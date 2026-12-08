extends Hat

class_name Crown

# The rightful owner of the crown
# used to determine if the winner of a round should be awarded extra points for stealing the rightful owner's crown
var rightful_owner = null


func _ready():
	super._ready()

	self.equipped_offset = Vector2(0, 10)
	impact_sound = Audio.get_fx_source(Audio.sfx.METALLIC_CLINK)
	impact_force_threshold = 10.0


func set_rightful_owner(character: Character):
	self.modulate = Color.WHITE.lerp(character.player_color, 0.5)
	rightful_owner = character
