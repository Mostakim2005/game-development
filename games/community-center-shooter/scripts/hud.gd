extends CanvasLayer
## Bodycam-inspired diegetic HUD + Chud Shot top-left stats card & centered End-of-Round Modal:
## - No crosshair, no concrete player health number/bar, no concrete ammo counter.
## - Radial bloody screen vignette intensifies as health drops + crimson hit flash.
## - Brief non-numeric status cue only on dry-fire/jam or active reload.
## - Centered End-of-Round modal with clickable "Try Again" and "Quit" buttons.

signal restart_requested
signal quit_requested
signal settings_changed(settings: Dictionary)
signal settings_opened
signal settings_closed

const PANEL_BG := Color(0.08, 0.10, 0.08, 0.86)
const PANEL_BORDER := Color(0.24, 0.28, 0.24, 0.7)
const TEXT_PRIMARY := Color(0.94, 0.96, 0.93)
const TEXT_MUTED := Color(0.70, 0.78, 0.72)
const ACCENT_GREEN := Color(0.46, 0.80, 0.50)

var _bodycam_rect: ColorRect
var _bodycam_enabled := false
var _rec_label: Label
var _rec_blink := 0.0
var _rec_timer := 0.5
var _last_fps_color := Color.TRANSPARENT
var _weapon_pill: Label
var _optic_pill: Label
var _cam_pill: Label
var _blood_overlay: TextureRect
var _blood_flash: ColorRect
var _blood_tween: Tween
var _timer: Label
var _score: Label
var _best: Label
var _enemy_label: Label
var _enemy_bar: ProgressBar
var _objective_label: Label
var _sfx_pill: Label
var _amb_pill: Label
var _view_pill: Label
var _fps_pill: Label
var _mode_pill: Label
var _settings_pill: Label
var _fps_timer := 0.0
var _status_cue: Label
var _status_tween: Tween
var _kill_banner: Panel
var _kill_banner_title: Label
var _kill_banner_sub: Label
var _kill_banner_tween: Tween
var _kill_feed: VBoxContainer
const MAX_KILL_FEED := 4
var _message: Label
var _hint: Label
var _scope_layer: Control
var _optic_overlay: Control
var _optic_dot: ColorRect
var _optic_h_line: ColorRect
var _optic_v_line: ColorRect
var _end_modal: Panel
var _end_title: Label
var _end_stats: Label
var _settings_modal: Panel
var _mode_buttons: Dictionary = {}
var _diff_buttons: Dictionary = {}
var _res_buttons: Dictionary = {}
var _display_buttons: Dictionary = {}
var _fps_buttons: Dictionary = {}
var _gfx_buttons: Dictionary = {}
var _fsr_buttons: Dictionary = {}
var _cur_mode := "kirk_once"
var _cur_diff := "normal"
var _cur_res := "900p"
var _cur_fps := 60
var _cur_fullscreen := false
var _cur_gfx := "low"
var _cur_fsr := "off"
var _cur_volume := 15
var _volume_slider: HSlider
var _volume_value_label: Label


func _ready() -> void:
	layer = 1
	_build_bodycam_shader()
	_build_blood_overlay()
	_build_scope()
	_build_optic_overlay()
	_build_top_left_card()
	_build_top_right_pills()
	_build_status_cue()
	_build_kill_ui()
	_build_message()
	_build_end_modal()
	_build_settings_modal()


func _process(delta: float) -> void:
	if _bodycam_enabled and _rec_label != null:
		_rec_blink += delta
		_rec_timer += delta
		if _rec_timer >= 0.5:
			_rec_timer = 0.0
			var dot := "●" if fmod(_rec_blink, 1.2) < 0.7 else "○"
			var dt := Time.get_datetime_dict_from_system()
			_rec_label.text = "%s REC  BODYCAM 04  %04d-%02d-%02d %02d:%02d:%02d" % [
				dot, dt["year"], dt["month"], dt["day"], dt["hour"], dt["minute"], dt["second"]
			]
	_fps_timer += delta
	if _fps_timer >= 0.25 and _fps_pill != null:
		_fps_timer = 0.0
		var cur_fps := int(Engine.get_frames_per_second())
		_fps_pill.text = "FPS: %d / %d" % [cur_fps, _cur_fps]
		var ratio := float(cur_fps) / float(maxi(1, _cur_fps))
		var col := ACCENT_GREEN if ratio >= 0.85 else (Color("e8b84a") if ratio >= 0.55 else Color("e85d4a"))
		if col != _last_fps_color:
			_last_fps_color = col
			_fps_pill.add_theme_color_override("font_color", col)


