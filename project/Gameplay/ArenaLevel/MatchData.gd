extends Resource

class_name MatchData

enum GameModes { ELIMINATION, TIME_TRIAL, DEATHMATCH, NOT_SET }

@export var crown_variant := false
@export var num_rounds := 10
@export var game_mode: GameModes = GameModes.ELIMINATION

var won_with_stolen_crown := false
var crowns_rightful_owner := -1

var player_scores: Array[int] = []
var match_started := false
var winner_of_last_round: int = -1

var player_slots = []

# Used to shuffle player positions in the match.
var player_index_order = []

var player_data = {}


func serialize():
	var data = {}
	# Not sure if it's okay to slice like this.
	# If it's not we'll have to write out all the properties here manually.
	# The first 7 properties are not user defined, so we don't need to save them.
	for key in self.get_property_list().slice(8):
		data[key.name] = self[key.name]

	return data


func shuffle_player_positions():
	if player_slots.size() == 1:
		player_index_order = [randi() % 4]
	else:
		player_index_order = player_slots.map(func(p): return p.player_index)
		player_index_order.shuffle()


func parse(data):
	for key in data:
		if not key in self:
			push_warning("MatchData does not have property: " + key)
			print("MatchData does not have property: " + key)
			continue

		if self[key] is Array:
			self[key].assign(data[key])

		else:
			self[key] = data[key]


func get_leader():
	var max_score = -1
	var leader = -1
	for i in range(player_scores.size()):
		if player_scores[i] == 0:
			continue

		if player_scores[i] > max_score:
			max_score = player_scores[i]
			leader = i
		elif player_scores[i] == max_score and is_winner_of_last_round(i):
			leader = i
			break

	return leader


func reset_scores():
	player_scores.clear()
	for i in range(4):
		player_scores.append(0)


func is_winner_of_last_round(player_index: int) -> bool:
	return winner_of_last_round == player_index
