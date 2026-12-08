extends Node2D
class_name ItemSpawnPoint

@export var seconds_to_spawn: float = 0.0
@export var randomize_flip := true
@export var item_rotation: float = 0.0
var item: Node2D = null

@export var spawnable_items_override: Array[ItemSpawnEntry] = []

var default_spawnable_items: Array[String] = [
	"Oblinterator",
	"StickyRocket",
	"GrenadeLauncher",
	"RocketLauncher",
	"Hammer",
	"Crossbow",
	"Bow",
]


func _ready():
	$ItemSpawnPointSprite.hide()
	if ArenaContext.hosting:
		await ArenaLevel.arena_ready()
		if seconds_to_spawn > 0.0:
			await Timeout.seconds(seconds_to_spawn)

		var spawnable_items = spawnable_items_override
		for item_scene_name in default_spawnable_items:
			if not spawnable_items.any(func(e): return e.item_scene_name == item_scene_name):
				var entry = ItemSpawnEntry.new()
				entry.item_scene_name = item_scene_name
				spawnable_items.append(entry)

		# Any spawn weight of 1000 or more should indicate that we only want this item to spawn (or multple items with 1000+ weight)
		if spawnable_items.any(func(i): return i.weight >= 1000):
			spawnable_items = spawnable_items.filter(func(i): return i.weight >= 1000)

		# Filter out items that are not included in build type
		spawnable_items = spawnable_items.filter(
			func(i): return SpawnableItems.get_item_scene(i.item_scene_name) != null
		)

		var item_index = Math.weighted_random_index(
			spawnable_items.map(func(entry): return entry.weight)
		)
		item = (
			SpawnableItems.get_item_scene(spawnable_items[item_index].item_scene_name).instantiate()
		)
		if randomize_flip and not (item.get_meta("unflippable", false)):
			item_rotation = 0.0 if randf() > 0.5 else PI

		item.global_rotation = item_rotation
		item.position = self.global_position - ArenaContext.arena.global_position
		RPC.synced_add_child(ArenaContext.arena, item)
