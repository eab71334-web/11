extends Node

## Direct IP multiplayer (no Steam): one device hosts, the others join by typing its IP.
## It uses Godot's ENet networking, and Steam.getSteamID() (SteamMock) returns the ENet
## peer id while it is active, so the existing lobby/slot code keeps working unchanged.

const PORT := 7777
const MAX_CLIENTS := 3

signal peer_joined(id: int)
signal peer_left(id: int)
signal connected
signal connection_failed
signal host_lost

var active := false
var hosting := false


func _ready():
	multiplayer.peer_connected.connect(
		func(id):
			if active:
				_patient(id)
				peer_joined.emit(id)
	)
	multiplayer.peer_disconnected.connect(
		func(id):
			print("DirectNet: peer %d disconnected" % id)
			if active:
				peer_left.emit(id)
	)
	multiplayer.connected_to_server.connect(func(): if active: connected.emit())
	multiplayer.connection_failed.connect(func(): if active: connection_failed.emit())
	multiplayer.server_disconnected.connect(func(): if active: host_lost.emit())


func my_id() -> int:
	if not active:
		return -1
	return multiplayer.get_unique_id()


func host() -> int:
	stop()
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(PORT, MAX_CLIENTS)
	if err != OK:
		return err
	_tune(peer)
	multiplayer.multiplayer_peer = peer
	active = true
	hosting = true
	return OK


func join(ip: String) -> int:
	stop()
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(ip, PORT)
	if err != OK:
		return err
	_tune(peer)
	multiplayer.multiplayer_peer = peer
	active = true
	hosting = false
	return OK


# Loading a level can freeze a weak phone for several seconds. ENet must not treat that as a
# lost connection (default is about 5 s), so wait much longer before giving up on a peer.
func _patient(id: int):
	var peer := multiplayer.multiplayer_peer
	if peer is ENetMultiplayerPeer:
		var packet_peer: ENetPacketPeer = peer.get_peer(id)
		if packet_peer:
			packet_peer.set_timeout(64, 30000, 120000)


# Smaller packets = less lag on Wi-Fi / hotspots. Both sides must use the same compression.
func _tune(peer: ENetMultiplayerPeer):
	if peer.host:
		peer.host.compress(ENetConnection.COMPRESS_FASTLZ)


func stop():
	if not active:
		return
	print("DirectNet: stop() called")
	print_stack()
	active = false
	hosting = false
	var peer := multiplayer.multiplayer_peer
	if peer is ENetMultiplayerPeer:
		peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()


func kick(peer_id: int):
	print("DirectNet: kick(%d)" % peer_id)
	print_stack()
	var peer := multiplayer.multiplayer_peer
	if active and hosting and peer is ENetMultiplayerPeer:
		peer.disconnect_peer(peer_id)


## Local IPv4 addresses a friend on the same Wi-Fi can type in
func local_ips() -> Array[String]:
	var result: Array[String] = []
	for address in IP.get_local_addresses():
		if address.count(".") != 3 or address.begins_with("127.") or address.begins_with("169.254."):
			continue
		result.append(address)
	# Home networks first (192.168.x.x), then the rest
	result.sort_custom(func(a, b): return a.begins_with("192.168.") and not b.begins_with("192.168."))
	return result