func _build_bodycam_shader() -> void:
	_bodycam_rect = ColorRect.new()
	_bodycam_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bodycam_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shader := load("res://shaders/bodycam.gdshader") as Shader
	if shader != null:
		var mat := ShaderMaterial.new()
		mat.shader = shader
		_bodycam_rect.material = mat
	_bodycam_rect.visible = _bodycam_enabled
	add_child(_bodycam_rect)


func toggle_bodycam() -> bool:
	_bodycam_enabled = not _bodycam_enabled
	if _bodycam_rect != null:
		_bodycam_rect.visible = _bodycam_enabled
	if _rec_label != null:
		_rec_label.visible = _bodycam_enabled
		_rec_timer = 0.5
	if _cam_pill != null:
		_cam_pill.text = "[F] CAM: ON" if _bodycam_enabled else "[F] CAM: OFF"
	return _bodycam_enabled


func set_weapon_name(weapon_name: String) -> void:
	if _weapon_pill != null:
		_weapon_pill.text = "[1-3] " + weapon_name


func set_optic_name(optic_name: String) -> void:
	if _optic_pill != null:
		_optic_pill.text = "[O] " + optic_name


func _build_optic_overlay() -> void:
	_optic_overlay = Control.new()
	_optic_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_optic_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_optic_overlay.visible = false
	add_child(_optic_overlay)

	_optic_h_line = ColorRect.new()
	_optic_h_line.color = Color(0.05, 0.05, 0.05, 0.85)
	_optic_h_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_anchor(_optic_h_line, Vector2(0.5, 0.5), Vector2(-110, -1), Vector2(110, 1))
	_optic_overlay.add_child(_optic_h_line)

	_optic_v_line = ColorRect.new()
	_optic_v_line.color = Color(0.05, 0.05, 0.05, 0.85)
	_optic_v_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_anchor(_optic_v_line, Vector2(0.5, 0.5), Vector2(-1, -110), Vector2(1, 110))
	_optic_overlay.add_child(_optic_v_line)

	_optic_dot = ColorRect.new()
	_optic_dot.color = Color(1.0, 0.2, 0.16, 0.95)
	_optic_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_anchor(_optic_dot, Vector2(0.5, 0.5), Vector2(-3, -3), Vector2(3, 3))
	_optic_overlay.add_child(_optic_dot)


func set_ads_optic(active: bool, optic_id: int) -> void:
	if _optic_overlay == null:
		return
	_optic_overlay.visible = active
	if _scope_layer != null:
		_scope_layer.visible = active and optic_id == 3
	if not active:
		return
	var is_acog := optic_id == 3
	var is_holo := optic_id == 2
	_optic_h_line.visible = is_acog or is_holo
	_optic_v_line.visible = is_acog or is_holo
	if is_holo:
		_optic_h_line.color = Color(1.0, 0.22, 0.18, 0.72)
		_optic_v_line.color = Color(1.0, 0.22, 0.18, 0.72)
		_anchor(_optic_h_line, Vector2(0.5, 0.5), Vector2(-16, -1), Vector2(16, 1))
		_anchor(_optic_v_line, Vector2(0.5, 0.5), Vector2(-1, -16), Vector2(1, 16))
	elif is_acog:
		_optic_h_line.color = Color(0.05, 0.05, 0.05, 0.88)
		_optic_v_line.color = Color(0.05, 0.05, 0.05, 0.88)
		_anchor(_optic_h_line, Vector2(0.5, 0.5), Vector2(-120, -1), Vector2(120, 1))
		_anchor(_optic_v_line, Vector2(0.5, 0.5), Vector2(-1, -120), Vector2(1, 120))


