extends GameMode

@onready var targets_left_ui: HBoxContainer = $%TargetsLeftHBox
@onready var timer_ui: Label = $%Timer

var target_left_control_ui = preload("res://Entities/Target/TargetLeftControlUI.tscn")

var time: float = 0.0
var minutes: int = 0
var seconds: int = 0
var msec: int = 0

var timer_active = false
var game_started = false

var total_targets = 0


func _unhandled_input(event):
	if game_started:
		return

	# skip deadzone values:
	if event is InputEventJoypadMotion and event.axis_value < 0.1:
		return

	game_started = true
	start_timer()


# Called when the node enters the scene tree for the first time.
func _ready():
	Groups.node_removed_from_group.connect(_on_node_removed_from_group)

	total_targets = get_targets_left()

	update_targets_left_ui()
	update_timer_ui()
	pass  # Replace with function body.


func start_timer():
	if not timer_active:
		timer_active = true
		time = 0.0


func _process(delta):
	if timer_active:
		time += delta
		msec = int(fmod(time, 1) * 1000)
		seconds = int(fmod(time, 60))
		minutes = int(fmod(time, 3600) / 60)

		update_timer_ui()


func update_timer_ui():
	timer_ui.text = (
		str(minutes).pad_zeros(2) + "." + str(seconds).pad_zeros(2) + "." + str(msec).pad_zeros(3)
	)


func get_targets_left():
	return get_tree().get_nodes_in_group(Groups.get_target_practice_group()).size()


func end_game():
	var character = get_tree().get_nodes_in_group("characters")[0]
	ArenaContext.arena.end(character.player_index)


func _on_node_removed_from_group(_node, group):
	if group == Groups.get_target_practice_group():
		update_targets_left_ui()

		if get_targets_left() == 0:
			timer_active = false
			end_game()


func update_targets_left_ui():
	var targets_left = get_targets_left()

	for n in targets_left_ui.get_children():
		targets_left_ui.remove_child(n)

	print("total targets", total_targets)

	for i in range(total_targets):
		var target_left_control = target_left_control_ui.instantiate()
		targets_left_ui.add_child(target_left_control, true)

		if i >= targets_left:
			target_left_control.visible = false
