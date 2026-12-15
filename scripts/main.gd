extends Node3D
## Wires the slice together: environment, arena, player, runner, HUD, round clock.
##
## The clock only starts on the player's first input, so spawning into the map or
## alt-tabbing does not burn the run.

const PLAYER_SCENE := preload("res://scenes/player.tscn")
const ENEMY_SCENE := preload("res://scenes/enemy.tscn")
const ARENA_SCRIPT := preload("res://scripts/arena.gd")
const HUD_SCRIPT := preload("res://scripts/hud.gd")
const SOUND_SCRIPT := preload("res://scripts/sound.gd")

const PLAYER_SPAWN := Vector3(2.0, 0.1, 14.0)
const ENEMY_SPAWN := Vector3(-13.0, 0.1, -4.5)
const HINT_IDLE := "Click to grab the mouse  ·  WASD move  ·  Space jump  ·  Shift sprint  ·  LMB tag"
const BEST_PATH := "user://arena_tag_best.cfg"

var player
var enemy
var hud
var sfx

var _elapsed := 0.0
var _started := false
var _running := true
var _best := 0.0


func _ready() -> void:
	_build_environment()
	add_child(ARENA_SCRIPT.new())

	hud = HUD_SCRIPT.new()
	add_child(hud)

	sfx = SOUND_SCRIPT.new()
	add_child(sfx)

	player = PLAYER_SCENE.instantiate()
	player.position = PLAYER_SPAWN
	add_child(player)

	enemy = ENEMY_SCENE.instantiate()
	enemy.position = ENEMY_SPAWN
	add_child(enemy)
	enemy.setup(player)

	player.health_changed.connect(hud.set_player_health)
	player.died.connect(_on_player_died)
	player.fired.connect(_on_player_fired)
	player.tagged.connect(_on_player_tagged)
	player.hurt.connect(func() -> void: sfx.play("hurt", -4.0))
	player.stepped.connect(func() -> void: sfx.play("step", -16.0, randf_range(0.9, 1.1)))
	player.captured.connect(_on_player_captured)
	player.released.connect(_on_player_released)

	enemy.health_changed.connect(hud.set_enemy_health)
	enemy.died.connect(_on_enemy_died)
	enemy.fired.connect(func() -> void: sfx.play("shot", -10.0, 0.8))

	hud.set_player_health(player.health, player.max_health)
	hud.set_enemy_health(enemy.health, enemy.max_health)
	hud.set_best(_load_best())
	hud.set_hint(HINT_IDLE)
	hud.show_message("CLICK TO PLAY")


func _on_player_captured() -> void:
	if _running:
		hud.show_message("")


func _on_player_released() -> void:
	if _running and player.alive:
		hud.show_message("PAUSED — CLICK TO RESUME")


func _process(delta: float) -> void:
	if _running:
		_tick_clock(delta)
	if Input.is_action_just_pressed("restart"):
		get_tree().reload_current_scene()


func _tick_clock(delta: float) -> void:
	if not _started:
		# Start on real movement rather than on raw input, so window focus or a
		# stray event cannot start the run before the player has control.
		# Horizontal only: dropping onto the floor must not begin the clock.
		if Vector2(player.velocity.x, player.velocity.z).length() < 0.5:
			return
		_started = true
	_elapsed += delta
	hud.set_time(_elapsed)


func _on_player_fired(origin: Vector3, _direction: Vector3) -> void:
	sfx.play("shot", -3.0, randf_range(0.96, 1.04))
	if _running and is_instance_valid(enemy):
		enemy.ai_hears(origin)


func _on_player_tagged() -> void:
	sfx.play("hit", -5.0, randf_range(0.95, 1.05))
	sfx.play("marker", -13.0)
	hud.show_hit()


