extends BaseProvider
class_name GodotProvider


func register_method(
	node: Node,
	method: StringName,
	transfer_mode: RPC.TransferMode,
	rpc_mode: RPC.RPCMode,
	channel: int
):
	(
		node
		. rpc_config(
			method,
			{
				rpc_mode = map_rpc_mode(rpc_mode),
				transfer_mode = map_transfer_mode(transfer_mode),
				call_local = false,
				channel = channel,
			}
		)
	)


func call_rpc(node: Node, method: StringName, args: Array[Variant] = []):
	node.rpc.callv([method] + args)


func call_rpc_id(node: Node, id: int, method: StringName, args: Array[Variant] = []):
	node.rpc_id.callv([id, method] + args)


func is_server():
	return RPC.multiplayer.is_server()


func get_peer_id():
	return RPC.multiplayer.get_unique_id()


func get_peers():
	return Array(RPC.multiplayer.get_peers())


func map_rpc_mode(rpc_mode: RPC.RPCMode):
	match rpc_mode:
		RPC.ANY_PEER:
			return MultiplayerAPI.RPC_MODE_ANY_PEER
		RPC.AUTHORITY:
			return MultiplayerAPI.RPC_MODE_AUTHORITY


func map_transfer_mode(transfer_mode: RPC.TransferMode):
	match transfer_mode:
		RPC.RELIABLE:
			return MultiplayerPeer.TRANSFER_MODE_RELIABLE
		RPC.UNRELIABLE:
			return MultiplayerPeer.TRANSFER_MODE_UNRELIABLE
		RPC.UNRELIABLE_ORDERED:
			return MultiplayerPeer.TRANSFER_MODE_UNRELIABLE_ORDERED
