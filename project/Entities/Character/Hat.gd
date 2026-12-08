extends ExtendedRigidBody2D

class_name Hat

var equipping_hat = false
var equipped_offset = Vector2.ZERO


func _ready():
	super._ready()

	ZIndex.set_layer(self, ZIndex.CHARACTER_FACE, 1)


func action_held(hands):
	for hand in hands:
		hand.release_grab(false, false)


func action_pressed(hands):
	if equipping_hat:
		return

	equipping_hat = true

	for hand in hands:
		hand.set_grab_cooldown(0.5)

	var hat_slot = hands[0].parent.hat_slot

	if hat_slot.equipped_hat == self:
		return

	hat_slot.equip(self, true)

	equipping_hat = false
