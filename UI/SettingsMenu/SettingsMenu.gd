extends Control


func _ready():
	generate_window_size_options()

	%MasterSlider.call_deferred("grab_focus")
	%MasterSlider.focus_entered.connect(scroll_to_top)
	%ScreenshakeCheckbox.focus_entered.connect(scroll_to_bottom)

	%MasterSlider.value_changed.connect(_on_master_slider_value_changed)
	%SFXSlider.value_changed.connect(_on_sfx_slider_value_changed)
	%MusicSlider.value_changed.connect(_on_music_slider_value_changed)
	%ScreenshakeCheckbox.toggled.connect(_on_screenshake_toggled)
	%ControllerRumbleCheckbox.toggled.connect(_on_rumble_toggled)
	%VSyncCheckbox.toggled.connect(_on_vsync_toggled)
	%WindowModeDropdown.item_selected.connect(_on_window_mode_selected)
	%WindowSizeDropdown.item_selected.connect(_on_window_size_selected)

	%ParticleDensitySlider.value_changed.connect(_on_particle_density_value_changed)
	%LightsCheckbox.toggled.connect(_on_lights_toggled)
	%ShadowsCheckbox.toggled.connect(_on_shadows_toggled)
	%BackgroundEffectsCheckbox.toggled.connect(_on_background_effects_toggled)
	%ActionPromptsCheckbox.toggled.connect(_on_action_prompts_toggled)

	%MasterSlider.set_value(Settings.user_prefs.master_audio_level)
	%SFXSlider.set_value(Settings.user_prefs.sfx_audio_level)
	%MusicSlider.set_value(Settings.user_prefs.music_audio_level)
	%ScreenshakeCheckbox.button_pressed = Settings.user_prefs.screenshake
	%ControllerRumbleCheckbox.button_pressed = Settings.user_prefs.controller_vibration
	%VSyncCheckbox.button_pressed = Settings.user_prefs.vsync
	%WindowModeDropdown.select(Settings.user_prefs.window_mode)

	%ParticleDensitySlider.set_value(Settings.user_prefs.particle_density)
	%LightsCheckbox.button_pressed = Settings.user_prefs.enable_lights
	%ShadowsCheckbox.button_pressed = Settings.user_prefs.enable_shadows
	%BackgroundEffectsCheckbox.button_pressed = Settings.user_prefs.enable_background_effects
	%ActionPromptsCheckbox.button_pressed = Settings.user_prefs.show_action_prompts

	%ScrollContainer.clip_contents = true

	if Build.is_mobile:
		_add_touch_layout_button()

	_on_window_mode_selected(Settings.user_prefs.window_mode)

	if ArenaContext.arena:
		%GraphicsApplyInfo.show()


func scroll_to_top():
	%ScrollContainer.scroll_vertical = 0


func scroll_to_bottom():
	%ScrollContainer.scroll_vertical = %Content.size.y


func generate_window_size_options():
	var current_size = DisplayServer.window_get_size()
	var options = []
	options.append_array(WindowManager.WINDOW_SIZE_PRESETS)
	if not options.filter(func(res): return res == current_size).size():
		options.append(current_size)

	options.sort_custom(func(a, b): return a.length_squared() < b.length_squared())

	for i in range(%WindowSizeDropdown.item_count - 1, -1, -1):
		%WindowSizeDropdown.remove_item(i)

	var selected_index = options.find(current_size)
	for option in options:
		%WindowSizeDropdown.add_item(str(option.x) + "x" + str(option.y))
		%WindowSizeDropdown.set_item_metadata(%WindowSizeDropdown.item_count - 1, option)

	%WindowSizeDropdown.selected = selected_index


func _on_sfx_slider_value_changed(value):
	%SFX_Slider_Label.text = str(value) + "%"
	Settings.user_prefs.sfx_audio_level = value
	Settings.apply_audio_levels()


func _on_music_slider_value_changed(value):
	%Music_Slider_Label.text = str(value) + "%"
	Settings.user_prefs.music_audio_level = value
	Settings.apply_audio_levels()


func _on_master_slider_value_changed(value):
	%Master_Slider_Label.text = str(value) + "%"
	Settings.user_prefs.master_audio_level = value
	Settings.apply_audio_levels()


func _on_screenshake_toggled(enabled: bool):
	Settings.user_prefs.screenshake = enabled


func _on_rumble_toggled(enabled: bool):
	Settings.user_prefs.controller_vibration = enabled


