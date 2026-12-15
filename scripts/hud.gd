extends CanvasLayer
## HUD and menus as real Controls, not canvas painting: crisp text at any DPI and
## accessible to screen readers with no extra work.

var _timer: Label
var _best: Label
var _health_bar: ProgressBar
var _health_label: Label
var _enemy_bar: ProgressBar
var _message: Label
var _hint: Label
var _hit_marker: Label
var _hit_tween: Tween


func _ready() -> void:
	layer = 1
	_build_crosshair()
	_build_timer()
	_build_enemy_bar()
	_build_health()
	_build_message()


func _build_crosshair() -> void:
	var crosshair := _label("+", 24, Color(0.95, 0.96, 0.94))
	crosshair.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	crosshair.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_anchor(crosshair, Vector2(0.5, 0.5), Vector2(-24, -24), Vector2(24, 24))
	add_child(crosshair)

	# Four diagonal ticks would be four nodes; one glyph reads the same and is one node.
	_hit_marker = _label("✕", 40, Color(1.0, 0.62, 0.28))
	_hit_marker.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hit_marker.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_hit_marker.modulate.a = 0.0
	_anchor(_hit_marker, Vector2(0.5, 0.5), Vector2(-32, -34), Vector2(32, 34))
	add_child(_hit_marker)


func _build_timer() -> void:
	_timer = _label("0.00", 26, Color(0.99, 0.99, 0.97))
	_timer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_anchor(_timer, Vector2(0.5, 0.0), Vector2(-100, 18), Vector2(100, 52))
	add_child(_timer)

	_best = _label("BEST  --.--", 16, Color(0.86, 0.92, 0.96))
	_best.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_anchor(_best, Vector2(0.5, 0.0), Vector2(-120, 66), Vector2(120, 88))
	add_child(_best)


func _build_enemy_bar() -> void:
	_enemy_bar = ProgressBar.new()
	_enemy_bar.max_value = 100
	_enemy_bar.value = 100
	_style_bar(_enemy_bar, Color(0.86, 0.3, 0.22))
	_anchor(_enemy_bar, Vector2(0.5, 0.0), Vector2(-86, 54), Vector2(86, 62))
	add_child(_enemy_bar)


func _build_health() -> void:
	_health_label = _label("HEALTH  100", 14, Color(0.93, 0.95, 0.93))
	_anchor(_health_label, Vector2(0.0, 1.0), Vector2(32, -90), Vector2(240, -68))
	add_child(_health_label)

	_health_bar = ProgressBar.new()
	_health_bar.max_value = 100
	_health_bar.value = 100
	_style_bar(_health_bar, Color(0.42, 0.78, 0.46))
	_anchor(_health_bar, Vector2(0.0, 1.0), Vector2(32, -64), Vector2(232, -48))
	add_child(_health_bar)


func _build_message() -> void:
	_message = _label("", 44, Color(0.99, 0.88, 0.62))
	_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_message.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	# Above the crosshair, so a result banner never covers what just died.
	_anchor(_message, Vector2(0.5, 0.34), Vector2(-420, -22), Vector2(420, 44))
	add_child(_message)

	_hint = _label("Click to grab the mouse  ·  WASD move  ·  Space jump  ·  Shift sprint  ·  LMB tag", 14, Color(0.86, 0.89, 0.85))
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_anchor(_hint, Vector2(0.5, 1.0), Vector2(-500, -34), Vector2(500, -12))
	add_child(_hint)


func set_time(seconds: float) -> void:
	_timer.text = "%0.2f" % seconds


func set_best(seconds: float) -> void:
	_best.text = "BEST  --.--" if seconds <= 0.0 else "BEST  %0.2f" % seconds


## Flash the hit marker. Called on every tag that lands.
func show_hit() -> void:
	if _hit_tween != null and _hit_tween.is_valid():
		_hit_tween.kill()
	_hit_marker.modulate.a = 1.0
	_hit_tween = create_tween()
	_hit_tween.tween_property(_hit_marker, "modulate:a", 0.0, 0.22)


func set_player_health(current: int, maximum: int) -> void:
	_health_bar.max_value = maximum
	_health_bar.value = current
	_health_label.text = "HEALTH  %d" % current


func set_enemy_health(current: int, maximum: int) -> void:
	_enemy_bar.max_value = maximum
	_enemy_bar.value = current


func show_message(text: String) -> void:
	_message.text = text


func set_hint(text: String) -> void:
	_hint.text = text


func _label(text: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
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
	background.bg_color = Color(0.0, 0.0, 0.0, 0.45)
	background.set_corner_radius_all(2)

	var fill_style := StyleBoxFlat.new()
	fill_style.bg_color = fill
	fill_style.set_corner_radius_all(2)

	bar.add_theme_stylebox_override("background", background)
	bar.add_theme_stylebox_override("fill", fill_style)
