extends CanvasLayer

enum ModalContent {
	CONTROLS,
	CREDITS,
	SETTINGS,
	IN_GAME_MENU,
	LOBBY_SETTINGS,
	INFO,
	LEAVE_LOBBY_CONFIRMATION,
	START_SOLO_GAME_CONFIRMATION
}

enum ModalAction { CONFIRM, DISMISS }

enum ConfirmSounds { HAPPY, SAD }

var ModalInfoScene = preload("res://UI/Modal/ModalInfo.tscn")
var SettingsMenuScene = preload("res://UI/SettingsMenu/SettingsMenu.tscn")
var CreditsScene = preload("res://UI/Credits/Credits.tscn")
var ControlsPanelScene = preload("res://UI/ControlsPanel/ControlsPanel.tscn")
var LobbySettingsScene = preload("res://UI/LobbySettings/LobbySettings.tscn")
var InGameMenuScene = preload("res://UI/InGameMenu/InGameMenu.tscn")
var LeaveLobbyConfirmationScene = preload(
	"res://UI/LeaveLobbyConfirmation/LeaveLobbyConfirmation.tscn"
)

var BasicModalConfirmationScene = preload(
	"res://UI/BasicModalConfirmation/BasicModalConfirmation.tscn"
)

var current_content: int
var current_content_node: Node
var active_springs: Array[Spring]
var focus_on_close: Control = null

var stack_active := false
var stack: Array[Dictionary] = []

signal opened(content: ModalContent)
signal closed(content: ModalContent)
signal closed_stack
signal action_taken(action: ModalAction, content: ModalContent)


func _ready():
	reset()
	%Close.pressed.connect(close)
	%Confirm.pressed.connect(func(): close(true, ModalAction.CONFIRM))


func open_settings():
	var settings = SettingsMenuScene.instantiate()
	open({content = ModalContent.SETTINGS, content_node = settings, title = "Settings"})


func open_credits():
	var credits = CreditsScene.instantiate()
	open({content = ModalContent.CREDITS, content_node = credits, title = "Credits"})


func open_play_solo():
	show_message(
		{
			text =
			"This game is meant to be played with others. \n However, feel free to play solo to practice.",
			dismissable = true,
			confirmable = true,
			confirm_text = "Play solo",
			dismiss_text = "Go back",
			content = Modal.ModalContent.START_SOLO_GAME_CONFIRMATION
		}
	)
	return self


func open_controls(grab_focus := true):
	var controls_panel = ControlsPanelScene.instantiate()
	Modal.open(
		{
			content = ModalContent.CONTROLS,
			content_node = controls_panel,
			title = "Controls",
			grab_focus = grab_focus
		}
	)


func open_lobby_settings():
	var lobby_settings = LobbySettingsScene.instantiate()
	Modal.open(
		{
			content = ModalContent.LOBBY_SETTINGS,
			content_node = lobby_settings,
			title = "Lobby Settings"
		}
	)


func open_in_game_menu():
	start_stack()
	var in_game_menu = InGameMenuScene.instantiate()
	open({content = ModalContent.IN_GAME_MENU, content_node = in_game_menu})


func open_leave_lobby_confirmation():
	show_message(
		{
			text = "Are you sure you want to leave the lobby?",
			dismissable = true,
			confirmable = true,
			confirm_text = "Leave lobby",
			confirm_sound = ConfirmSounds.SAD,
			title = "Leave Lobby?",
			dismiss_text = "Cancel"
		}
	)

	return self


func open(props := {}):
	var content = props.get("content")
	var content_node = props.get("content_node")
	var title = props.get("title", "")
	var dismissable = props.get("dismissable", true)
	var dismiss_text = props.get("dismiss_text", "Close")

	var confirmable = props.get("confirmable", false)
	var confirm_text = props.get("confirm_text", "Confirm")
	var confirm_sound = props.get("confirm_sound", ConfirmSounds.HAPPY)

	var grab_focus = props.get("grab_focus", false)
	var return_focus_on_close = props.get("return_focus_on_close", true)
	var add_content_as_child = props.get("add_content_as_child", true)
	var allow_during_navigation = props.get("allow_during_navigation", false)

	if not allow_during_navigation and Router.navigating:
		return

	focus_on_close = get_viewport().gui_get_focus_owner() if return_focus_on_close else null

	if stack_active:
		stack.append(props.duplicate())

	if is_open():
		close(false)

	if dismissable:
		%CloseContainer.show()
		%Close.text = dismiss_text
		%Close.disabled = false
	else:
		%CloseContainer.hide()
		%Close.disabled = true

	if confirmable:
		%ConfirmContainer.show()
		%Confirm.text = confirm_text
		%Confirm.disabled = false
		%Confirm.press_sound = (
			%HappyPressSound if confirm_sound == ConfirmSounds.HAPPY else %SadPressSound
		)
	else:
		%ConfirmContainer.hide()
		%Confirm.disabled = true

	if grab_focus:
		%Content.focus_mode = Control.FOCUS_ALL
		%Content.call_deferred("grab_focus")
	else:
		%Content.focus_mode = Control.FOCUS_NONE

	%Container.visible = true
	current_content = content
	current_content_node = content_node
	if add_content_as_child:
		%Content.add_child(content_node, true)
	%Title.text = title

	content_node.hide()
	content_node.call_deferred("show")
	opened.emit(content)

	animate_open()


