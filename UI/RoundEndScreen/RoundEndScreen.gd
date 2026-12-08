extends CanvasLayer

class_name RoundEndScreen

var PlayerScoreRowScene = preload("res://UI/RoundEndScreen/PlayerScoreRow.tscn")
var CrownScoreSprite = preload("res://UI/RoundEndScreen/CrownScoreSprite.tscn")

@onready var player_scores: Control = $%PlayerScores
@onready var ref_control: Control = $RefControl
@onready var canvas_group: CanvasGroup = $CanvasGroup
@onready var top_container: Control = $%TopContainer
@onready var animation_player: AnimationPlayer = $AnimationPlayer
@onready var win_label: RichTextLabel = $%WinLabel

var crown
var crown_spring
var crown_target

signal crown_moved_completed

signal completed


func _ready():
	Groups.prepare_group("crown_holder")
	Groups.get_signal_for_group("crown_holder").connect(_on_crown_holder_added_to_group)

	canvas_group.self_modulate = Color(1, 1, 1, 0)


func _process(_delta):
	top_container.size = ref_control.size
	top_container.position = ref_control.position

	if crown_spring != null:
		crown.global_position = crown_spring.get_value()

	if crown_target != null:
		crown_spring.set_target(crown_target.global_position + Vector2(0, -50))


func animate_crown():
	var holder = get_tree().get_first_node_in_group("crown_holder")
	var stealer = get_tree().get_first_node_in_group("crown_stealer")

	if holder == null:
		return

	crown.scale = Vector2.ONE * .05
	var scale_spring = Spring.new(
		{
			start = Vector2.ZERO,
			target = Vector2.ONE,
			animated_node = crown,
			animated_prop = "scale",
			stiffness = 100,
			damping = 10,
			delay = 0.2
		}
	)

	add_child(scale_spring)

	if stealer == null:
		return

	await Timeout.seconds(1.0)

	var label = Label.new()

	label.text = "Crown stolen!\n +1 points"
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.scale = Vector2.ZERO
	label.rotation = PI / 4
	label.global_position = stealer.get_node("%Face").global_position + Vector2(50, -150)
	label.pivot_offset = label.size * Vector2(0.5, 0.5)

	label.add_theme_font_size_override("font_size", 32)

	var label_spring = Spring.new(
		{
			start = Vector2.ZERO,
			target = Vector2.ONE,
			animated_node = label,
			animated_prop = "scale",
			stiffness = 200,
			damping = 15,
			delay = 0.5
		}
	)

	top_container.add_child(label)

	await Timeout.seconds(.1)

	holder.frown()
	holder.stare_at(crown)
	add_child(label_spring)
	crown_target = stealer.get_node("%Face")
	%CrownSwoosh.pitch_scale = 1.5
	%CrownSwoosh.play()

	await Timeout.seconds(0.5)
	%CrownSwoosh.pitch_scale = 2.0
	%CrownSwoosh.play()

	await Timeout.seconds(2.5)
	label_spring.set_target(Vector2.ONE * 0.2)

	Spring.fade_out(label)

	crown_moved_completed.emit()


func setup():
	self.visible = true

	Groups.remove_all_nodes_from_group("crown_holder")
	Groups.remove_all_nodes_from_group("crown_stealer")

	var arena_context = ArenaContext
	var match_data = arena_context.match_data

	var winner_of_last_round = arena_context.match_data.winner_of_last_round
	var leader = match_data.get_leader()
	var won_with_stolen_crown = match_data.won_with_stolen_crown

	for player in arena_context.match_data.player_slots:
		var row: PlayerScoreRow = PlayerScoreRowScene.instantiate()

		player_scores.add_child(row, true)

		var player_data = arena_context.match_data.player_data.get(player.player_index)
		var player_score = match_data.player_scores[player.player_index]

		assert(player_data, "Player data not found for player index %s" % player.player_index)

		row.setup(
			{
				player_color = player_data.player_color,
				player_index = player_data.player_index,
				score = player_score,
				max_score = match_data.num_rounds,
				just_won = player.player_index == winner_of_last_round,
				won_with_stolen_crown = won_with_stolen_crown,
				is_crowns_rightful_owner = match_data.crowns_rightful_owner == player.player_index,
				is_leader = player_data.player_index == leader
			}
		)

	var winner = arena_context.match_data.player_data.get(winner_of_last_round)
	if ArenaContext.online:
		win_label.text = "%s Wins!" % (winner.player_steam_username)
	else:
		win_label.text = "Player %s Wins!" % (winner.player_index + 1)
	win_label.add_theme_color_override("default_color", winner.player_color)
	animation_player.play("FadeIn")

	if won_with_stolen_crown:
		await crown_moved_completed
	else:
		await Timeout.seconds(2.0)

	completed.emit()


func _on_crown_holder_added_to_group(node):
	crown = CrownScoreSprite.instantiate()
	crown.scale = Vector2.ZERO
	add_child(crown)

	var face = node.get_node("%Face")

	# Makes sure the crown is positioned correctly on its first frame
	await Timeout.seconds(0.1)

	var pos = face.global_position + Vector2(0, -50)

	crown.global_position = pos

	crown_spring = (
		Spring
		. new(
			{
				add_to = self,
				start = pos,
				target = pos,
				stiffness = 100,
				damping = 20,
			}
		)
	)

	crown_spring.skip_to(pos)
	crown_target = face

	await animate_crown()
