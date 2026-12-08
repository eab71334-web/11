extends Node

@onready var is_demo = OS.has_feature("demo_build")
@onready var version = ProjectSettings.get_setting("application/config/game_version")
@onready var readable_version = "v. %s%s" % [version, " - Demo" if is_demo else ""]
