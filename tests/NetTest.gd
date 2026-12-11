extends Node
## CI network test: two game instances on one machine. The host opens "Host Game", the client
## joins through the real "Join Game" screen using 127.0.0.1, both enter the arena together.
## Registered as an autoload only by .github/workflows/net-test.yml; run with
##   godot --path . -- --nettest=host|client --force-mobile

var role := ""
var failures := 0
var out_dir := ""


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--nettest="):
			role = a.get_slice("=", 1)
	if role == "":
		queue_free()
		return
	out_dir = ProjectSettings.globalize_path("res://").path_join("ci_net_" + role)
	DirAccess.make_dir_recursive_absolute(out_dir)
	get_tree().create_timer(220.0).timeout.connect(
		func():
			print("NETTEST ", role, " TIMEOUT")
			get_tree().quit(2)
	)
	_run.call_deferred()


func log_line(msg: String) -> void:
	print("NETTEST ", role, " ", msg)


func check(label: String, ok: bool) -> void:
	if not ok:
		failures += 1
	print("NETTEST ", role, " ", "PASS " if ok else "FAIL ", label)


func wait_s(sec: float) -> void:
	await get_tree().create_timer(sec).timeout


func shot(shot_name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out_dir.path_join(shot_name + ".png"))


func scene() -> Node:
	if is_instance_valid(Router.active_scene):
		return Router.active_scene
	return get_tree().current_scene


func to_screen(p: Vector2) -> Vector2:
	return get_viewport().get_final_transform() * p


func touch(pos: Vector2, pressed: bool, index := 0) -> void:
	var ev := InputEventScreenTouch.new()
	ev.index = index
	ev.pressed = pressed
	ev.position = to_screen(pos)
	Input.parse_input_event(ev)


func tap_control(c: Control) -> void:
	var p: Vector2 = c.get_global_transform_with_canvas() * (c.size / 2.0)
	touch(p, true)
	await wait_s(0.12)
	touch(p, false)


func find_all(root: Node, out: Array, pred: Callable) -> void:
	for child in root.get_children():
		if pred.call(child):
			out.append(child)
		find_all(child, out, pred)


func drag(pos: Vector2, rel: Vector2, index := 0) -> void:
	var ev := InputEventScreenDrag.new()
	ev.index = index
	ev.position = to_screen(pos)
	ev.relative = rel
	Input.parse_input_event(ev)


func characters() -> Array:
	var out := []
	find_all(scene(), out, func(n): return n is Character)
	return out


func _finish() -> void:
	log_line("DONE failures=%d" % failures)
	get_tree().quit(1 if failures > 0 else 0)


func _wait_for(cond: Callable, max_s: float) -> bool:
	var t := 0.0
	while t < max_s:
		if cond.call():
			return true
		await wait_s(1.0)
		t += 1.0
	return cond.call()


func _run() -> void:
	if role == "host":
		await _run_host()
	else:
		await _run_client()
	_finish()


# The lobby is also a small arena with characters, so make sure the real match has started
func _in_arena_with(count: int) -> bool:
	return is_instance_valid(scene()) and scene().has_method("shuffle_levels") and characters().size() >= count


func _check_arena(label: String) -> void:
	var chars := characters()
	check(label + ": arena is running (characters present)", chars.size() >= 1)
	check(label + ": connection still alive", DirectNet.active and RPC.get_peers().size() == 1)
	log_line("%s: characters=%d peers=%s ping=%s" % [label, chars.size(), RPC.get_peers(), RPC.get_ping_ms()])