func _build_blood_overlay() -> void:
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.45, 0.78, 1.0])
	ramp.colors = PackedColorArray([
		Color(0.55, 0.02, 0.02, 0.0),
		Color(0.55, 0.02, 0.02, 0.0),
		Color(0.50, 0.02, 0.02, 0.55),
		Color(0.36, 0.0, 0.0, 0.95)
	])
	var tex := GradientTexture2D.new()
	tex.gradient = ramp
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 256
	tex.height = 256

	_blood_overlay = TextureRect.new()
	_blood_overlay.texture = tex
	_blood_overlay.stretch_mode = TextureRect.STRETCH_SCALE
	_blood_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_blood_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_blood_overlay.modulate.a = 0.0
	add_child(_blood_overlay)

	_blood_flash = ColorRect.new()
	_blood_flash.color = Color(0.65, 0.03, 0.03, 0.0)
	_blood_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_blood_flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_blood_flash)


func _build_scope() -> void:
	_scope_layer = Control.new()
	_scope_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scope_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_scope_layer.visible = false
	add_child(_scope_layer)

	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.42, 0.72, 1.0])
	ramp.colors = PackedColorArray([
		Color(0, 0, 0, 0.0), Color(0, 0, 0, 0.0), Color(0, 0, 0, 0.62), Color(0, 0, 0, 0.97)
	])
	var texture := GradientTexture2D.new()
	texture.gradient = ramp
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.62)
	texture.width = 512
	texture.height = 512

	var vignette := TextureRect.new()
	vignette.texture = texture
	vignette.stretch_mode = TextureRect.STRETCH_SCALE
	vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vignette.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_scope_layer.add_child(vignette)


func _build_top_left_card() -> void:
	var card := _panel()
	_anchor(card, Vector2(0.0, 0.0), Vector2(20, 18), Vector2(356, 198))
	add_child(card)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.offset_left = 14
	box.offset_top = 10
	box.offset_right = -14
	box.offset_bottom = -10
	card.add_child(box)

	var time_hdr := _label("TIME", 12, TEXT_MUTED, false)
	box.add_child(time_hdr)

	_timer = _label("0:00.00", 28, TEXT_PRIMARY, false)
	box.add_child(_timer)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	box.add_child(row)

	_score = _label("YOU 0 / 0 Chud", 14, TEXT_PRIMARY, false)
	row.add_child(_score)

	_best = _label("BEST --.--", 13, TEXT_MUTED, false)
	row.add_child(_best)

	_enemy_label = _label("THE CHUD'S HEALTH  60 / 60", 12, TEXT_MUTED, false)
	box.add_child(_enemy_label)

	_enemy_bar = ProgressBar.new()
	_enemy_bar.custom_minimum_size = Vector2(0, 12)
	_enemy_bar.max_value = 60
	_enemy_bar.value = 60
	_style_bar(_enemy_bar, ACCENT_GREEN)
	box.add_child(_enemy_bar)

	_objective_label = _label("DEFEND DOORS  ·  ALLIES 3/3", 12, ACCENT_GREEN, false)
	box.add_child(_objective_label)


func _build_top_right_pills() -> void:
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 6)
	_anchor(stack, Vector2(1.0, 0.0), Vector2(-720, 16), Vector2(-20, 96))
	add_child(stack)

	_rec_label = _label("● REC  BODYCAM 04", 13, Color(0.96, 0.94, 0.90), true)
	_rec_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_rec_label.visible = _bodycam_enabled
	stack.add_child(_rec_label)

	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 6)
	bar.alignment = BoxContainer.ALIGNMENT_END
	stack.add_child(bar)

	_weapon_pill = _pill("[1-3] AK-74 (5.45mm)")
	_optic_pill = _pill("[O] IRON")
	_cam_pill = _pill("[F] CAM: ON" if _bodycam_enabled else "[F] CAM: OFF")
	_sfx_pill = _pill("[M] SFX: ON")
	_amb_pill = _pill("[B] AMB: ON")
	_view_pill = _pill("[V] 1P")
	_mode_pill = _pill("KIRK ONCE")
	_fps_pill = _pill("FPS: --")
	_settings_pill = _pill("[Tab] Settings")
	bar.add_child(_weapon_pill)
	bar.add_child(_optic_pill)
	bar.add_child(_cam_pill)
	bar.add_child(_sfx_pill)
	bar.add_child(_amb_pill)
	bar.add_child(_view_pill)
	bar.add_child(_mode_pill)
	bar.add_child(_fps_pill)
	bar.add_child(_settings_pill)


