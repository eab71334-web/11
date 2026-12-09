extends CanvasLayer

## TouchControls — شاشة تحكم لمسية للجوال
## تظهر فقط على iOS وAndroid، وتُرسل الإدخالات إلى PlayerInput

class_name TouchControls

# ثوابت الحجم والموضع
const JOYSTICK_RADIUS   := 260.0
const BUTTON_SIZE       := 260.0
const JOYSTICK_DEAD     := 0.15

# مراجع العقد (تُنشأ في الكود)
var left_joystick_base  : Control
var left_joystick_knob  : Control
var right_joystick_base : Control
var right_joystick_knob : Control

var btn_jump            : TouchButton
var btn_lh_grab         : ShoulderButton
var btn_rh_grab         : ShoulderButton
var btn_action          : TouchButton
var btn_menu            : TouchButton = null

# تتبّع اللمسات
var left_touch_index    := -1
var right_touch_index   := -1
var left_touch_start    := Vector2.ZERO
var right_touch_start   := Vector2.ZERO

# إدخال اللاعب المرتبط
var player_input        : PlayerInput = null

# إشارات داخلية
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
	# يظهر فقط على الجوال
	if not Build.is_mobile:
		# في المحرر نُظهره دائماً لأغراض الاختبار فقط إذا كان في debug
		if not OS.is_debug_build():
			queue_free()
			return

	layer = 1            # تحت النوافذ (Modal = 2) حتى لا تغطي القوائم
	_build_ui()
	set_process_input(true)


func _build_ui():
	var vs := get_viewport().get_visible_rect().size
	var edge := 110.0
	var stick_y := vs.y - JOYSTICK_RADIUS - 190.0

	# ---- جويستيك يسار (اليد اليسرى) وجويستيك يمين (اليد اليمنى) ----
	left_joystick_base = _make_joystick_base(Vector2(edge + JOYSTICK_RADIUS, stick_y))
	left_joystick_knob = _make_joystick_knob(left_joystick_base)
	right_joystick_base = _make_joystick_base(Vector2(vs.x - edge - JOYSTICK_RADIUS, stick_y))
	right_joystick_knob = _make_joystick_knob(right_joystick_base)

	# الأزرار فوق العصا مباشرة وخارج دائرتها بمسافة واضحة
	var half := BUTTON_SIZE / 2.0
	var gap := 50.0
	var stick_top := stick_y - JOYSTICK_RADIUS * 1.3
	var grab_y := stick_top - gap - half
	var top_y := grab_y - BUTTON_SIZE - gap
	var lx := edge + JOYSTICK_RADIUS
	var rx := vs.x - edge - JOYSTICK_RADIUS
	# الأزرار الكتفية (مثل L1/L2 و R1/R2 في أجهزة الألعاب) في أعلى الشاشة
	var sw := BUTTON_SIZE * 2.1
	var sh := BUTTON_SIZE * 0.72
	var top_margin := 70.0
	btn_lh_grab = ShoulderButton.new(true, Color(1.0, 0.6, 0.2), Vector2(edge, top_margin), Vector2(sw, sh))
	btn_rh_grab = ShoulderButton.new(false, Color(0.9, 0.3, 0.3), Vector2(vs.x - 330.0 - sw, top_margin), Vector2(sw, sh))
	add_child(btn_lh_grab)
	add_child(btn_rh_grab)

	# القفز والفعل فوق العصي مباشرة
	btn_jump = _make_button("⬆", Color(0.3, 0.6, 1.0), Vector2(lx - half, grab_y - half))
	btn_action = _make_button("●", Color(0.4, 0.9, 0.4), Vector2(rx - half, grab_y - half))

	# ربط إشارات الأزرار
	btn_jump.button_pressed_signal.connect(func(): jump_pressed.emit())
	btn_jump.button_released_signal.connect(func(): jump_released.emit())
	btn_lh_grab.button_pressed_signal.connect(func(): lh_grab_pressed.emit())
	btn_lh_grab.button_released_signal.connect(func(): lh_grab_released.emit())
	btn_rh_grab.button_pressed_signal.connect(func(): rh_grab_pressed.emit())
	btn_rh_grab.button_released_signal.connect(func(): rh_grab_released.emit())
	btn_action.button_pressed_signal.connect(func(): action_pressed_signal.emit())
	btn_action.button_released_signal.connect(func(): action_released_signal.emit())


# ==================  جويستيك  ==================

static func _circle(diameter: float, fill: Color, border: Color) -> Panel:
	var p := Panel.new()
	p.size = Vector2(diameter, diameter)
	var sb := StyleBoxFlat.new()
	sb.bg_color = fill
	sb.border_color = border
	sb.set_border_width_all(6)
	sb.set_corner_radius_all(int(diameter / 2.0))
	p.add_theme_stylebox_override("panel", sb)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p


