extends Node

const APP_ID = 2643290
const DEMO_APP_ID = 2982280


func _ready():
	# OnlineLocalSandbox sets up the GodotProvider, so we don't want to set up the Steamworks provider here.
	# This is a bit of a hack, but it works for now.
	var scene := get_tree().current_scene
	if scene == null or scene.name != &"OnlineLocalSandbox":
		# Phones have no Steam: they use Godot's own networking (direct IP games)
		RPC.initialize_provider(RPC.GODOT_RPC if Build.is_mobile else RPC.STEAMWORKS_RPC)

	initialize()


func initialize():
	var initialize_response: Dictionary = Steam.steamInitEx(
		true, DEMO_APP_ID if Build.is_demo else APP_ID, true
	)
	if initialize_response["status"] > 0:
		Console.log("Failed to initialize Steam: %s" % initialize_response)

	var is_owned: bool = Steam.isSubscribed()
	var steam_id: int = Steam.getSteamID()
	var steam_username: String = Steam.getPersonaName()

	(
		Console
		. log(
			{
				"is_owned": is_owned,
				"steam_id": steam_id,
				"steam_username": steam_username,
			}
		)
	)