func _on_enemy_died() -> void:
	if not _running:
		return
	_running = false
	var new_best := _best <= 0.0 or _elapsed < _best
	if new_best:
		_best = _elapsed
		_save_best(_best)
		hud.set_best(_best)
	hud.show_message(("NEW BEST  %0.2f s" if new_best else "TAGGED IN %0.2f s") % _elapsed)
	hud.set_hint("Press R to run it again")
	sfx.play("down", -3.0)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await get_tree().create_timer(1.1).timeout
	if is_instance_valid(enemy):
		enemy.queue_free()


func _load_best() -> float:
	var config := ConfigFile.new()
	if config.load(BEST_PATH) != OK:
		return 0.0
	_best = float(config.get_value("best", "seconds", 0.0))
	return _best


func _save_best(seconds: float) -> void:
	var config := ConfigFile.new()
	config.set_value("best", "seconds", seconds)
	config.save(BEST_PATH)


func _on_player_died() -> void:
	if not _running:
		return
	_running = false
	hud.set_player_health(0, player.max_health)
	hud.show_message("YOU WERE TAGGED")
	hud.set_hint("Press R to try again")
	sfx.play("hurt", -1.0, 0.72)


func _build_environment() -> void:
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color("3f9fd9")
	sky_material.sky_horizon_color = Color("cfe8f4")
	sky_material.ground_horizon_color = Color("d8e2e6")
	sky_material.ground_bottom_color = Color("8d979c")
	sky_material.sun_angle_max = 0.0
	sky_material.sun_curve = 0.12

	# Cloud cover from a runtime noise texture. The ramp is what turns flat noise into
	# puffs: below the threshold the alpha is zero, so most of the sky stays blue.
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.56, 0.64, 1.0])
	ramp.colors = PackedColorArray([
		Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.9), Color(1, 1, 1, 0.95)
	])
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.022
	noise.fractal_octaves = 5
	noise.fractal_gain = 0.55
	var clouds := NoiseTexture2D.new()
	clouds.width = 512
	clouds.height = 512
	clouds.seamless = true
	clouds.noise = noise
	clouds.color_ramp = ramp
	sky_material.sky_cover = clouds
	sky_material.sky_cover_modulate = Color(1.0, 1.0, 1.0, 0.9)

	var sky := Sky.new()
	sky.sky_material = sky_material

	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("c4d8ec")
	environment.ambient_light_energy = 0.34
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	environment.tonemap_mode = Environment.TONE_MAPPER_ACES
	environment.tonemap_exposure = 0.88
	environment.tonemap_white = 6.0
	environment.adjustment_enabled = true
	environment.adjustment_contrast = 1.08
	environment.adjustment_saturation = 1.12
	environment.fog_enabled = true
	environment.fog_light_color = Color("bcd9ec")
	environment.fog_density = 0.0016
	environment.fog_sky_affect = 0.18
	environment.ssao_enabled = true
	environment.ssao_radius = 0.85
	environment.ssao_intensity = 1.8
	environment.ssao_power = 1.6
	environment.ssao_detail = 0.5
	environment.glow_enabled = true
	environment.glow_intensity = 0.22
	environment.glow_bloom = 0.03
	environment.glow_hdr_threshold = 1.25
	environment.set("glow_levels/2", 0.6)
	environment.set("glow_levels/3", 0.4)

	var world_environment := WorldEnvironment.new()
	world_environment.environment = environment
	add_child(world_environment)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-44.0, 40.0, 0.0)
	sun.light_color = Color("fff0d4")
	sun.light_energy = 1.45
	sun.shadow_enabled = true
	sun.shadow_blur = 2.0
	sun.shadow_bias = 0.14
	sun.shadow_normal_bias = 2.2
	sun.directional_shadow_max_distance = 70.0
	add_child(sun)

	# Cool fill from the shadow side. No shadows: it is only there to lift the dark faces.
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-20.0, -140.0, 0.0)
	fill.light_color = Color("a8c8ff")
	fill.light_energy = 0.5
	fill.shadow_enabled = false
	add_child(fill)