func _run_host() -> void:
	await wait_s(6.0)
	var menu := scene()
	await tap_control(menu.get_node("%OnlineLink"))
	await wait_s(2.0)
	await tap_control(menu.get_node("%HostIp"))
	await wait_s(6.0)
	var lobby := scene()
	check("host lobby opened", lobby != null and lobby.has_method("before_start_game"))
	check("host is hosting an online direct game", ArenaContext.hosting and ArenaContext.online and DirectNet.active)
	var joined := await _wait_for(func(): return ArenaContext.match_data.player_slots.size() >= 2, 90.0)
	check("a second phone joined the lobby", joined)
	await shot("host_lobby")
	if not joined:
		return
	await wait_s(3.0)
	var start_btn: Control = lobby.get_node_or_null("%StartGame")
	check("host has a Start button", start_btn != null)
	if start_btn == null:
		return
	await tap_control(start_btn)
	var arena_ok := await _wait_for(func(): return _in_arena_with(2), 60.0)
	check("host reached the arena with 2 characters", arena_ok)
	await wait_s(4.0)
	await shot("host_arena")
	_check_arena("host +4s")
	# the joined phone pushes its left stick: the host must receive that as player 1's input
	var moved := await _wait_for(
		func(): return InputManager.get_player_input(1).synced_input_vectors["LH_MOVE"].length() > 0.3, 14.0
	)
	check("host receives the joined phone's stick movement", moved)
	await wait_s(12.0)
	_check_arena("host +16s")
	await wait_s(15.0)
	_check_arena("host +31s")
	await wait_s(20.0)  # keep the host up until the client finished its own checks


func _run_client() -> void:
	await wait_s(16.0)
	var menu := scene()
	await tap_control(menu.get_node("%OnlineLink"))
	await wait_s(2.0)
	await tap_control(menu.get_node("%JoinGame"))
	await wait_s(1.5)
	await shot("client_ip_dialog")
	var edits := []
	find_all(menu, edits, func(n): return n is LineEdit)
	check("IP entry box shown", edits.size() > 0)
	if edits.is_empty():
		return
	edits[0].text = "127.0.0.1"
	var buttons := []
	find_all(menu, buttons, func(n): return n is Button and n.text == "Join")
	check("Join button shown", buttons.size() > 0)
	if buttons.is_empty():
		return
	await tap_control(buttons[0])
	var in_lobby := await _wait_for(
		func(): return is_instance_valid(scene()) and scene().has_method("before_start_game"), 40.0
	)
	check("client reached the host's lobby", in_lobby)
	if not in_lobby:
		await shot("client_failed")
		return
	check("client is a joined (not hosting) online player", ArenaContext.online and not ArenaContext.hosting)
	var has_slot := await _wait_for(func(): return ArenaContext.match_data.player_slots.size() >= 2, 30.0)
	check("client sees both players in the lobby", has_slot)
	await shot("client_lobby")
	var arena_ok := await _wait_for(func(): return _in_arena_with(2), 90.0)
	check("client entered the game with 2 characters", arena_ok)
	await wait_s(4.0)
	await shot("client_arena")
	_check_arena("client +4s")
	var tcs := get_tree().get_nodes_in_group("touch_controls")
	check("client has on-screen controls in the arena", tcs.size() > 0)
	if tcs.size() > 0:
		var tc: TouchControls = tcs[0]
		var c: Vector2 = tc.left_joystick_base.get_global_rect().get_center()
		touch(c, true, 7)
		await wait_s(0.1)
		drag(c + Vector2(tc.stick_r * 0.7, 0), Vector2(tc.stick_r * 0.7, 0), 7)
		await wait_s(0.5)
		var my_index := 1
		for slot in ArenaContext.match_data.player_slots:
			if slot.player_steam_id == Steam.getSteamID():
				my_index = slot.player_index
		var mine: Vector2 = InputManager.get_player_input(my_index).get_vector("LH_MOVE")
		check("client's own stick drives its own player (index %d)" % my_index, my_index != 0 and mine.length() > 0.3)
	await wait_s(12.0)
	_check_arena("client +16s")
	await wait_s(15.0)
	_check_arena("client +31s")
	await wait_s(25.0)  # the host may enter the match later: stay connected until it is done
