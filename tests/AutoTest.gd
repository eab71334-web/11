extends Node
## CI smoke test. Plays the game like a touch user and saves a screenshot per step.
##
## It is only registered as an autoload by .github/workflows/ui-test.yml, and it only
## runs when the game is started with:
##   godot --path . -- --autotest --force-mobile
## so it never affects real builds.

const TIMEOUT_SECONDS := 240.0

var out_dir := ""
var failures := 0


func _ready() -> void:
	if not OS.get_cmdline_user_args().has("--autotest"):
		queue_free()
		return

	out_dir = ProjectSettings.globalize_path("res://").path_join("ci_screens")
	DirAccess.make_dir_recursive_absolute(out_dir)

	get_tree().create_timer(TIMEOUT_SECONDS).timeout.connect(
		func():
			print("AUTOTEST TIMEOUT")
			get_tree().quit(2)
	)
	_run.call_deferred()


# ------------------------------------------------------------------ helpers


func log_line(msg: String) -> void:
	print("AUTOTEST ", msg)


func check(label: String, ok: bool) -> void:
	if not ok:
		failures += 1
	print("AUTOTEST ", "PASS " if ok else "FAIL ", label)


func wait_s(sec: float) -> void:
	await get_tree().create_timer(sec).timeout


func shot(shot_name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(out_dir.path_join(shot_name + ".png"))
	print("AUTOTEST shot ", shot_name, " ", img.get_size())


func scene() -> Node:
	if is_instance_valid(Router.active_scene):
		return Router.active_scene
	return get_tree().current_scene


func to_screen(p: Vector2) -> Vector2:
	# Canvas (stretched) coordinates -> real window pixels, like an OS touch event.
	return get_viewport().get_final_transform() * p


func touch(pos: Vector2, pressed: bool, index := 0) -> void:
	var ev := InputEventScreenTouch.new()
	ev.index = index
	ev.pressed = pressed
	ev.position = to_screen(pos)
	Input.parse_input_event(ev)


func drag(pos: Vector2, rel: Vector2, index := 0) -> void:
	var ev := InputEventScreenDrag.new()
	ev.index = index
	ev.position = to_screen(pos)
	ev.relative = rel
	Input.parse_input_event(ev)


func center_of(c: Control) -> Vector2:
	return c.get_global_transform_with_canvas() * (c.size / 2.0)


func tap_control(c: Control) -> void:
	var p := center_of(c)
	touch(p, true)
	await wait_s(0.12)
	touch(p, false)


func tap_at(p: Vector2) -> void:
	touch(p, true)
	await wait_s(0.12)
	touch(p, false)


func find_all(root: Node, out: Array, pred: Callable) -> void:
	for child in root.get_children():
		if pred.call(child):
			out.append(child)
		find_all(child, out, pred)


func _finish() -> void:
	log_line("DONE failures=%d" % failures)
	get_tree().quit(1 if failures > 0 else 0)


# ------------------------------------------------------------------ the test


func _run() -> void:
	var view := get_viewport().get_visible_rect().size
	log_line("start mobile=%s viewport=%s window=%s" % [Build.is_mobile, view, DisplayServer.window_get_size()])

	# 1. Main menu
	await wait_s(6.0)
	var menu := scene()
	await shot("01_main_menu")
	var offline_btn: Control = menu.get_node_or_null("%OnlineLink")
	check("main menu shows the Offline button", offline_btn != null and offline_btn.is_visible_in_tree())
	if offline_btn == null:
		_finish()
		return

	# 2. Offline submenu (tap, like a finger)
	await tap_control(offline_btn)
	await wait_s(2.0)
	await shot("02_offline_menu")
	var container: Control = menu.get_node_or_null("%OnlineContainer")
	check("tapping Offline opens the offline menu", container != null and container.visible)
	var host_btn: Control = menu.get_node_or_null("%HostGame")
	if host_btn == null or not host_btn.is_visible_in_tree():
		check("Start game button visible", false)
		_finish()
		return

	# 3. Start an offline game -> lobby
	await tap_control(host_btn)
	await wait_s(6.0)
	var lobby := scene()
	await shot("03_lobby")
	check("lobby opened", lobby != null and lobby.has_method("before_start_game"))
	check("game is offline (not online, hosting)", (not ArenaContext.online) and ArenaContext.hosting)

	# 4. Touch anywhere to join as player 1
	await tap_at(Vector2(view.x * 0.5, view.y * 0.25))
	await wait_s(2.5)
	await shot("04_lobby_joined")
	check("touch joins player 1", ArenaContext.match_data.player_slots.size() == 1)
	var p0: PlayerInput = InputManager.get_player_input(0)
	check("player 1 uses touch input", p0.is_touch())

	# 5. Start the game (solo prompt -> confirm)
	var start_btn: Control = lobby.get_node_or_null("%StartGame")
	check("Start button exists", start_btn != null)
	if start_btn != null:
		await tap_control(start_btn)
		await wait_s(1.5)
		await shot("05_solo_prompt")
		var confirm: Control = Modal.get_node_or_null("%Confirm")
		var shown := confirm != null and confirm.is_visible_in_tree()
		check("solo confirmation prompt shown", shown)
		if shown:
			await tap_control(confirm)

	# 6. Arena
	await wait_s(12.0)
	await shot("06_arena")
	var arena := scene()
	var touch_layers := []
	find_all(arena, touch_layers, func(n): return n is TouchControls)
	check("on-screen touch controls are in the game", touch_layers.size() > 0)
	var characters := []
	find_all(arena, characters, func(n): return n is Character)
	check("arena has a character", characters.size() > 0)

	if touch_layers.size() > 0:
		var tc: TouchControls = touch_layers[0]

		# 7. Jump button
		var start_pos := Vector2.ZERO
		if characters.size() > 0 and characters[0] is Node2D:
			start_pos = (characters[0] as Node2D).global_position
		var jump_pos := tc.btn_jump.get_global_rect().get_center()
		touch(jump_pos, true, 1)
		await wait_s(0.5)
		await shot("07_jump_pressed")
		touch(jump_pos, false, 1)

		# 8. Left joystick drag
		var base: Control = tc.left_joystick_base
		var c := base.global_position + base.size / 2.0
		touch(c, true, 2)
		for i in range(1, 11):
			drag(c + Vector2(70, 0) * (i / 10.0), Vector2(7, 0), 2)
			await wait_s(0.1)
		await wait_s(0.5)
		await shot("08_left_stick")
		touch(c + Vector2(70, 0), false, 2)

		var end_pos := start_pos
		if characters.size() > 0 and characters[0] is Node2D:
			end_pos = (characters[0] as Node2D).global_position
		log_line("character moved from %s to %s" % [start_pos, end_pos])
		check("character reacts to touch (moved)", start_pos.distance_to(end_pos) > 3.0)

	# 9. In-game menu button
	var menu_link: Control = arena.get_node_or_null("%InGameMenuLink")
	check("in-game menu button exists", menu_link != null)
	if menu_link != null:
		await tap_control(menu_link)
		await wait_s(1.5)
		await shot("09_ingame_menu")
		log_line("modal content after tapping menu: %s" % str(Modal.current_content))

	_finish()