func _pill(text: String) -> Label:
	var label := _label(text, 13, TEXT_PRIMARY, false)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.custom_minimum_size = Vector2(96, 30)
	var style := StyleBoxFlat.new()
	style.bg_color = PANEL_BG
	style.border_color = PANEL_BORDER
	style.set_border_width_all(1)
	style.set_corner_radius_all(6)
	style.content_margin_left = 10
	style.content_margin_right = 10
	label.add_theme_stylebox_override("normal", style)
	return label


func _build_status_cue() -> void:
	_status_cue = _label("", 18, Color(1.0, 0.72, 0.36))
	_status_cue.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_anchor(_status_cue, Vector2(0.5, 1.0), Vector2(-220, -78), Vector2(220, -48))
	add_child(_status_cue)


func _build_message() -> void:
	_message = _label("", 40, Color(0.99, 0.90, 0.66))
	_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_message.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_anchor(_message, Vector2(0.5, 0.34), Vector2(-440, -22), Vector2(440, 44))
	add_child(_message)

	_hint = _label("", 13, Color(0.88, 0.91, 0.88))
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_anchor(_hint, Vector2(0.5, 1.0), Vector2(-600, -30), Vector2(600, -8))
	add_child(_hint)


func _build_end_modal() -> void:
	_end_modal = _panel()
	_end_modal.mouse_filter = Control.MOUSE_FILTER_STOP
	_anchor(_end_modal, Vector2(0.5, 0.5), Vector2(-220, -108), Vector2(220, 108))
	_end_modal.visible = false
	add_child(_end_modal)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.offset_left = 24
	box.offset_top = 20
	box.offset_right = -24
	box.offset_bottom = -20
	_end_modal.add_child(box)

	_end_title = _label("ROUND OVER", 28, Color(0.99, 0.90, 0.66), false)
	_end_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_end_title)

	_end_stats = _label("", 15, TEXT_MUTED, false)
	_end_stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_end_stats)

	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 14)
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(btn_row)

	var retry_btn := _button("Try Again", Color("c92b1d"))
	retry_btn.pressed.connect(func() -> void: restart_requested.emit())
	btn_row.add_child(retry_btn)

	var cfg_btn := _button("Settings", Color("2d4234"))
	cfg_btn.pressed.connect(func() -> void: open_settings())
	btn_row.add_child(cfg_btn)

	var quit_btn := _button("Quit", Color("333a34"))
	quit_btn.pressed.connect(func() -> void: quit_requested.emit())
	btn_row.add_child(quit_btn)


