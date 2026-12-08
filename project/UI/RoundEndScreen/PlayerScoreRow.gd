extends HBoxContainer

class_name PlayerScoreRow

var PlayerScoreScene = preload("res://UI/RoundEndScreen/PlayerScore.tscn")

@onready var player_name_label: RichTextLabel = $%PlayerName
@onready var score_container: Control = $ScoreContainer


func setup(props := {}):
	player_name_label.text = "P%s" % (props.player_index + 1)
	player_name_label.add_theme_color_override("default_color", props.player_color)

	for i in range(1, props.max_score + 1):
		var player_score = PlayerScoreScene.instantiate()
		score_container.add_child(player_score, true)

		var _props = {
			index = i,
		}

		_props.merge(props, true)

		player_score.setup(_props)
