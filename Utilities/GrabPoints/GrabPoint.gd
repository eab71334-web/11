extends Marker2D

class_name GrabPoint

@export var steady := false
var grab_register := {}


func register_grab(character: Character, hand: Hand):
	grab_register["%s_%s" % [character.player_index, hand.hand_name]] = true


func unregister_grab(character: Character, hand: Hand):
	grab_register.erase("%s_%s" % [character.player_index, hand.hand_name])


func held_by_character(character):
	return (
		grab_register.has("%s_%s" % [character.player_index, "RH"])
		or grab_register.has("%s_%s" % [character.player_index, "LH"])
	)