func show_message(props := {}):
	var info = ModalInfoScene.instantiate()
	info.get_node("%InfoText").text = props.get("text", "")
	if props.get("spinner"):
		info.get_node("%Spinner").visible = true

	props.content = props.get("content", ModalContent.INFO)

	props.content_node = info
	props.grab_focus = true

	open(props)


func animate_open():
	%Title.modulate.a = 0
	%CloseContainer.modulate.a = 0
	%ConfirmContainer.modulate.a = 0
	%Content.modulate.a = 0
	%Background.modulate.a = 0

	for spring in active_springs:
		spring.queue_free()

	active_springs = []

	await Timeout.next_process_frame()

	active_springs = [
		# Background
		(
			Spring
			. new(
				{
					add_to = self,
					animated_node = %Background,
					animated_prop = "modulate:a",
				}
			)
		),
		# Title
		(
			Spring
			. new(
				{
					add_to = self,
					animated_node = %Title,
					animated_prop = "modulate:a",
					delay = 0.05,
					stiffness = 600,
					damping = 35,
				}
			)
		),
		(
			Spring
			. new(
				{
					add_to = self,
					animated_node = %Title,
					animated_prop = "position",
					start = %Title.position - Vector2(0, 50),
					target = %Title.position,
					stiffness = 450,
					delay = 0.05,
				}
			)
		),
		# Close button
		(
			Spring
			. new(
				{
					add_to = self,
					animated_node = %CloseContainer,
					animated_prop = "modulate:a",
					delay = 0.15,
					stiffness = 600,
					damping = 35,
				}
			)
		),
		(
			Spring
			. new(
				{
					add_to = self,
					animated_node = %CloseContainer,
					animated_prop = "position",
					start = %CloseContainer.position + Vector2(0, 50),
					target = %CloseContainer.position,
					stiffness = 450,
					delay = 0.15,
				}
			)
		),
		# Confirm button
		(
			Spring
			. new(
				{
					add_to = self,
					animated_node = %ConfirmContainer,
					animated_prop = "modulate:a",
					delay = 0.15,
					stiffness = 600,
					damping = 35,
				}
			)
		),
		(
			Spring
			. new(
				{
					add_to = self,
					animated_node = %ConfirmContainer,
					animated_prop = "position",
					start = %ConfirmContainer.position + Vector2(0, 50),
					target = %ConfirmContainer.position,
					stiffness = 450,
					delay = 0.15,
				}
			)
		),
		# Content
		(
			Spring
			. new(
				{
					add_to = self,
					animated_node = %Content,
					animated_prop = "modulate:a",
					stiffness = 600,
					damping = 35,
				}
			)
		),
		(
			Spring
			. new(
				{
					add_to = self,
					animated_node = %Content,
					animated_prop = "position",
					start = %Content.position + Vector2(0, 50),
					target = %Content.position,
					stiffness = 450,
				}
			)
		)
	]


func close(pop_stack := true, close_action := ModalAction.DISMISS):
	if not is_open():
		return

	var content = current_content
	if focus_on_close and is_instance_valid(focus_on_close):
		if "suppress_next_focus_sound" in focus_on_close:
			focus_on_close.suppress_next_focus_sound = true
		focus_on_close.call_deferred("grab_focus")

	if stack_active and pop_stack:
		# Modal we just closed
		var next_in_stack = stack.pop_back()
		# This shouldn't happen, but just in case
		if next_in_stack == null or next_in_stack.content != content:
			close_stack()
			return

		# Modal to go back to
		next_in_stack = stack.pop_back()
		if next_in_stack:
			next_in_stack.add_content_as_child = false
			reset(pop_stack)
			open(next_in_stack)
			next_in_stack.content_node.show()
		else:
			close_stack()
	else:
		reset(pop_stack)
	closed.emit(content)
	action_taken.emit(close_action, content)


func reset(pop_stack := true):
	%Container.visible = false
	%Close.disabled = true
	if stack_active:
		if pop_stack:
			current_content_node.queue_free()
		else:
			current_content_node.hide()
	else:
		for child in %Content.get_children():
			child.queue_free()

	current_content = -1
	current_content_node = null


func start_stack():
	stack_active = true
	stack = []


func close_stack():
	stack_active = false
	stack = []
	reset()
	closed_stack.emit()


func is_open():
	return current_content_node != null