func _on_vsync_toggled(enabled: bool):
	Settings.user_prefs.vsync = enabled
	Settings.apply_vsync()


func _on_particle_density_value_changed(value):
	%ParticleDensitySliderLabel.text = str(value) + "%"
	Settings.user_prefs.particle_density = value


func _on_lights_toggled(toggled):
	Settings.user_prefs.enable_lights = toggled


func _on_shadows_toggled(toggled):
	Settings.user_prefs.enable_shadows = toggled


func _on_background_effects_toggled(toggled):
	Settings.user_prefs.enable_background_effects = toggled


func _on_action_prompts_toggled(toggled):
	Settings.user_prefs.show_action_prompts = toggled


func _on_window_mode_selected(index: int):
	Settings.user_prefs.window_mode = index as UserPreferences.WindowMode

	generate_window_size_options_on_next_resize()
	Settings.apply_window_mode()

	var is_fullscreen = index == UserPreferences.WindowMode.FULLSCREEN
	%WindowSizeDropdown.disabled = is_fullscreen
	%WindowSizeDropdown.focus_mode = Control.FOCUS_NONE if is_fullscreen else Control.FOCUS_ALL
	%WindowSizeInfo.visible = is_fullscreen


func generate_window_size_options_on_next_resize():
	await get_viewport().size_changed
	await Timeout.seconds(0.25)
	generate_window_size_options()


func _on_window_size_selected(index: int):
	Settings.user_prefs.window_size = %WindowSizeDropdown.get_item_metadata(index)
	Settings.apply_window_size()


func _exit_tree():
	Settings.save()


# Phones only: move / resize / fade the on-screen touch buttons
func _add_touch_layout_button():
	var button := Button.new()
	button.name = "EditTouchLayout"
	button.text = "Edit Touch Buttons"
	button.custom_minimum_size = Vector2(0, 110)
	button.add_theme_font_size_override("font_size", 56)
	button.pressed.connect(
		func():
			# This menu is freed by Modal.close(): the waiting happens in a static function
			var tree := get_tree()
			Modal.close()
			TouchControls.open_editor_soon(tree)
	)
	var lock_button := Button.new()
	lock_button.name = "GrabLockToggle"
	lock_button.custom_minimum_size = Vector2(0, 110)
	lock_button.add_theme_font_size_override("font_size", 56)
	var refresh := func():
		lock_button.text = (
			"L2 / R2: Tap to lock grab" if TouchControls.read_grab_lock() else "L2 / R2: Hold to grab"
		)
	refresh.call()
	lock_button.pressed.connect(
		func():
			TouchControls.write_grab_lock(lock_button.get_tree(), not TouchControls.read_grab_lock())
			refresh.call()
	)
	var perf_button := Button.new()
	perf_button.name = "PerformanceMode"
	perf_button.custom_minimum_size = Vector2(0, 110)
	perf_button.add_theme_font_size_override("font_size", 56)
	var refresh_perf := func():
		perf_button.text = "Quality: %s" % {"auto": "Auto (best for this phone)", "low": "Low (fastest)", "high": "High (best picture)"}[MobilePerformance.get_mode()]
	refresh_perf.call()
	perf_button.pressed.connect(
		func():
			var mode: String = MobilePerformance.next_mode()
			MobilePerformance.set_mode(mode)
			var high: bool = mode != "low"
			%LightsCheckbox.set_pressed_no_signal(high)
			%ShadowsCheckbox.set_pressed_no_signal(high)
			%BackgroundEffectsCheckbox.set_pressed_no_signal(high)
			%ParticleDensitySlider.set_value_no_signal(100 if high else 30)
			%ParticleDensitySliderLabel.text = ("100" if high else "30") + "%"
			refresh_perf.call()
	)

	var fps_button := Button.new()
	fps_button.name = "ShowFps"
	fps_button.custom_minimum_size = Vector2(0, 110)
	fps_button.add_theme_font_size_override("font_size", 56)
	var refresh_fps := func():
		fps_button.text = "FPS counter: ON" if MobilePerformance.is_fps_visible() else "FPS counter: OFF"
	refresh_fps.call()
	fps_button.pressed.connect(
		func():
			MobilePerformance.set_fps_visible(not MobilePerformance.is_fps_visible())
			refresh_fps.call()
	)

	var list: VBoxContainer = %Content.get_child(0)
	var extras := [button, lock_button, perf_button, fps_button]
	for i in extras.size():
		list.add_child(extras[i])
		list.move_child(extras[i], i)
