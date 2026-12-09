extends Node

const LOBBY_TYPE_FRIENDS_ONLY = -1
const P2P_SEND_RELIABLE = -1
const P2P_SEND_UNRELIABLE_NO_DELAY = -1

signal avatar_loaded
signal lobby_created
signal lobby_joined
signal lobby_invite
signal join_requested
signal p2p_session_connect_fail
signal p2p_session_request
signal lobby_chat_update
signal lobby_data_update
signal lobby_message


func _ready():
	prints("Steam mocked")


func getSteamID():
	# During a direct IP game the ENet peer id is this device's player id
	return DirectNet.my_id()


func getPersonaName():
	if DirectNet.active:
		return "%s %d" % [OS.get_model_name(), DirectNet.my_id()]
	return "Mocked Steam User"


func isSubscribed():
	return true


func steamInitEx(_a, _b, _c):
	return {"status": 1}


func getLobbyOwner(_a):
	return -1


func steamShutdown():
	return true


func getPlayerAvatar(_a, _b):
	return null


func getFriendPeronaName(_a):
	return "Mocked Steam User"


func createLobby(_a, _b):
	return null


func getAvailableP2PPacketSize(_a):
	return 0