func _build_settings_modal() -> void:
	_settings_modal = _panel()
	_settings_modal.mouse_filter = Control.MOUSE_FILTER_STOP
	_anchor(_settings_modal, Vector2(0.5, 0.5), Vector2(-270, -284), Vector2(270, 284))
	_settings_modal.visible = false
	add_child(_settings_modal)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.offset_left = 24
	box.offset_top = 18
	box.offset_right = -24
	box.offset_bottom = -18
	_settings_modal.add_child(box)

	var title := _label("SETTINGS", 24, Color(0.99, 0.90, 0.66), false)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)

	box.add_child(_option_row("Mode", [["Kirk Once", "kirk_once"], ["Kirk Many Times", "kirk_many"]], _mode_buttons, func(val: Variant) -> void:
		_cur_mode = str(val)
		_emit_settings()
	))
	box.add_child(_option_row("AI Skill", [["Easy", "easy"], ["Normal", "normal"], ["Hard", "hard"]], _diff_buttons, func(val: Variant) -> void:
		_cur_diff = str(val)
		_emit_settings()
	))

	box.add_child(_option_row("Resolution", [["720p", "720p"], ["900p", "900p"], ["1080p", "1080p"]], _res_buttons, func(val: Variant) -> void:
		_cur_res = str(val)
		_emit_settings()
	))
	box.add_child(_option_row("Display", [["Windowed", false], ["Fullscreen", true]], _display_buttons, func(val: Variant) -> void:
		_cur_fullscreen = bool(val)
		_emit_settings()
	))
	box.add_child(_option_row("FPS Cap", [["30", 30], ["60", 60], ["90", 90], ["120", 120]], _fps_buttons, func(val: Variant) -> void:
		_cur_fps = int(val)
		_emit_settings()
	))
	box.add_child(_option_row("Graphics", [["Low", "low"], ["Medium", "medium"], ["High", "high"]], _gfx_buttons, func(val: Variant) -> void:
		_cur_gfx = str(val)
		_emit_settings()
	))
	box.add_child(_option_row("FSR 2", [["Off", "off"], ["Quality", "quality"], ["Balanced", "balanced"], ["Perf", "performance"]], _fsr_buttons, func(val: Variant) -> void:
		_cur_fsr = str(val)
		_emit_settings()
	))

	var vol_row := HBoxContainer.new()
	vol_row.add_theme_constant_override("separation", 8)
	var vol_lbl := _label("Volume", 14, TEXT_MUTED, false)
	vol_lbl.custom_minimum_size = Vector2(96, 34)
	vol_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	vol_row.add_child(vol_lbl)
	_volume_slider = HSlider.new()
	_volume_slider.min_value = 0.0
	_volume_slider.max_value = 100.0
	_volume_slider.step = 5.0
	_volume_slider.value = float(_cur_volume)
	_volume_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_volume_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_volume_slider.value_changed.connect(func(v: float) -> void:
		_cur_volume = clampi(int(round(v)), 0, 100)
		if _volume_value_label != null:
			_volume_value_label.text = "%d%%" % _cur_volume
		if AudioServer.bus_count > 0:
			AudioServer.set_bus_mute(0, _cur_volume <= 0)
			AudioServer.set_bus_volume_db(0, linear_to_db(maxf(0.001, float(_cur_volume) / 100.0)))
	)
	_volume_slider.drag_ended.connect(func(_changed: bool) -> void:
		_emit_settings()
	)
	vol_row.add_child(_volume_slider)
	_volume_value_label = _label("%d%%" % _cur_volume, 14, TEXT_PRIMARY, false)
	_volume_value_label.custom_minimum_size = Vector2(48, 34)
	_volume_value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_volume_value_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	vol_row.add_child(_volume_value_label)
	box.add_child(vol_row)

	var close_row := HBoxContainer.new()
	close_row.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(close_row)
	var close_btn := _button("Close [Tab]", Color("333a34"))
	close_btn.pressed.connect(func() -> void: close_settings())
	close_row.add_child(close_btn)


func _option_row(label_text: String, choices: Array, store: Dictionary, on_pick: Callable) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var lbl := _label(label_text, 14, TEXT_MUTED, false)
	lbl.custom_minimum_size = Vector2(96, 34)
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(lbl)
	for pair in choices:
		var btn := _choice_button(str(pair[0]))
		var val: Variant = pair[1]
		btn.pressed.connect(func() -> void: on_pick.call(val))
		row.add_child(btn)
		store[val] = btn
	return row


func _choice_button(text: String) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.custom_minimum_size = Vector2(68, 34)
	btn.add_theme_font_size_override("font_size", 14)
	btn.add_theme_color_override("font_color", TEXT_PRIMARY)
	return btn


