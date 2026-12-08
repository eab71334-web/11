extends Control

var menu_items: Array[Node]


func _ready():
	menu_items = %MenuItemContainer.get_children() as Array[Node]
	menu_items[0].suppress_next_focus_sound = true
	menu_items[0].call_deferred("grab_focus")

	for item in menu_items:
		item.mouse_entered.connect(func(): _on_mouse_entered(item))
		item.set_focus_mode(FOCUS_ALL)

	%ViewControlsLink.pressed.connect(_on_view_controls_pressed)
	%SettingsLink.pressed.connect(_on_settings_pressed)
	%MainMenuLink.pressed.connect(_on_main_menu_pressed)


# Treat hover as focus to make hover/focus + controller more seamless
func _on_mouse_entered(item):
	item.call_deferred("grab_focus")


func _on_view_controls_pressed():
	Modal.open_controls()


func _on_settings_pressed():
	Modal.open_settings()


func _on_main_menu_pressed():
	Modal.close()
	Router.navigate_to_main_menu()