func _make_joystick_base(center: Vector2) -> Control:
	var base := _circle(JOYSTICK_RADIUS * 2.0, Color(1, 1, 1, 0.20), Color(1, 1, 1, 0.55))
	base.position = center - Vector2(JOYSTICK_RADIUS, JOYSTICK_RADIUS)
	add_child(base)
	return base


func _make_joystick_knob(base: Control) -> Control:
	var knob_size := JOYSTICK_RADIUS * 0.7
	var knob := _circle(knob_size, Color(1, 1, 1, 0.55), Color(1, 1, 1, 0.9))
	knob.position = base.size / 2 - Vector2(knob_size / 2, knob_size / 2)
	base.add_child(knob)
	return knob


func _joystick_center(base: Control) -> Vector2:
	return base.global_position + base.size / 2


func _update_joystick(base: Control, knob: Control, touch_pos: Vector2) -> Vector2:
	var center     := _joystick_center(base)
	var delta      := touch_pos - center
	var clamped    := delta.limit_length(JOYSTICK_RADIUS * 0.8)
	var knob_size  := knob.size
	knob.position  = base.size / 2 - knob_size / 2 + clamped
	var normalized := delta / JOYSTICK_RADIUS
	normalized     = normalized.limit_length(1.0)
	if normalized.length() < JOYSTICK_DEAD:
		return Vector2.ZERO
	return normalized


func _reset_joystick(knob: Control):
	var knob_size := knob.size
	var base_size := (knob.get_parent() as Control).size
	knob.position = base_size / 2 - knob_size / 2


# ==================  إدخال اللمس  ==================

func _input(event: InputEvent):
	if event is InputEventScreenTouch:
		_handle_touch(event)
	elif event is InputEventScreenDrag:
		_handle_drag(event)


func _is_in_control(ctrl: Control, pos: Vector2) -> bool:
	var center := _joystick_center(ctrl)
	return pos.distance_to(center) <= JOYSTICK_RADIUS * 1.3


func _handle_touch(event: InputEventScreenTouch):
	if event.pressed:
		# أزرار أولاً حتى لا تبتلعها دائرة العصا
		btn_jump._check_touch(event)
		btn_lh_grab._check_touch(event)
		btn_rh_grab._check_touch(event)
		btn_action._check_touch(event)
		if btn_menu:
			btn_menu._check_touch(event)
		# جويستيك يسار
		if left_touch_index == -1 and _is_in_control(left_joystick_base, event.position):
			left_touch_index = event.index
			left_touch_start = event.position
			var v := _update_joystick(left_joystick_base, left_joystick_knob, event.position)
			lh_vector_changed.emit(v)
			return
		# جويستيك يمين
		if right_touch_index == -1 and _is_in_control(right_joystick_base, event.position):
			right_touch_index = event.index
			right_touch_start = event.position
			var v := _update_joystick(right_joystick_base, right_joystick_knob, event.position)
			rh_vector_changed.emit(v)
			return
	else:
		# رفع الإصبع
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


func _handle_drag(event: InputEventScreenDrag):
	btn_lh_grab.update_drag(event)
	btn_rh_grab.update_drag(event)
	if event.index == left_touch_index:
		var v := _update_joystick(left_joystick_base, left_joystick_knob, event.position)
		lh_vector_changed.emit(v)
	elif event.index == right_touch_index:
		var v := _update_joystick(right_joystick_base, right_joystick_knob, event.position)
		rh_vector_changed.emit(v)


# زر إيقاف/قائمة ظاهر (على الجوال لا يوجد زر Esc)
func add_menu_button(callback: Callable):
	var vs := get_viewport().get_visible_rect().size
	var sz := 170.0
	btn_menu = _make_button("II", Color(0.15, 0.15, 0.15), Vector2(vs.x - sz - 110.0, 70.0), sz)
	btn_menu.button_pressed_signal.connect(callback)


# ==================  ربط اللاعب  ==================

func bind_player_input(pinput: PlayerInput):
	player_input = pinput

	lh_vector_changed.connect(func(v): pinput.set_touch_lh_vector(v))
	rh_vector_changed.connect(func(v): pinput.set_touch_rh_vector(v))

	jump_pressed.connect(func(): pinput.touch_press("JUMP"))
	jump_released.connect(func(): pinput.touch_release("JUMP"))

	lh_grab_pressed.connect(func(): pinput.touch_press("LH_GRAB"))
	lh_grab_released.connect(func(): pinput.touch_release("LH_GRAB"))

	rh_grab_pressed.connect(func(): pinput.touch_press("RH_GRAB"))
	rh_grab_released.connect(func(): pinput.touch_release("RH_GRAB"))

	action_pressed_signal.connect(func(): pinput.touch_press("ACTION"))
	action_released_signal.connect(func(): pinput.touch_release("ACTION"))