func _style_choice_group(store: Dictionary, active_val: Variant) -> void:
	for val in store:
		var btn: Button = store[val]
		var active: bool = val == active_val
		var style := StyleBoxFlat.new()
		style.bg_color = Color("2e5a37") if active else Color("232924")
		style.border_color = ACCENT_GREEN if active else PANEL_BORDER
		style.set_border_width_all(2 if active else 1)
		style.set_corner_radius_all(5)
		btn.add_theme_stylebox_override("normal", style)
		var hover := style.duplicate()
		hover.bg_color = style.bg_color.lightened(0.12)
		btn.add_theme_stylebox_override("hover", hover)
		btn.add_theme_stylebox_override("pressed", hover)


func _emit_settings() -> void:
	_refresh_settings_buttons()
	settings_changed.emit({
		"mode": _cur_mode,
		"difficulty": _cur_diff,
		"resolution": _cur_res,
		"fps_cap": _cur_fps,
		"fullscreen": _cur_fullscreen,
		"graphics": _cur_gfx,
		"fsr": _cur_fsr,
		"volume": _cur_volume,
	})


func _refresh_settings_buttons() -> void:
	_style_choice_group(_mode_buttons, _cur_mode)
	_style_choice_group(_diff_buttons, _cur_diff)
	_style_choice_group(_res_buttons, _cur_res)
	_style_choice_group(_display_buttons, _cur_fullscreen)
	_style_choice_group(_fps_buttons, _cur_fps)
	_style_choice_group(_gfx_buttons, _cur_gfx)
	_style_choice_group(_fsr_buttons, _cur_fsr)


func set_settings_values(res: String, fps: int, fullscreen: bool, graphics: String, mode := "kirk_once", difficulty := "normal", fsr := "off", volume := 15) -> void:
	_cur_mode = mode
	_cur_diff = difficulty
	_cur_res = res
	_cur_fps = fps
	_cur_fullscreen = fullscreen
	_cur_gfx = graphics
	_cur_fsr = fsr
	_cur_volume = clampi(volume, 0, 100)
	if _volume_slider != null:
		_volume_slider.set_value_no_signal(float(_cur_volume))
	if _volume_value_label != null:
		_volume_value_label.text = "%d%%" % _cur_volume
	_refresh_settings_buttons()
	set_mode_label(mode)


func set_mode_label(mode: String) -> void:
	if _mode_pill != null:
		_mode_pill.text = "KIRK MANY TIMES" if mode == "kirk_many" else "KIRK ONCE"


func open_settings() -> void:
	_settings_modal.visible = true
	settings_opened.emit()


func close_settings() -> void:
	_settings_modal.visible = false
	settings_closed.emit()


func toggle_settings() -> bool:
	if _settings_modal.visible:
		close_settings()
	else:
		open_settings()
	return _settings_modal.visible


func is_settings_open() -> bool:
	return _settings_modal != null and _settings_modal.visible


func _button(text: String, bg: Color) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.custom_minimum_size = Vector2(140, 42)
	btn.add_theme_font_size_override("font_size", 16)
	btn.add_theme_color_override("font_color", TEXT_PRIMARY)
	var normal := StyleBoxFlat.new()
	normal.bg_color = bg
	normal.set_corner_radius_all(6)
	var hover := StyleBoxFlat.new()
	hover.bg_color = bg.lightened(0.14)
	hover.set_corner_radius_all(6)
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", hover)
	return btn


func show_end_modal(title: String, stats: String) -> void:
	_message.text = ""
	_end_title.text = title
	_end_stats.text = stats
	_end_modal.visible = true


func set_time(seconds: float) -> void:
	var mins := int(seconds / 60.0)
	var rem := fmod(seconds, 60.0)
	_timer.text = "%d:%05.2f" % [mins, rem]


func set_score(player_wins: int, enemy_wins: int) -> void:
	_score.text = "YOU %d / %d Chud" % [player_wins, enemy_wins]


func set_best(seconds: float) -> void:
	_best.text = "BEST --.--" if seconds <= 0.0 else "BEST %0.2fs" % seconds


