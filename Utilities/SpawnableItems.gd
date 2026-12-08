extends Node

class_name SpawnableItems

static var item_list = preload("res://Resources/items.tres")
static var items = {}
static var initialized = false


static func load_items():
	for item in item_list.items:
		var included = Build.is_demo and item.included_in_demo or not Build.is_demo
		items[item.item_scene_name] = (
			load("res://Entities/%s/%s.tscn" % [item.item_scene_name, item.item_scene_name])
			if included
			else null
		)


static func get_item_scene(item_scene_name):
	if not initialized:
		load_items()
		initialized = true

	assert(items.has(item_scene_name), "Item %s not found" % item_scene_name)
	return items[item_scene_name]
