extends CanvasLayer

## TouchControls: on-screen controls for phones (iOS / Android).
## Sticks move the hands, shoulder buttons grab, round buttons jump / punch.
## Layout, size and opacity can be edited in the game (the "UI" button) and are saved.

class_name TouchControls

const FONT: Font = preload("res://Resources/Fonts/CherryBombOne-Regular.ttf")
const CREAM := Color(0.839, 0.831, 0.761)
const INK := Color(0.2, 0.15, 0.1)
const SAVE_PATH := "user://touch_layout.json"
const BASE_STICK := 250.0   # stick radius
const BASE_BUTTON := 230.0  # round button diameter
const JOYSTICK_DEAD := 0.15
const MOVABLE := ["lstick", "rstick", "jump", "action", "lgrab", "rgrab"]

var ui_scale := 1.0
var ui_opacity := 0.85
var saved_pos := {}  # id -> Vector2 (fraction of the screen)

var hud: Control
var overlay: Control
var edit_panel: PanelContainer
var left_joystick_base: Control
var left_joystick_knob: Control
var right_joystick_base: Control
var right_joystick_knob: Control
var btn_jump: TouchButton
var btn_lh_grab: ShoulderButton
var btn_rh_grab: ShoulderButton
var btn_action: TouchButton
var btn_menu: TouchButton = null
var btn_edit: TouchButton = null
var menu_callback := Callable()
var movables := {}

var left_touch_index := -1
var right_touch_index := -1
var stick_r := BASE_STICK
var tracked := {}  # touch index -> [position, color]

var edit_mode := false
var drag_id := ""
var drag_index := -1
var drag_offset := Vector2.ZERO
var size_slider: HSlider
var opacity_slider: HSlider

var player_input: PlayerInput = null
var grab_lock := false  # setting: L2 / R2 tap-to-hold instead of hold-to-grab
var standalone := false  # created only to edit the layout (from the main menu)

signal lh_vector_changed(v: Vector2)
signal rh_vector_changed(v: Vector2)
signal jump_pressed
signal jump_released
signal lh_grab_pressed
signal lh_grab_released
signal rh_grab_pressed
signal rh_grab_released
signal action_pressed_signal
signal action_released_signal


func _ready():
	if not Build.is_mobile:
		if not OS.is_debug_build():
			queue_free()
			return

	layer = 1  # below Modal (2) so menus cover the controls
	add_to_group("touch_controls")
	_load_layout()
	overlay = Control.new()
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.draw.connect(_draw_overlay)
	add_child(overlay)
	_build_edit_panel()
	_rebuild()
	set_process_input(true)


# Opens the layout editor: on the live controls during a match, or on a standalone copy
# when there are none (main menu). Called from Settings.
static func open_editor_soon(tree: SceneTree):
	await tree.create_timer(0.4).timeout
	open_editor(tree)


static func open_editor(tree: SceneTree):
	var existing := tree.get_nodes_in_group("touch_controls")
	if not existing.is_empty():
		existing[0]._set_edit(true)
		return
	var tc := TouchControls.new()
	tc.standalone = true
	tree.root.add_child(tc)
	tc._set_edit(true)


# Phone calls, notifications or iOS gestures can swallow finger-up events: never keep a
# button or stick "stuck" when that happens.
func _notification(what: int):
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		if overlay != null and hud != null:
			_release_all()


# Settings (works from the main menu too, where no TouchControls node exists)
static func read_grab_lock() -> bool:
	if not FileAccess.file_exists(SAVE_PATH):
		return false
	var data = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	return typeof(data) == TYPE_DICTIONARY and bool(data.get("grab_lock", false))


static func write_grab_lock(tree: SceneTree, value: bool):
	var data := {}
	if FileAccess.file_exists(SAVE_PATH):
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
		if typeof(parsed) == TYPE_DICTIONARY:
			data = parsed
	data["grab_lock"] = value
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(data))
		f.close()
	for tc in tree.get_nodes_in_group("touch_controls"):
		tc.grab_lock = value
		tc._rebuild()