func set_audio_state(sfx_on: bool, amb_on: bool) -> void:
	_sfx_pill.text = "[M] SFX: ON" if sfx_on else "[M] SFX: OFF"
	_amb_pill.text = "[B] AMB: ON" if amb_on else "[B] AMB: OFF"


func set_view_mode(first_person: bool) -> void:
	_view_pill.text = "[V] 1P" if first_person else "[V] 3P"


func show_hit(headshot := false) -> void:
	show_kirked_hit(headshot)


func show_kirked_hit(headshot := false) -> void:
	if _status_tween != null and _status_tween.is_valid():
		_status_tween.kill()
	_status_cue.text = "KIRKED HIM (HEADSHOT)" if headshot else "KIRKED HIM"
	_status_cue.modulate.a = 1.0
	_status_tween = create_tween()
	_status_tween.tween_interval(0.55)
	_status_tween.tween_property(_status_cue, "modulate:a", 0.0, 0.25)


func _build_kill_ui() -> void:
	_kill_banner = Panel.new()
	_kill_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_anchor(_kill_banner, Vector2(0.5, 0.66), Vector2(-175, -32), Vector2(175, 32))
	var b_style := StyleBoxFlat.new()
	b_style.bg_color = Color(0.11, 0.05, 0.05, 0.90)
	b_style.border_color = Color("e85d4a")
	b_style.set_border_width_all(2)
	b_style.set_corner_radius_all(6)
	_kill_banner.add_theme_stylebox_override("panel", b_style)
	_kill_banner.visible = false
	add_child(_kill_banner)

	var vbox := VBoxContainer.new()
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vbox.add_theme_constant_override("separation", 2)
	_kill_banner.add_child(vbox)

	_kill_banner_title = _label("★ KIRKED ★", 22, Color(1.0, 0.86, 0.42), true)
	_kill_banner_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(_kill_banner_title)

	_kill_banner_sub = _label("AK-74  ·  ELIMINATED", 12, Color(0.95, 0.72, 0.68), true)
	_kill_banner_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(_kill_banner_sub)

	_kill_feed = VBoxContainer.new()
	_kill_feed.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_kill_feed.add_theme_constant_override("separation", 6)
	_anchor(_kill_feed, Vector2(1.0, 0.0), Vector2(-360, 82), Vector2(-14, 246))
	add_child(_kill_feed)


