extends CanvasLayer
## Bodycam-inspired diegetic HUD + Chud Shot top-left stats card & centered End-of-Round Modal:
## - No crosshair, no concrete player health number/bar, no concrete ammo counter.
## - Radial bloody screen vignette intensifies as health drops + crimson hit flash.
## - Brief non-numeric status cue only on dry-fire/jam or active reload.
## - Centered End-of-Round modal with clickable "Try Again" and "Quit" buttons.

signal restart_requested
signal quit_requested

const PANEL_BG := Color(0.08, 0.10, 0.08, 0.86)
const PANEL_BORDER := Color(0.24, 0.28, 0.24, 0.7)
const TEXT_PRIMARY := Color(0.94, 0.96, 0.93)
const TEXT_MUTED := Color(0.70, 0.78, 0.72)
const ACCENT_GREEN := Color(0.46, 0.80, 0.50)

var _bodycam_rect: ColorRect
var _bodycam_enabled := true
var _rec_label: Label
var _rec_blink := 0.0
var _weapon_pill: Label
var _cam_pill: Label
var _blood_overlay: TextureRect
var _blood_flash: ColorRect
var _blood_tween: Tween
var _timer: Label
var _score: Label
var _best: Label
var _enemy_label: Label
var _enemy_bar: ProgressBar
var _sfx_pill: Label
var _amb_pill: Label
var _view_pill: Label
var _status_cue: Label
var _status_tween: Tween
var _message: Label
var _hint: Label
var _scope_layer: Control
var _end_modal: Panel
var _end_title: Label
var _end_stats: Label


func _ready() -> void:
	layer = 1
	_build_bodycam_shader()
	_build_blood_overlay()
	_build_scope()
	_build_top_left_card()
	_build_top_right_pills()
	_build_status_cue()
	_build_message()
	_build_end_modal()


func _process(delta: float) -> void:
	if _rec_label == null:
		return
	_rec_blink += delta
	var dot := "●" if fmod(_rec_blink, 1.2) < 0.7 else "○"
	var dt := Time.get_datetime_dict_from_system()
	_rec_label.text = "%s REC  BODYCAM 04  %04d-%02d-%02d %02d:%02d:%02d" % [
		dot, dt["year"], dt["month"], dt["day"], dt["hour"], dt["minute"], dt["second"]
	]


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
	if _cam_pill != null:
		_cam_pill.text = "[F] CAM: ON" if _bodycam_enabled else "[F] CAM: OFF"
	return _bodycam_enabled


func set_weapon_name(weapon_name: String) -> void:
	if _weapon_pill != null:
		_weapon_pill.text = "[1-3] " + weapon_name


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
	_anchor(card, Vector2(0.0, 0.0), Vector2(20, 18), Vector2(316, 174))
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


func _build_top_right_pills() -> void:
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 6)
	_anchor(stack, Vector2(1.0, 0.0), Vector2(-460, 16), Vector2(-20, 96))
	add_child(stack)

	_rec_label = _label("● REC  BODYCAM 04", 13, Color(0.96, 0.94, 0.90), true)
	_rec_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	stack.add_child(_rec_label)

	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 6)
	bar.alignment = BoxContainer.ALIGNMENT_END
	stack.add_child(bar)

	_weapon_pill = _pill("[1-3] AK-74 (5.45mm)")
	_cam_pill = _pill("[F] CAM: ON")
	_sfx_pill = _pill("[M] SFX: ON")
	_amb_pill = _pill("[B] AMB: ON")
	_view_pill = _pill("[V] 1P")
	bar.add_child(_weapon_pill)
	bar.add_child(_cam_pill)
	bar.add_child(_sfx_pill)
	bar.add_child(_amb_pill)
	bar.add_child(_view_pill)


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

	var quit_btn := _button("Quit", Color("333a34"))
	quit_btn.pressed.connect(func() -> void: quit_requested.emit())
	btn_row.add_child(quit_btn)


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
