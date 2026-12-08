extends Camera2D

@onready var character_spawner = $%CharacterSpawner
@onready var screen_size = get_viewport_rect().size

var nodes_to_follow: Array[Node2D] = []
var min_zoom = 0.05
var max_zoom = 1.0
var margin = Vector2(200, 200)
var lerp_speed = 0.05

func _ready():
	if character_spawner: 
		character_spawner.player_spawned.connect(_on_character_spawner_player_spawned)
	
	var characters = get_tree().get_nodes_in_group("characters")
	for node in characters:
		nodes_to_follow.append(node.get_node("Body"))


func _process(delta):
	if nodes_to_follow.size() > 0:
		var average_position = Vector2()
		var max_distance = 0

		for node in nodes_to_follow:
			if node == null:
				nodes_to_follow = nodes_to_follow.filter(func(node): return node != null)
				return
			
			if node != null:
				average_position += node.global_position

		average_position = average_position / nodes_to_follow.size()
		global_position = average_position

		var r = Rect2(global_position, Vector2.ONE)

		for node in nodes_to_follow:
			r = r.expand(node.global_position)

		r = r.grow_individual(margin.x, margin.y, margin.x, margin.y)

		var z

		if r.size.x > r.size.y * screen_size.aspect():
			z = clamp(screen_size.x / r.size.x, min_zoom, max_zoom)
		else:
			z = clamp(screen_size.y / r.size.y, min_zoom, max_zoom)

		zoom = lerp(zoom, Vector2.ONE * z, lerp_speed)



func _on_character_spawner_player_spawned(node: Node2D):
	nodes_to_follow.append(node.get_node("Body"))

func _on_game_bounds_character_entered_bounds(body):
	print('out of bounds! ', nodes_to_follow)
	nodes_to_follow = nodes_to_follow.filter(func(_body): return body != _body)
	pass # Replace with function body.
