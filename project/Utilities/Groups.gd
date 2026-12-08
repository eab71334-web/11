extends Node

signal node_added_to_group(node: Node2D, group_name: String)
signal node_removed_from_group(node: Node2D, group_name)

enum Verb { ADD, REMOVE }


# Use this first if you want to get notified for specific group change.
# Then use get_signal_for_group(group_name).connect(callback)
func prepare_group(group_name: String):
	var prepared_add_signal = get_prepared_group_signal(group_name, Verb.ADD)
	var prepared_remove_signal = get_prepared_group_signal(group_name, Verb.REMOVE)

	if not has_user_signal(prepared_add_signal):
		add_user_signal(
			prepared_add_signal,
			[
				{"name": "node", "type": TYPE_NODE_PATH},
			]
		)

	if not has_user_signal(prepared_remove_signal):
		add_user_signal(
			prepared_remove_signal,
			[
				{"name": "node", "type": TYPE_NODE_PATH},
			]
		)


func get_prepared_group_signal(group_name: String, verb: Verb = Verb.ADD):
	var prefix = "node_added_to_group_" if verb == Verb.ADD else "node_removed_from_group_"

	return prefix + group_name


func add_node_to_group(node, group_name: String):
	node.add_to_group(group_name)

	var user_signal = get_prepared_group_signal(group_name, Verb.ADD)
	if has_user_signal(user_signal):
		emit_signal(user_signal, node)

	emit_signal("node_added_to_group", node, group_name)


func get_signal_for_group(group_name, verb: Verb = Verb.ADD):
	return Signal(self, get_prepared_group_signal(group_name, verb))


func remove_node_from_group(node, group_name: String):
	node.remove_from_group(group_name)

	var user_signal = get_prepared_group_signal(group_name)[1]
	if has_user_signal(user_signal):
		emit_signal(user_signal, node)

	emit_signal("node_removed_from_group", node, group_name)


func remove_all_nodes_from_group(group_name: String):
	for node in get_tree().get_nodes_in_group(group_name):
		remove_node_from_group(node, group_name)


func get_characters_from_group():
	return get_tree().get_nodes_in_group("characters")


static func get_target_practice_group():
	return "target_practice"
