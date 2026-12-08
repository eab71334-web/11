extends Node2D
var current_index = 0
var slides

signal next_slide

# Called when the node enters the scene tree for the first time.


func create_spring(target, offset = Vector2(400, 0), damping = 16, stiffness = 100):
	return [
		target,
		(
			Spring
			. new(
				{
					start = target.position + offset,
					target = target.position,
					animated_node = target,
					animated_prop = "position",
					stiffness = stiffness,
					damping = damping,
				}
			)
		)
	]


func _ready():
	# return
	slides = [
		[
			create_spring($ArenaLevel/Background2, Vector2(0, -400)),
		],
		[
			create_spring($ArenaLevel/CollisionShapeCanvas2/Ground, Vector2(0, 800)),
		],
		[
			create_spring($ArenaLevel/Crates, Vector2(400, 0)),
			create_spring($ArenaLevel/Crates2, Vector2(-800, 900)),
			create_spring($ArenaLevel/Rope, Vector2(-900, 200), 20, 200),
			create_spring($ArenaLevel/Rope2, Vector2(900, -200), 20, 200),
		],
	]

	# $ArenaLevel/Background2.hide()

	for slide in slides:
		for node_and_spring in slide:
			var element = node_and_spring[0]
			element.hide()
			# freeze rbs
			for child in element.get_children():
				if child.has_method("set_freeze_enabled"):
					child.set_freeze_enabled(true)

	slideshow()
	pass  # Replace with function body.


func slideshow():
	while true:
		if current_index >= slides.size() - 1:
			break

		await next_slide

		for node_and_spring in slides[current_index]:
			var node = node_and_spring[0]
			var spring = node_and_spring[1]
			# if nodes.has_method("set_freeze_enabled"):
			# 	nodes.set_freeze_enabled(false)

			node.show()
			add_child(spring, true)
			spring.completed.connect(func(): set_freeze_on_node(node, false))

	await next_slide

	get_parent().get_node("CanvasLayer").show()

	await next_slide
	print("helo 2")


func set_freeze_on_node(node, enabled):
	for child in node.get_children():
		print("child", child)
		if child.has_method("set_freeze_enabled"):
			child.set_freeze_enabled(enabled)


func _unhandled_input(event):
	if event.is_action_pressed("ui_right"):
		next_slide.emit()
		print(current_index)
		current_index += 1
