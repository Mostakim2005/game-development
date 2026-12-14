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
const ENEMY_SPAWN := Vector3(-12.0, 0.1, -8.0)
const HINT_IDLE := "WASD move  ·  Space jump  ·  Shift sprint  ·  LMB tag  ·  Esc release mouse"

var player
var enemy
var hud
var sfx

var _elapsed := 0.0
var _started := false
var _running := true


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

	enemy.health_changed.connect(hud.set_enemy_health)
	enemy.died.connect(_on_enemy_died)
	enemy.fired.connect(func() -> void: sfx.play("shot", -10.0, 0.8))

	hud.set_player_health(player.health, player.max_health)
	hud.set_enemy_health(enemy.health, enemy.max_health)
	hud.set_hint(HINT_IDLE)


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


func _on_enemy_died() -> void:
	if not _running:
		return
	_running = false
	hud.show_message("TAGGED IN %0.2f s" % _elapsed)
	hud.set_hint("Press R to run it again")
	sfx.play("down", -3.0)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await get_tree().create_timer(1.1).timeout
	if is_instance_valid(enemy):
		enemy.queue_free()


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
	sky_material.sky_top_color = Color("3d6685")
	sky_material.sky_horizon_color = Color("c6ccce")
	sky_material.ground_horizon_color = Color("b3ada0")
	sky_material.ground_bottom_color = Color("43443f")
	sky_material.sun_angle_max = 18.0

	var sky := Sky.new()
	sky.sky_material = sky_material

	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.ambient_light_energy = 0.65
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.fog_enabled = true
	environment.fog_light_color = Color("a8b3ba")
	environment.fog_density = 0.004
	environment.fog_sky_affect = 0.3

	var world_environment := WorldEnvironment.new()
	world_environment.environment = environment
	add_child(world_environment)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-46.0, 34.0, 0.0)
	sun.light_color = Color("ffe6c2")
	sun.light_energy = 1.55
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 80.0
	add_child(sun)