# ==================  layout  ==================

func _vs() -> Vector2:
	return get_viewport().get_visible_rect().size


func _default_center(id: String) -> Vector2:
	var vs := _vs()
	var r := BASE_STICK * ui_scale
	var b := BASE_BUTTON * ui_scale
	var sy := vs.y - r - 60.0
	var lx := 70.0 + r
	var rx := vs.x - 70.0 - r
	var sw := 560.0 * ui_scale
	var sh := 250.0 * ui_scale
	match id:
		"lstick": return Vector2(lx, sy)
		"rstick": return Vector2(rx, sy)
		"jump": return Vector2(lx + r + 0.75 * b, sy - 0.2 * b)
		"action": return Vector2(rx - r - 0.75 * b, sy - 0.2 * b)
		"lgrab": return Vector2(18.0 + sw / 2.0, 14.0 + sh / 2.0)
		"rgrab": return Vector2(vs.x - 18.0 - sw / 2.0, 14.0 + sh / 2.0)
	return vs / 2.0


func _center(id: String) -> Vector2:
	if saved_pos.has(id):
		return (saved_pos[id] as Vector2) * _vs()
	return _default_center(id)


func _rebuild():
	if hud and btn_lh_grab:
		_release_all()
	if hud:
		remove_child(hud)
		hud.queue_free()
	left_touch_index = -1
	right_touch_index = -1
	tracked.clear()
	movables.clear()

	hud = Control.new()
	hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.modulate.a = ui_opacity
	add_child(hud)
	move_child(hud, 0)

	stick_r = BASE_STICK * ui_scale
	var b := BASE_BUTTON * ui_scale

	left_joystick_base = _make_joystick_base(_center("lstick"))
	left_joystick_knob = _make_joystick_knob(left_joystick_base, Color(1.0, 0.6, 0.2), "L")
	right_joystick_base = _make_joystick_base(_center("rstick"))
	right_joystick_knob = _make_joystick_knob(right_joystick_base, Color(0.9, 0.3, 0.3), "R")

	var sh_size := Vector2(560.0, 250.0) * ui_scale
	btn_lh_grab = ShoulderButton.new(true, Color(1.0, 0.6, 0.2), _center("lgrab"), sh_size)
	btn_rh_grab = ShoulderButton.new(false, Color(0.9, 0.3, 0.3), _center("rgrab"), sh_size)
	btn_lh_grab.lock_mode = grab_lock
	btn_rh_grab.lock_mode = grab_lock
	hud.add_child(btn_lh_grab)
	hud.add_child(btn_rh_grab)

	btn_jump = TouchButton.new("", Color(0.3, 0.6, 1.0), "up", _center("jump"), b)
	btn_action = TouchButton.new("PUNCH", Color(0.4, 0.8, 0.35), "", _center("action"), b)
	hud.add_child(btn_jump)
	hud.add_child(btn_action)

	movables = {
		"lstick": left_joystick_base,
		"rstick": right_joystick_base,
		"jump": btn_jump,
		"action": btn_action,
		"lgrab": btn_lh_grab,
		"rgrab": btn_rh_grab,
	}

	btn_menu = null
	btn_edit = null
	if menu_callback.is_valid():
		var vs := _vs()
		var sz := 190.0 * ui_scale
		btn_menu = TouchButton.new("", Color(0.35, 0.3, 0.25), "pause", Vector2(vs.x / 2.0, 14.0 + sz / 2.0), sz)
		hud.add_child(btn_menu)
		btn_menu.button_pressed_signal.connect(menu_callback)

	btn_jump.button_pressed_signal.connect(func(): jump_pressed.emit())
	btn_jump.button_released_signal.connect(func(): jump_released.emit())
	btn_lh_grab.button_pressed_signal.connect(func(): lh_grab_pressed.emit())
	btn_lh_grab.button_released_signal.connect(func(): lh_grab_released.emit())
	btn_rh_grab.button_pressed_signal.connect(func(): rh_grab_pressed.emit())
	btn_rh_grab.button_released_signal.connect(func(): rh_grab_released.emit())
	btn_action.button_pressed_signal.connect(func(): action_pressed_signal.emit())
	btn_action.button_released_signal.connect(func(): action_released_signal.emit())
	overlay.queue_redraw()


