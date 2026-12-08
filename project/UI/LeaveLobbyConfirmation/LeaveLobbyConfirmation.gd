extends Control

var menu_items: Array[Node]
var on_leave_callable: Callable


func _ready():
	menu_items = %MenuItemContainer.get_children() as Array[Node]
	menu_items[0].suppress_next_focus_sound = true
	menu_items[0].call_deferred("grab_focus")

	for item in menu_items:
		item.mouse_entered.connect(func(): _on_mouse_entered(item))
		item.set_focus_mode(FOCUS_ALL)

	%LeaveLobby.pressed.connect(_on_leave_pressed)
	%Cancel.pressed.connect(_on_cancel_pressed)


# Treat hover as focus to make hover/focus + controller more seamless
func _on_mouse_entered(item):
	item.call_deferred("grab_focus")


func _on_leave_pressed():
	on_leave_callable.call()
	Modal.close()


func _on_cancel_pressed():
	Modal.close()
