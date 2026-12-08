extends BaseProvider

class_name SteamworksProvider


func register_method(
	node: Node,
	method: StringName,
	_transfer_mode: RPC.TransferMode,
	_rpc_mode: RPC.RPCMode,
	_channel: int
):
	var rpc_mode = map_rpc_mode(_rpc_mode)
	var transfer_mode = map_transfer_mode(_transfer_mode)
	var channel = map_channel(_channel, transfer_mode)

	SteamNetwork.register_rpc(node, method, transfer_mode, rpc_mode, channel)


func call_rpc(node: Node, method: StringName, args: Array[Variant] = []):
	SteamNetwork.rpc_all_clients(node, method, args)


func call_rpc_id(node: Node, id: int, method: StringName, args: Array[Variant] = []):
	SteamNetwork.rpc_on_client(id, node, method, args)


func is_server():
	return SteamNetwork.is_server()


func get_peer_id():
	return Steam.getSteamID()


func get_peers():
	return SteamNetwork.get_peers().values().map(func(p): return p.steam_id)


func map_rpc_mode(rpc_mode: RPC.RPCMode) -> int:
	match rpc_mode:
		RPC.AUTHORITY:
			return SteamNetwork.PERMISSION.SERVER
		_:
			return SteamNetwork.PERMISSION.CLIENT_ALL


func map_transfer_mode(transfer_mode: RPC.TransferMode) -> int:
	match transfer_mode:
		RPC.RELIABLE:
			return Steam.P2P_SEND_RELIABLE
		_:
			# TODO: Compare with Steam.P2P_SEND_UNRELIABLE
			return Steam.P2P_SEND_UNRELIABLE_NO_DELAY


func map_channel(channel: int, transfer_mode: int) -> int:
	if channel == 0:
		match transfer_mode:
			Steam.P2P_SEND_RELIABLE:
				return 0
			_:
				return 1
	return channel