func add_menu_button(callback: Callable):
	menu_callback = callback
	_rebuild()


func _save_layout():
	var pos := {}
	for id in saved_pos:
		pos[id] = [saved_pos[id].x, saved_pos[id].y]
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({scale = ui_scale, opacity = ui_opacity, pos = pos, grab_lock = grab_lock}))
		f.close()


func _load_layout():
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var data = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	if typeof(data) != TYPE_DICTIONARY:
		return
	ui_scale = clampf(float(data.get("scale", 1.0)), 0.6, 1.5)
	ui_opacity = clampf(float(data.get("opacity", 0.85)), 0.3, 1.0)
	grab_lock = bool(data.get("grab_lock", false))
	var pos = data.get("pos", {})
	if typeof(pos) == TYPE_DICTIONARY:
		for id in pos:
			var a = pos[id]
			if id in MOVABLE and typeof(a) == TYPE_ARRAY and a.size() == 2:
				saved_pos[id] = Vector2(clampf(float(a[0]), 0.0, 1.0), clampf(float(a[1]), 0.0, 1.0))


# ==================  edit mode  ==================

func _build_edit_panel():
	edit_panel = PanelContainer.new()
	var st := StyleBoxFlat.new()
	st.bg_color = CREAM
	st.border_color = INK
	st.set_border_width_all(8)
	st.set_corner_radius_all(36)
	st.set_content_margin_all(36)
	edit_panel.add_theme_stylebox_override("panel", st)
	edit_panel.visible = false
	edit_panel.custom_minimum_size = Vector2(820, 0)
	add_child(edit_panel)
	edit_panel.set_anchors_preset(Control.PRESET_CENTER)
	edit_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	edit_panel.grow_vertical = Control.GROW_DIRECTION_BOTH

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 22)
	edit_panel.add_child(box)

	var title := Label.new()
	title.text = "Controls Layout"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_override("font", FONT)
	title.add_theme_font_size_override("font_size", 64)
	title.add_theme_color_override("font_color", INK)
	box.add_child(title)

	var hint := Label.new()
	hint.text = "Drag any button to move it"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_override("font", FONT)
	hint.add_theme_font_size_override("font_size", 38)
	hint.add_theme_color_override("font_color", INK.lightened(0.3))
	box.add_child(hint)

	size_slider = _slider_row(box, "Size", 0.6, 1.5, ui_scale)
	opacity_slider = _slider_row(box, "Opacity", 0.3, 1.0, ui_opacity)
	size_slider.value_changed.connect(func(v):
		ui_scale = v
		saved_pos.clear()
		_rebuild()
		_apply_edit_visuals())
	opacity_slider.value_changed.connect(func(v):
		ui_opacity = v
		if hud:
			hud.modulate.a = v)
	size_slider.drag_ended.connect(func(_c): _save_layout())
	opacity_slider.drag_ended.connect(func(_c): _save_layout())

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 30)
	box.add_child(row)
	var reset := _panel_button("Reset", Color(0.92, 0.55, 0.45))
	var done := _panel_button("Done", Color(0.55, 0.85, 0.5))
	done.name = "DoneButton"
	row.add_child(reset)
	row.add_child(done)
	reset.pressed.connect(func():
		saved_pos.clear()
		ui_scale = 1.0
		ui_opacity = 0.85
		size_slider.set_value_no_signal(ui_scale)
		opacity_slider.set_value_no_signal(ui_opacity)
		_rebuild()
		_save_layout()
		_apply_edit_visuals())
	done.pressed.connect(func(): _set_edit(false))


