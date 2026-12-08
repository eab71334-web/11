extends Node2D

class_name GrabPoints

var parent_body: ExtendedRigidBody2D = null
var all_grab_points: Array[GrabPoint] = []
var attached_to_character: Character = null
var attach_point: AttachPoint = null

var default_mass := 1.0

@export var auto_attach := true
@export var change_mass_on_steady := true
@export var steady_aimable := true
@export var one_grab_per_point := false
@export var limit_to_one_character := false
@export var initial_steady_grab := true


func _ready():
	all_grab_points.assign(get_children().filter(func(c): return c is GrabPoint))
	attach_point = get_children().filter(func(c): return c is AttachPoint).pop_front()


func setup(body: ExtendedRigidBody2D):
	parent_body = body
	body.grab.connect(_on_grab)
	body.grab_release.connect(_on_release)
	default_mass = parent_body.mass


func attach_to_character(character: Character):
	character.attach_to_body(
		self.parent_body,
		(
			self.parent_body.global_position - self.attach_point.global_position
			if self.attach_point
			else Vector2.ZERO
		),
		self.steady_aimable
	)
	attached_to_character = character

	if self.change_mass_on_steady:
		parent_body.mass = 1.0


func _on_grab(character: Character, hand: Hand):
	var closest_point = all_grab_points[0]
	for grab_point in all_grab_points:
		if (
			grab_point.global_position.distance_squared_to(hand.grab_joint.global_position)
			< closest_point.global_position.distance_squared_to(hand.grab_joint.global_position)
		):
			closest_point = grab_point

	closest_point.register_grab(character, hand)

	if auto_attach:
		attempt_attach(character)


func attempt_attach(character: Character):
	if not attached_to_character and self.steadily_held_by_character(character):
		attach_to_character(character)


func _on_release(character: Character, hand: Hand):
	for grab_point in all_grab_points:
		grab_point.unregister_grab(character, hand)

	if attached_to_character == character and not self.steadily_held_by_character(character):
		character.detach_from_body(self.parent_body)
		attached_to_character = null
		parent_body.mass = default_mass


func get_grab_point(point: Vector2, hand):
	var character = hand.parent
	if limit_to_one_character:
		var holding_characters = parent_body.get_holding_characters()
		if holding_characters.filter(func(c): return c != character).size() > 0:
			return null

	var points = all_grab_points
	if one_grab_per_point:
		points = points.filter(func(p): return not p.held_by_character(character))

	if initial_steady_grab and not parent_body.held_by(character.player_index, "EITHER"):
		var has_steady = points.any(func(p): return p.steady)
		if has_steady:
			points = points.filter(func(p): return p.steady)

	if points.size() == 0:
		return null

	var distances = points.map(func(p): return p.global_position.distance_squared_to(point))
	return points[distances.find(distances.min())].global_position


func get_all_grab_points():
	return all_grab_points


func get_steady_grab_points():
	return all_grab_points.filter(func(p): return p.steady)


func steadily_held_by_character(character: Character):
	for grab_point in all_grab_points:
		if grab_point.steady and grab_point.held_by_character(character):
			return true

	return false
