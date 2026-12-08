extends Node

## True on phones/tablets. The "--force-mobile" user arg lets CI and desktop testers
## run the touch UI without a device (godot ... -- --force-mobile).
var is_mobile: bool = (
	OS.has_feature("mobile")
	or OS.has_feature("android")
	or OS.has_feature("ios")
	or OS.get_cmdline_user_args().has("--force-mobile")
)

@onready var is_demo = OS.has_feature("demo_build")
@onready var version = ProjectSettings.get_setting("application/config/game_version")
@onready var readable_version = "v. %s%s" % [version, " - Demo" if is_demo else ""]