func _slider_row(parent: Control, text: String, lo: float, hi: float, value: float) -> HSlider:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 24)
	parent.add_child(row)
	var label := Label.new()
	label.text = text
	label.custom_minimum_size = Vector2(220, 0)
	label.add_theme_font_override("font", FONT)
	label.add_theme_font_size_override("font_size", 48)
	label.add_theme_color_override("font_color", INK)
	row.add_child(label)

	var slider := HSlider.new()
	slider.min_value = lo
	slider.max_value = hi
	slider.step = 0.05
	slider.value = value
	slider.custom_minimum_size = Vector2(500, 80)
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var track := StyleBoxFlat.new()
	track.bg_color = INK.lightened(0.5)
	track.set_corner_radius_all(14)
	track.content_margin_top = 14
	track.content_margin_bottom = 14
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(0.55, 0.85, 0.5)
	fill.set_corner_radius_all(14)
	fill.content_margin_top = 14
	fill.content_margin_bottom = 14
	slider.add_theme_stylebox_override("slider", track)
	slider.add_theme_stylebox_override("grabber_area", fill)
	slider.add_theme_stylebox_override("grabber_area_highlight", fill)
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.72, 0.78, 0.98])
	grad.colors = PackedColorArray([Color.WHITE, Color.WHITE, INK, INK])
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 72
	tex.height = 72
	slider.add_theme_icon_override("grabber", tex)
	slider.add_theme_icon_override("grabber_highlight", tex)
	row.add_child(slider)
	return slider


func _panel_button(text: String, color: Color) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(300, 110)
	button.add_theme_font_override("font", FONT)
	button.add_theme_font_size_override("font_size", 54)
	button.add_theme_color_override("font_color", INK)
	button.add_theme_color_override("font_pressed_color", INK)
	button.add_theme_color_override("font_hover_color", INK)
	button.add_theme_color_override("font_focus_color", INK)
	for state in ["normal", "hover", "pressed", "focus"]:
		var box := StyleBoxFlat.new()
		box.bg_color = color.darkened(0.15) if state == "pressed" else color
		box.set_corner_radius_all(24)
		box.border_width_bottom = 10
		box.border_color = color.darkened(0.4)
		button.add_theme_stylebox_override(state, box)
	return button


func _set_edit(on: bool):
	edit_mode = on
	if on:
		_release_all()
	layer = 10 if on else 1
	if not on and standalone:
		queue_free()
		return
	edit_panel.visible = on
	drag_id = ""
	drag_index = -1
	_apply_edit_visuals()


func _apply_edit_visuals():
	overlay.queue_redraw()


func _release_all():
	for ctrl in [btn_jump, btn_action, btn_lh_grab, btn_rh_grab]:
		if ctrl and ctrl.touch_index != -1:
			ctrl.touch_index = -1
			ctrl.queue_redraw()
			ctrl.button_released_signal.emit()
	if left_touch_index != -1:
		left_touch_index = -1
		_reset_joystick(left_joystick_knob)
		lh_vector_changed.emit(Vector2.ZERO)
	if right_touch_index != -1:
		right_touch_index = -1
		_reset_joystick(right_joystick_knob)
		rh_vector_changed.emit(Vector2.ZERO)
	tracked.clear()
	for sb in [btn_lh_grab, btn_rh_grab]:
		if sb:
			sb.release_lock()
	overlay.queue_redraw()