func show_kill_banner(weapon_name: String, headshot: bool, streak := 1, victim_label := "CHUD") -> void:
	if _kill_banner != null:
		if _kill_banner_tween != null and _kill_banner_tween.is_valid():
			_kill_banner_tween.kill()
		_kill_banner_title.text = "★ KIRKED · HEADSHOT ★" if headshot else "★ KIRKED ★"
		_kill_banner_sub.text = (
			"%s  ·  %d× STREAK" % [weapon_name, streak] if streak > 1 else "%s  ·  ELIMINATED" % weapon_name
		)
		_kill_banner.visible = true
		_kill_banner.modulate.a = 1.0
		_kill_banner.pivot_offset = _kill_banner.size * 0.5
		_kill_banner.scale = Vector2(0.82, 0.82)
		_kill_banner_tween = create_tween()
		_kill_banner_tween.tween_property(_kill_banner, "scale", Vector2.ONE, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_kill_banner_tween.tween_interval(1.45)
		_kill_banner_tween.tween_property(_kill_banner, "modulate:a", 0.0, 0.35)
		_kill_banner_tween.tween_callback(func() -> void: _kill_banner.visible = false)

	if _kill_feed != null:
		while _kill_feed.get_child_count() >= MAX_KILL_FEED:
			var oldest := _kill_feed.get_child(0)
			_kill_feed.remove_child(oldest)
			oldest.queue_free()
		var row := PanelContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var r_style := StyleBoxFlat.new()
		r_style.bg_color = Color(0.09, 0.07, 0.07, 0.84)
		r_style.border_color = Color("e8b84a") if headshot else Color("e85d4a")
		r_style.border_width_left = 3
		r_style.set_corner_radius_all(4)
		r_style.content_margin_left = 10
		r_style.content_margin_right = 10
		r_style.content_margin_top = 4
		r_style.content_margin_bottom = 4
		row.add_theme_stylebox_override("panel", r_style)
		var hs_tag := "  [HS]" if headshot else ""
		var lbl := _label("YOU  [%s]  ▸  KIRKED %s%s" % [weapon_name, victim_label, hs_tag], 12, Color(0.98, 0.94, 0.88), true)
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(lbl)
		_kill_feed.add_child(row)
		var ft := row.create_tween()
		ft.tween_interval(4.0)
		ft.tween_property(row, "modulate:a", 0.0, 0.35)
		ft.tween_callback(row.queue_free)


func set_ammo(_current: int, _maximum: int, reloading: bool) -> void:
	if reloading:
		if _status_tween != null and _status_tween.is_valid():
			_status_tween.kill()
		_status_cue.modulate.a = 1.0
		_status_cue.text = "RELOADING..."
	elif _status_cue.text == "RELOADING...":
		_status_cue.text = ""


func show_jam() -> void:
	if _status_tween != null and _status_tween.is_valid():
		_status_tween.kill()
	_status_cue.text = "EMPTY / JAMMED — PRESS R"
	_status_cue.modulate.a = 1.0
	_status_tween = create_tween()
	_status_tween.tween_interval(1.2)
	_status_tween.tween_property(_status_cue, "modulate:a", 0.0, 0.35)


func set_scoped(scoped: bool) -> void:
	_scope_layer.visible = scoped


func set_player_health(current: int, maximum: int) -> void:
	var ratio := clampf(float(current) / float(max(1, maximum)), 0.0, 1.0)
	var injury := 1.0 - ratio
	_blood_overlay.modulate.a = pow(injury, 1.2) * 0.88


func flash_damage() -> void:
	if _blood_tween != null and _blood_tween.is_valid():
		_blood_tween.kill()
	_blood_flash.color.a = 0.36
	_blood_tween = create_tween()
	_blood_tween.tween_property(_blood_flash, "color:a", 0.0, 0.32)


func set_enemy_health(current: int, maximum: int) -> void:
	_enemy_bar.max_value = maximum
	_enemy_bar.value = current
	_enemy_label.text = "THE CHUD'S HEALTH  %d / %d" % [current, maximum]


func set_objective(text: String, color := ACCENT_GREEN) -> void:
	if _objective_label != null:
		_objective_label.text = text
		_objective_label.add_theme_color_override("font_color", color)


func show_message(text: String) -> void:
	_message.text = text


func set_hint(text: String) -> void:
	_hint.text = text


func _panel() -> Panel:
	var panel := Panel.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = PANEL_BG
	style.border_color = PANEL_BORDER
	style.set_border_width_all(1)
	style.set_corner_radius_all(6)
	panel.add_theme_stylebox_override("panel", style)
	return panel


func _label(text: String, size: int, color: Color, outline := true) -> Label:
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	if outline:
		label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.8))
		label.add_theme_constant_override("outline_size", 5)
	return label


func _anchor(control: Control, anchors: Vector2, top_left: Vector2, bottom_right: Vector2) -> void:
	control.anchor_left = anchors.x
	control.anchor_right = anchors.x
	control.anchor_top = anchors.y
	control.anchor_bottom = anchors.y
	control.offset_left = top_left.x
	control.offset_top = top_left.y
	control.offset_right = bottom_right.x
	control.offset_bottom = bottom_right.y


func _style_bar(bar: ProgressBar, fill: Color) -> void:
	bar.show_percentage = false
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var background := StyleBoxFlat.new()
	background.bg_color = Color(0.0, 0.0, 0.0, 0.5)
	background.set_corner_radius_all(3)

	var fill_style := StyleBoxFlat.new()
	fill_style.bg_color = fill
	fill_style.set_corner_radius_all(3)

	bar.add_theme_stylebox_override("background", background)
	bar.add_theme_stylebox_override("fill", fill_style)
