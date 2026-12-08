class_name DamageEntity

var damage: float = 0.0
var damage_type: Damage.DamageType = Damage.DamageType.NOT_SPECIFIED

## The source of the damage
var source_object: Node = null

## The character that caused the damage, if any
var source_character: Character = null

## The target of the damage
var target: Node = null


func serialize():
	var data = {}
	# Not sure if it's okay to slice like this.
	# If it's not we'll have to write out all the properties here manually.
	# The first 7 properties are not user defined, so we don't need to save them.
	for key in self.get_property_list().slice(8):
		data[key.name] = self[key.name]

	return data


func _init(opts = {}):
	var _damage = opts.get("damage", 0)
	var _damage_type = opts.get("damage_type", Damage.DamageType.NOT_SPECIFIED)
	var _damage_source_object = opts.get("source_object", null)
	var _damage_source_character = opts.get("source_character", null)
	var _damage_target = opts.get("target", null)

	self.damage = _damage
	self.damage_type = _damage_type
	self.source_object = _damage_source_object
	self.source_character = _damage_source_character
	self.target = _damage_target