# ==================  زر لمسي مساعد  ==================

class TouchButton extends Control:
	signal button_pressed_signal
	signal button_released_signal

	var touch_index := -1
	var label_node  : Label

	func _init(lbl: String, clr: Color, pos: Vector2, sz: float):
		size     = Vector2(sz, sz)
		position = pos

		var bg := Panel.new()
		bg.size = size
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(clr.r, clr.g, clr.b, 0.55)
		sb.border_color = Color(1, 1, 1, 0.85)
		sb.set_border_width_all(6)
		sb.set_corner_radius_all(int(sz / 2.0))
		bg.add_theme_stylebox_override("panel", sb)
		bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(bg)

		label_node = Label.new()
		label_node.text = lbl
		label_node.size = size
		label_node.add_theme_font_size_override("font_size", int(sz * 0.42))
		label_node.add_theme_color_override("font_color", Color.WHITE)
		label_node.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
		label_node.add_theme_constant_override("outline_size", 10)
		label_node.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label_node.vertical_alignment   = VERTICAL_ALIGNMENT_CENTER
		label_node.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(label_node)

	func _check_touch(event: InputEventScreenTouch):
		if not event.pressed or touch_index != -1:
			return
		if get_global_rect().has_point(event.position):
			touch_index = event.index
			button_pressed_signal.emit()

	func _check_release(event: InputEventScreenTouch):
		if event.index == touch_index:
			touch_index = -1
			button_released_signal.emit()


## زر كتفي مستطيل بطرف حاد مقسوم إلى نصفين (1 و 2)، ويُظهر مؤشراً مكان اللمس
class ShoulderButton extends Control:
	signal button_pressed_signal
	signal button_released_signal

	var touch_index := -1
	var touch_local := Vector2.ZERO
	var is_left := true
	var tint := Color.WHITE

	func _init(left: bool, clr: Color, pos: Vector2, sz: Vector2):
		is_left = left
		tint = clr
		position = pos
		size = sz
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
		draw_colored_polygon(body, Color(tint.r, tint.g, tint.b, 0.5))

		if touch_index != -1:
			# تظليل النصف المضغوط
			var pressed_first := touch_local.x < size.x / 2.0
			var r := _segment_rect(pressed_first)
			var clipped := Geometry2D.intersect_polygons(body, PackedVector2Array([
				r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)
			]))
			for poly in clipped:
				draw_colored_polygon(poly, Color(1, 1, 1, 0.35))
			# مؤشر اللمس
			draw_circle(touch_local, size.y * 0.28, Color(1, 1, 1, 0.55))
			draw_arc(touch_local, size.y * 0.28, 0, TAU, 40, Color(1, 1, 1, 0.95), 6.0, true)

		var outline := PackedVector2Array(body)
		outline.append(body[0])
		draw_polyline(outline, Color(1, 1, 1, 0.9), 6.0, true)
		draw_line(Vector2(size.x / 2.0, 0), Vector2(size.x / 2.0, size.y), Color(1, 1, 1, 0.9), 5.0)

		var font := ThemeDB.fallback_font
		var fs := int(size.y * 0.42)
		var base := "L" if is_left else "R"
		var first_label := base + ("2" if is_left else "1")
		var second_label := base + ("1" if is_left else "2")
		for i in 2:
			var txt := first_label if i == 0 else second_label
			var seg := _segment_rect(i == 0)
			var ts := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_CENTER, -1, fs)
			var at := Vector2(seg.position.x + (seg.size.x - ts.x) / 2.0, seg.size.y / 2.0 + fs * 0.35)
			draw_string_outline(font, at, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 10, Color(0, 0, 0, 0.8))
			draw_string(font, at, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)

	func _check_touch(event: InputEventScreenTouch):
		if not event.pressed or touch_index != -1:
			return
		if get_global_rect().has_point(event.position):
			touch_index = event.index
			touch_local = event.position - global_position
			queue_redraw()
			button_pressed_signal.emit()

	func _check_release(event: InputEventScreenTouch):
		if event.index == touch_index:
			touch_index = -1
			queue_redraw()
			button_released_signal.emit()

	func update_drag(event: InputEventScreenDrag):
		if event.index == touch_index:
			touch_local = (event.position - global_position).clamp(Vector2.ZERO, size)
			queue_redraw()


func _make_button(lbl: String, clr: Color, pos: Vector2, sz := BUTTON_SIZE) -> TouchButton:
	var btn := TouchButton.new(lbl, clr, pos, sz)
	add_child(btn)
	return btn