func _edit_input(event: InputEvent):
	if event is InputEventScreenTouch:
		if event.pressed:
			if btn_edit and btn_edit._check_touch(event):
				return
			if drag_index != -1:
				return
			var best := ""
			var best_dist := INF
			for id in movables:
				var node: Control = movables[id]
				if node.get_global_rect().grow(24.0).has_point(event.position):
					var d: float = event.position.distance_to(node.global_position + node.size / 2.0)
					if d < best_dist:
						best_dist = d
						best = id
			if best != "":
				var n: Control = movables[best]
				drag_id = best
				drag_index = event.index
				drag_offset = n.global_position + n.size / 2.0 - event.position
		else:
			if btn_edit:
				var was_down: bool = btn_edit.touch_index == event.index
				btn_edit._check_release(event)
				if was_down:
					_set_edit(false)
					return
			if event.index == drag_index:
				if drag_id != "":
					var n: Control = movables[drag_id]
					var c := n.position + n.size / 2.0
					saved_pos[drag_id] = c / _vs()
					_save_layout()
				drag_id = ""
				drag_index = -1
				overlay.queue_redraw()
	elif event is InputEventScreenDrag and event.index == drag_index and drag_id != "":
		var n: Control = movables[drag_id]
		var c: Vector2 = (event.position + drag_offset).clamp(n.size / 2.0, _vs() - n.size / 2.0)
		n.position = c - n.size / 2.0
		overlay.queue_redraw()


# ==================  overlay: finger indicators + edit frames  ==================

func _draw_overlay():
	for index in tracked:
		var pos: Vector2 = tracked[index][0]
		var col: Color = tracked[index][1]
		overlay.draw_circle(pos, 120.0, Color(col.r, col.g, col.b, 0.35))
		overlay.draw_arc(pos, 120.0, 0, TAU, 48, Color(1, 1, 1, 0.95), 12.0, true)
		overlay.draw_arc(pos, 120.0 + 10.0, 0, TAU, 48, INK, 6.0, true)
		overlay.draw_circle(pos, 22.0, Color(1, 1, 1, 0.95))
	if edit_mode:
		for id in movables:
			var node: Control = movables[id]
			var rect := Rect2(node.position, node.size).grow(10.0)
			var active: bool = id == drag_id
			overlay.draw_rect(rect, Color(1, 1, 0.4, 0.9) if active else Color(1, 1, 1, 0.8), false, 6.0 if active else 4.0)


func _track(index: int, pos: Vector2, color: Color):
	tracked[index] = [pos, color]
	overlay.queue_redraw()


func _untrack(index: int):
	if tracked.erase(index):
		overlay.queue_redraw()


# ==================  joystick  ==================

static func _circle(diameter: float, fill: Color, border: Color, border_w := 8) -> Panel:
	var p := Panel.new()
	p.size = Vector2(diameter, diameter)
	var sb := StyleBoxFlat.new()
	sb.bg_color = fill
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(int(diameter / 2.0))
	p.add_theme_stylebox_override("panel", sb)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p


func _make_joystick_base(center: Vector2) -> Control:
	var base := _circle(stick_r * 2.0, Color(CREAM.r, CREAM.g, CREAM.b, 0.28), Color(CREAM.r, CREAM.g, CREAM.b, 0.95), 10)
	base.position = center - Vector2(stick_r, stick_r)
	hud.add_child(base)
	return base


func _make_joystick_knob(base: Control, tint: Color, letter: String) -> Control:
	var knob_size := stick_r * 0.8
	var knob := _circle(knob_size, Color(tint.r, tint.g, tint.b, 0.95), CREAM, 10)
	knob.position = base.size / 2 - Vector2(knob_size / 2, knob_size / 2)
	base.add_child(knob)
	var label := Label.new()
	label.text = letter
	label.size = knob.size
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_override("font", FONT)
	label.add_theme_font_size_override("font_size", int(knob_size * 0.5))
	label.add_theme_color_override("font_color", Color.WHITE)
	label.add_theme_color_override("font_outline_color", INK)
	label.add_theme_constant_override("outline_size", 12)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	knob.add_child(label)
	return knob


func _joystick_center(base: Control) -> Vector2:
	return base.global_position + base.size / 2


