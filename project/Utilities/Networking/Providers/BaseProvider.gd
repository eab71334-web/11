extends Node

class_name BaseProvider


func register_method(
	_node: Node,
	_method: StringName,
	_transfer_mode: RPC.TransferMode,
	_rpc_mode: RPC.RPCMode,
	_channel: int
):
	pass


func call_rpc(_node: Node, _method: StringName, _args: Array[Variant] = []):
	pass


func call_rpc_id(_node: Node, _id: int, _method: StringName, _args: Array[Variant] = []):
	pass


func is_server():
	assert(false, "Provider has not implemented is_server")
	return false


func get_peer_id():
	assert(false, "Provider has not implemented get_peer_id")
	return 0
