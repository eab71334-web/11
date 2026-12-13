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
	var tex_mb := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) / 1048576
	var static_mb := OS.get_static_memory_usage() / 1048576
	var peak_mb := OS.get_static_memory_peak_usage() / 1048576
	print("AUTOTEST mem static=%dMB peak=%dMB textures=%dMB" % [static_mb, peak_mb, tex_mb])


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

	# 4. On phones player 1 joins by itself
	await wait_s(3.0)
	await shot("04_lobby_joined")
	check("player 1 joins automatically", ArenaContext.match_data.player_slots.size() == 1)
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
		if characters.size() > 0 and is_instance_valid(characters[0]):
			start_pos = characters[0].body.global_position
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
		var still_alive := characters.size() > 0 and is_instance_valid(characters[0])
		if still_alive:
			end_pos = characters[0].body.global_position
		log_line("character moved from %s to %s" % [start_pos, end_pos])
		if still_alive:
			check("character reacts to touch (moved)", start_pos.distance_to(end_pos) > 3.0)
		else:
			log_line("round already ended (solo), skipping move check")

	# 9. Visible menu button (no Esc key on a phone)
	if touch_layers.size() > 0:
		var tc2: TouchControls = touch_layers[0]
		check("touch UI has a visible menu button", tc2.btn_menu != null)
		if tc2.btn_menu != null:
			await tap_control(tc2.btn_menu)
			await wait_s(1.5)
			await shot("09_ingame_menu")
			check("tapping the menu button opens the in-game menu", Modal.is_open())

	# 10. Edit the touch layout from Settings
	if touch_layers.size() > 0:
		var tc3: TouchControls = touch_layers[0]
		if Modal.is_open():
			Modal.close()
			await wait_s(0.6)
		Modal.open_settings()
		await wait_s(1.2)
		await shot("10_settings")
		var edit_btns := []
		find_all(get_tree().root, edit_btns, func(n): return n is Button and n.name == &"EditTouchLayout")
		check("settings has an Edit Touch Buttons button", edit_btns.size() > 0)
		if edit_btns.size() > 0:
			await tap_control(edit_btns[0])
			await wait_s(1.2)
			check("layout editor opens", tc3.edit_mode and tc3.edit_panel.visible)
			await shot("11_layout_editor")
			var from := tc3.btn_jump.get_global_rect().get_center()
			var to := from + Vector2(200, -150)
			touch(from, true, 3)
			await wait_s(0.15)
			for i in range(1, 9):
				drag(from.lerp(to, i / 8.0), (to - from) / 8.0, 3)
				await wait_s(0.05)
			touch(to, false, 3)
			await wait_s(0.3)
			var moved: Vector2 = tc3.btn_jump.get_global_rect().get_center()
			log_line("jump button moved from %s to %s" % [from, moved])
			check("dragging moves the button", moved.distance_to(to) < 12.0)
			check("layout is saved", FileAccess.file_exists("user://touch_layout.json"))
			await shot("12_layout_moved")
			var done_btns := []
			find_all(tc3, done_btns, func(n): return n is Button and n.name == &"DoneButton")
			if done_btns.size() > 0:
				await tap_control(done_btns[0])
				await wait_s(0.5)
			check("Done closes the editor", not tc3.edit_mode)

	# 11. Two fingers at once (both thumbs), then both lifted in the same instant
	if touch_layers.size() > 0:
		var tc4: TouchControls = touch_layers[0]
		var lc: Vector2 = tc4.left_joystick_base.get_global_rect().get_center()
		var rc: Vector2 = tc4.right_joystick_base.get_global_rect().get_center()
		touch(lc, true, 5)
		touch(rc, true, 6)
		await wait_s(0.1)
		drag(lc + Vector2(60, 0), Vector2(60, 0), 5)
		drag(rc + Vector2(-60, 0), Vector2(-60, 0), 6)
		await wait_s(0.2)
		check("both sticks active with two fingers", tc4.left_touch_index == 5 and tc4.right_touch_index == 6)
		await shot("13_two_fingers")
		touch(lc + Vector2(60, 0), false, 5)
		touch(rc + Vector2(-60, 0), false, 6)
		await wait_s(0.2)
		check("both fingers lifted: sticks released", tc4.left_touch_index == -1 and tc4.right_touch_index == -1)
		var pin: PlayerInput = InputManager.get_player_input(0)
		check("no movement left stuck after lifting", pin.get_vector("LH_MOVE") == Vector2.ZERO and pin.get_vector("RH_MOVE") == Vector2.ZERO)

	# 12. Tap-to-lock grab (setting): tap = hold the grab, tap again = let go
	if touch_layers.size() > 0:
		var tc5: TouchControls = touch_layers[0]
		TouchControls.write_grab_lock(get_tree(), true)
		await wait_s(0.4)
		var pin2: PlayerInput = InputManager.get_player_input(0)
		await tap_control(tc5.btn_lh_grab)
		await wait_s(0.3)
		check("lock mode: one tap keeps the grab held", pin2.is_action_pressed("LH_GRAB"))
		await shot("14_grab_locked")
		await tap_control(tc5.btn_lh_grab)
		await wait_s(0.3)
		check("lock mode: second tap lets go", not pin2.is_action_pressed("LH_GRAB"))
		TouchControls.write_grab_lock(get_tree(), false)
		await wait_s(0.3)
		await tap_control(tc5.btn_lh_grab)
		await wait_s(0.3)
		check("normal mode: tap releases again right away", not pin2.is_action_pressed("LH_GRAB"))

	# 13. Auto quality: a slow phone loses the costliest effects first, one at a time
	MobilePerformance.set_mode("auto")
	var prefs: UserPreferences = Settings.user_prefs
	check("auto quality starts at full quality", prefs.enable_shadows and prefs.enable_lights and prefs.particle_density == 100)
	MobilePerformance.fps_override = func(): return 20.0
	MobilePerformance.in_match_time = 100.0
	for i in range(2):
		MobilePerformance.window_time = MobilePerformance.WINDOW_SECONDS
		MobilePerformance.window_frames = 100
		MobilePerformance._process(0.016)
	check("slow phone: shadows switched off first, then lights", not prefs.enable_shadows and not prefs.enable_lights and prefs.enable_background_effects)
	MobilePerformance.fps_override = func(): return 60.0
	for i in range(2):
		MobilePerformance.window_time = MobilePerformance.WINDOW_SECONDS
		MobilePerformance.window_frames = 100
		MobilePerformance._process(0.016)
	check("smooth again: tuning stops, background kept", MobilePerformance.tuning_done and prefs.enable_background_effects)
	MobilePerformance.fps_override = Callable()
	MobilePerformance.set_mode("high")

	_finish()