func _update_joystick(base: Control, knob: Control, touch_pos: Vector2) -> Vector2:
	var center := _joystick_center(base)
	var delta := touch_pos - center
	var clamped := delta.limit_length(stick_r * 0.8)
	knob.position = base.size / 2 - knob.size / 2 + clamped
	var normalized := (delta / stick_r).limit_length(1.0)
	if normalized.length() < JOYSTICK_DEAD:
		return Vector2.ZERO
	return normalized


func _reset_joystick(knob: Control):
	var base_size := (knob.get_parent() as Control).size
	knob.position = base_size / 2 - knob.size / 2


# ==================  touch input  ==================

func _input(event: InputEvent):
	if overlay == null or hud == null:
		return
	if edit_mode:
		_edit_input(event)
		return
	if event is InputEventScreenTouch:
		_handle_touch(event)
	elif event is InputEventScreenDrag:
		_handle_drag(event)


func _is_in_control(base: Control, pos: Vector2) -> bool:
	return pos.distance_to(_joystick_center(base)) <= stick_r * 1.15


func _handle_touch(event: InputEventScreenTouch):
	if event.pressed:
		# buttons first, so a button next to a stick never starts the stick as well
		var hit := false
		for b in [btn_jump, btn_action]:
			if b._check_touch(event):
				_track(event.index, event.position, b.tint)
				hit = true
		for s in [btn_lh_grab, btn_rh_grab]:
			if s._check_touch(event):
				hit = true
		if btn_menu and btn_menu._check_touch(event):
			hit = true
		if btn_edit and btn_edit._check_touch(event):
			hit = true
		if hit:
			return
		if left_touch_index == -1 and _is_in_control(left_joystick_base, event.position):
			left_touch_index = event.index
			_track(event.index, event.position, Color(1.0, 0.6, 0.2))
			lh_vector_changed.emit(_update_joystick(left_joystick_base, left_joystick_knob, event.position))
			return
		if right_touch_index == -1 and _is_in_control(right_joystick_base, event.position):
			right_touch_index = event.index
			_track(event.index, event.position, Color(0.9, 0.3, 0.3))
			rh_vector_changed.emit(_update_joystick(right_joystick_base, right_joystick_knob, event.position))
			return
	else:
		_untrack(event.index)
		if event.canceled and not _owns_index(event.index):
			_release_all()
			return
		if event.index == left_touch_index:
			left_touch_index = -1
			_reset_joystick(left_joystick_knob)
			lh_vector_changed.emit(Vector2.ZERO)
		elif event.index == right_touch_index:
			right_touch_index = -1
			_reset_joystick(right_joystick_knob)
			rh_vector_changed.emit(Vector2.ZERO)
		btn_jump._check_release(event)
		btn_lh_grab._check_release(event)
		btn_rh_grab._check_release(event)
		btn_action._check_release(event)
		if btn_menu:
			btn_menu._check_release(event)
		if btn_edit:
			var was_down: bool = btn_edit.touch_index == event.index
			btn_edit._check_release(event)
			if was_down:
				_set_edit(true)


func _owns_index(index: int) -> bool:
	if index == left_touch_index or index == right_touch_index:
		return true
	for ctrl in [btn_jump, btn_action, btn_lh_grab, btn_rh_grab, btn_menu]:
		if ctrl and ctrl.touch_index == index:
			return true
	return false


func _handle_drag(event: InputEventScreenDrag):
	btn_lh_grab.update_drag(event)
	btn_rh_grab.update_drag(event)
	if tracked.has(event.index):
		tracked[event.index][0] = event.position
		overlay.queue_redraw()
	if event.index == left_touch_index:
		lh_vector_changed.emit(_update_joystick(left_joystick_base, left_joystick_knob, event.position))
	elif event.index == right_touch_index:
		rh_vector_changed.emit(_update_joystick(right_joystick_base, right_joystick_knob, event.position))


# ==================  player binding  ==================

