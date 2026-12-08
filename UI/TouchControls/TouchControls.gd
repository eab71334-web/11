extends CanvasLayer

## TouchControls — شاشة تحكم لمسية للجوال
## تظهر فقط على iOS وAndroid، وتُرسل الإدخالات إلى PlayerInput

class_name TouchControls

# ثوابت الحجم والموضع
const JOYSTICK_RADIUS   := 90.0
const BUTTON_SIZE       := 110.0
const JOYSTICK_DEAD     := 0.15

# مراجع العقد (تُنشأ في الكود)
var left_joystick_base  : Control
var left_joystick_knob  : Control
var right_joystick_base : Control
var right_joystick_knob : Control

var btn_jump            : TouchButton
var btn_lh_grab         : TouchButton
var btn_rh_grab         : TouchButton
var btn_action          : TouchButton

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
	if not (OS.has_feature("mobile") or OS.has_feature("android") or OS.has_feature("ios")):
		# في المحرر نُظهره دائماً لأغراض الاختبار فقط إذا كان في debug
		if not OS.is_debug_build():
			queue_free()
			return

	layer = 100          # فوق كل شيء
	_build_ui()
	set_process_input(true)


func _build_ui():
	var viewport_size := get_viewport().get_visible_rect().size

	# ---- جويستيك يسار (حركة اليد اليسرى) ----
	left_joystick_base = _make_joystick_base(
		Vector2(JOYSTICK_RADIUS + 30, viewport_size.y - JOYSTICK_RADIUS - 30)
	)
	left_joystick_knob = _make_joystick_knob(left_joystick_base)

	# ---- جويستيك يمين (حركة اليد اليمنى) ----
	right_joystick_base = _make_joystick_base(
		Vector2(viewport_size.x * 0.38, viewport_size.y - JOYSTICK_RADIUS - 30)
	)
	right_joystick_knob = _make_joystick_knob(right_joystick_base)

	# ---- أزرار الجانب الأيمن ----
	var bx := viewport_size.x - BUTTON_SIZE - 20
	var by := viewport_size.y - BUTTON_SIZE * 3 - 60

	btn_jump    = _make_button("⬆", Color(0.3, 0.6, 1.0),  Vector2(bx, by))
	btn_lh_grab = _make_button("L", Color(1.0, 0.6, 0.2),  Vector2(bx - BUTTON_SIZE - 10, by + BUTTON_SIZE + 10))
	btn_rh_grab = _make_button("R", Color(0.9, 0.3, 0.3),  Vector2(bx, by + BUTTON_SIZE + 10))
	btn_action  = _make_button("●", Color(0.4, 0.9, 0.4),  Vector2(bx - BUTTON_SIZE - 10, by))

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

func _make_joystick_base(center: Vector2) -> Control:
	var base := ColorRect.new()
	base.size = Vector2(JOYSTICK_RADIUS * 2, JOYSTICK_RADIUS * 2)
	base.position = center - Vector2(JOYSTICK_RADIUS, JOYSTICK_RADIUS)
	base.color = Color(1, 1, 1, 0.12)
	# دائرة بالـ shader بدل الـ rect — نستخدم ColorRect مع modulate
	add_child(base)
	return base


func _make_joystick_knob(base: Control) -> Control:
	var knob := ColorRect.new()
	var knob_size = JOYSTICK_RADIUS * 0.7
	knob.size = Vector2(knob_size, knob_size)
	knob.position = base.size / 2 - Vector2(knob_size / 2, knob_size / 2)
	knob.color = Color(1, 1, 1, 0.5)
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
		# أزرار
		btn_jump._check_touch(event)
		btn_lh_grab._check_touch(event)
		btn_rh_grab._check_touch(event)
		btn_action._check_touch(event)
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


func _handle_drag(event: InputEventScreenDrag):
	if event.index == left_touch_index:
		var v := _update_joystick(left_joystick_base, left_joystick_knob, event.position)
		lh_vector_changed.emit(v)
	elif event.index == right_touch_index:
		var v := _update_joystick(right_joystick_base, right_joystick_knob, event.position)
		rh_vector_changed.emit(v)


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

		var bg := ColorRect.new()
		bg.size  = size
		bg.color = Color(clr.r, clr.g, clr.b, 0.75)
		add_child(bg)

		label_node = Label.new()
		label_node.text = lbl
		label_node.add_theme_font_size_override("font_size", int(sz * 0.38))
		label_node.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
		label_node.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label_node.vertical_alignment   = VERTICAL_ALIGNMENT_CENTER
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


func _make_button(lbl: String, clr: Color, pos: Vector2) -> TouchButton:
	var btn := TouchButton.new(lbl, clr, pos, BUTTON_SIZE)
	add_child(btn)
	return btn