# The phone's player is not always player 0: a joining phone is player 1, 2, ...
# Look the player up when a finger acts, because the slot may appear after the lobby opens.
func _local_input() -> PlayerInput:
	var steam_id = Steam.getSteamID()
	for slot in ArenaContext.match_data.player_slots:
		if slot.player_steam_id == steam_id and slot.device == -1:
			return InputManager.get_player_input(slot.player_index)
	return player_input


func bind_player_input(pinput: PlayerInput):
	player_input = pinput

	lh_vector_changed.connect(func(v): _local_input().set_touch_lh_vector(v))
	rh_vector_changed.connect(func(v): _local_input().set_touch_rh_vector(v))

	jump_pressed.connect(func(): _local_input().touch_press("JUMP"))
	jump_released.connect(func(): _local_input().touch_release("JUMP"))

	lh_grab_pressed.connect(func(): _local_input().touch_press("LH_GRAB"))
	lh_grab_released.connect(func(): _local_input().touch_release("LH_GRAB"))

	rh_grab_pressed.connect(func(): _local_input().touch_press("RH_GRAB"))
	rh_grab_released.connect(func(): _local_input().touch_release("RH_GRAB"))

	action_pressed_signal.connect(func(): _local_input().touch_press("ACTION"))
	action_released_signal.connect(func(): _local_input().touch_release("ACTION"))


func _exit_tree():
	# Leaving the screen must never leave a hand "grabbing" in the next one
	if player_input and is_instance_valid(btn_lh_grab):
		_release_all()


# ==================  round button  ==================

class TouchButton extends Control:
	signal button_pressed_signal
	signal button_released_signal

	var touch_index := -1
	var caption := ""
	var icon := ""
	var tint := Color.WHITE

	func _init(cap: String, clr: Color, ic: String, center: Vector2, sz: float):
		caption = cap
		tint = clr
		icon = ic
		size = Vector2(sz, sz)
		position = center - size / 2.0
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw():
		var c := size / 2.0
		var r := size.x / 2.0 - 8.0
		var down := touch_index != -1
		var off := Vector2(0, 8) if down else Vector2.ZERO
		if not down:
			draw_circle(c + Vector2(0, 12), r, Color(0, 0, 0, 0.35))
		draw_circle(c + off, r, tint.darkened(0.4))
		draw_circle(c + off, r - 10, TouchControls.CREAM.lightened(0.2) if down else TouchControls.CREAM)
		draw_circle(c + off, r - 30, tint.lightened(0.25) if down else tint)
		draw_arc(c + off, r, 0, TAU, 64, TouchControls.INK, 7.0, true)
		var s := size.x
		match icon:
			"up":
				var arrow := PackedVector2Array([
					Vector2(0, -0.22), Vector2(0.21, 0.0), Vector2(0.08, 0.0), Vector2(0.08, 0.2),
					Vector2(-0.08, 0.2), Vector2(-0.08, 0.0), Vector2(-0.21, 0.0)])
				for i in arrow.size():
					arrow[i] = c + off + arrow[i] * s
				draw_colored_polygon(arrow, Color.WHITE)
				var outline := PackedVector2Array(arrow)
				outline.append(arrow[0])
				draw_polyline(outline, TouchControls.INK, 6.0, true)
			"pause":
				draw_rect(Rect2(c + off + Vector2(-0.17, -0.2) * s, Vector2(0.12, 0.4) * s), Color.WHITE)
				draw_rect(Rect2(c + off + Vector2(0.05, -0.2) * s, Vector2(0.12, 0.4) * s), Color.WHITE)
			_:
				var fs := int(s * (0.2 if caption.length() > 3 else 0.3))
				var ts := TouchControls.FONT.get_string_size(caption, HORIZONTAL_ALIGNMENT_CENTER, -1, fs)
				var at := c + off + Vector2(-ts.x / 2.0, fs * 0.36)
				draw_string_outline(TouchControls.FONT, at, caption, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 12, TouchControls.INK)
				draw_string(TouchControls.FONT, at, caption, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)

	func _check_touch(event: InputEventScreenTouch) -> bool:
		if not event.pressed or touch_index != -1:
			return false
		if get_global_rect().has_point(event.position):
			touch_index = event.index
			queue_redraw()
			button_pressed_signal.emit()
			return true
		return false

	func _check_release(event: InputEventScreenTouch):
		if event.index == touch_index:
			touch_index = -1
			queue_redraw()
			button_released_signal.emit()


## زر كتفي مستطيل بطرف حاد مقسوم إلى نصفين (1 و 2)، ويُظهر مؤشراً مكان اللمس
class ShoulderButton extends Control:
	signal button_pressed_signal
	signal button_released_signal

	var touch_index := -1
	var touch_local := Vector2.ZERO
	var is_left := true
	var tint := Color.WHITE
	var lock_mode := false  # tap = hold the grab, tap again = let go
	var locked := false

	func _init(left: bool, clr: Color, center: Vector2, sz: Vector2):
		is_left = left
		tint = clr
		size = sz
		position = center - sz / 2.0
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _body() -> PackedVector2Array:
		var tip := size.y * 0.9
		if is_left:
			return PackedVector2Array([Vector2(tip, 0), Vector2(size.x, 0), size, Vector2(0, size.y)])
		return PackedVector2Array([Vector2.ZERO, Vector2(size.x - tip, 0), Vector2(size.x, size.y), Vector2(0, size.y)])

	func _segment_rect(first: bool) -> Rect2:
		var half := size.x / 2.0
		return Rect2(Vector2(0 if first else half, 0), Vector2(half, size.y))

	func _draw():
		var body := _body()
		draw_colored_polygon(body, Color(tint.r, tint.g, tint.b, 0.8))

		if locked:
			draw_colored_polygon(body, Color(1, 1, 1, 0.35))
		if touch_index != -1:
			draw_colored_polygon(body, Color(1, 1, 1, 0.3))
			draw_circle(touch_local, size.y * 0.5, Color(1, 1, 1, 0.45))
			draw_arc(touch_local, size.y * 0.5, 0, TAU, 48, Color(1, 1, 1, 0.95), 10.0, true)
			draw_circle(touch_local, 18.0, Color(1, 1, 1, 0.95))

		var outline := PackedVector2Array(body)
		outline.append(body[0])
		draw_polyline(outline, Color(1, 1, 1, 0.9), 6.0, true)

		var font: Font = TouchControls.FONT
		var fs := int(size.y * 0.5)
		var txt := ("L" if is_left else "R") + "2"
		var ts := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_CENTER, -1, fs)
		var at := Vector2((size.x - ts.x) / 2.0 + (size.y * 0.25 if is_left else -size.y * 0.25), size.y / 2.0 + fs * 0.35)
		draw_string_outline(font, at, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 12, Color(0, 0, 0, 0.8))
		draw_string(font, at, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)

	func _check_touch(event: InputEventScreenTouch) -> bool:
		if not event.pressed or touch_index != -1:
			return false
		if get_global_rect().has_point(event.position):
			if lock_mode:
				locked = not locked
				queue_redraw()
				if locked:
					button_pressed_signal.emit()
				else:
					button_released_signal.emit()
				return true
			touch_index = event.index
			touch_local = event.position - global_position
			queue_redraw()
			button_pressed_signal.emit()
			return true
		return false

	func _check_release(event: InputEventScreenTouch):
		if event.index == touch_index:
			touch_index = -1
			queue_redraw()
			button_released_signal.emit()

	func release_lock():
		if locked:
			locked = false
			queue_redraw()
			button_released_signal.emit()

	func update_drag(event: InputEventScreenDrag):
		if event.index == touch_index:
			touch_local = (event.position - global_position).clamp(Vector2.ZERO, size)
			queue_redraw()


