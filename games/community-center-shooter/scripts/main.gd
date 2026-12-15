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
const SETTINGS_SCRIPT := preload("res://scripts/settings_manager.gd")
const ALLY_SCRIPT := preload("res://scripts/ally.gd")

const PLAYER_SPAWN := Vector3(2.0, 0.1, 13.5)
const BREACH_POINT := Vector3(0.0, 0.0, -15.4)
const ALLY_SPAWNS: Array[Vector3] = [
	Vector3(-1.1, 0.1, -17.2),
	Vector3(1.1, 0.1, -17.4),
	Vector3(0.0, 0.1, -18.6),
]
const ALLY_COLORS: Array[Color] = [
	Color("2d6ca8"),
	Color("2f8578"),
	Color("c28734"),
]
const ENEMY_SPAWNS: Array[Vector3] = [
	Vector3(-15.0, 0.1, -11.5),
	Vector3(15.0, 0.1, -11.5),
	Vector3(-16.5, 0.1, 6.5),
	Vector3(16.5, 0.1, 7.5),
]
const HINT_IDLE := "Click to play  ·  WASD move  ·  Q/E peek  ·  Shift sprint  ·  C crouch  ·  Z prone  ·  Ctrl+WASD roll  ·  1-5 weapons  ·  X suppressor  ·  O sight  ·  RMB aim  ·  R reload  ·  V 1P/3P  ·  Tab settings"
const BEST_PATH := "user://arena_tag_best.cfg"
const WAVE_SPAWN_DELAY := 5.0
const KILL_RESPAWN_DELAY := 2.8

static var _player_wins := 0
static var _enemy_wins := 0

var player
var enemy
var enemies: Array = []
var hud
var sfx
var settings
var allies: Array = []

var _environment: Environment
var _sun: DirectionalLight3D
var _elapsed := 0.0
var _started := false
var _running := true
var _best := 0.0
var _kills := 0
var _best_kills := 0
var _mode := "kirk_once"
var _spawn_timer := 0.0
var _last_hit_headshot := false
var _current_weapon_name := "AK-74"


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

	for i in ALLY_SPAWNS.size():
		var ally := ALLY_SCRIPT.new()
		ally.position = ALLY_SPAWNS[i]
		add_child(ally)
		ally.setup(ALLY_COLORS[i])
		ally.injured.connect(_on_ally_injured)
		allies.append(ally)

	player.health_changed.connect(hud.set_player_health)
	player.died.connect(_on_player_died)
	player.fired.connect(_on_player_fired)
	player.tagged.connect(_on_player_tagged)
	player.hit_confirmed.connect(_on_hit_confirmed)
	player.ammo_changed.connect(hud.set_ammo)
	player.scoped_changed.connect(hud.set_scoped)
	player.view_changed.connect(hud.set_view_mode)
	player.weapon_changed.connect(_on_weapon_changed)
	player.suppressor_changed.connect(_on_suppressor_changed)
	player.optic_changed.connect(hud.set_optic_name)
	player.ads_optic_changed.connect(hud.set_ads_optic)
	player.dry_fired.connect(_on_player_dry_fired)
	player.hurt.connect(_on_player_hurt)
	player.stepped.connect(func() -> void: sfx.play("step", -16.0, randf_range(0.9, 1.1)))
	player.captured.connect(_on_player_captured)
	player.released.connect(_on_player_released)

	hud.restart_requested.connect(func() -> void: get_tree().reload_current_scene())
	hud.quit_requested.connect(func() -> void: get_tree().quit())
	hud.settings_changed.connect(_on_settings_changed)
	hud.settings_opened.connect(_on_settings_opened)
	hud.settings_closed.connect(_on_settings_closed)

	settings = SETTINGS_SCRIPT.new()
	settings.load_settings()
	_mode = settings.mode
	settings.apply(get_tree(), _environment, _sun)
	for ally in allies:
		ally.set_detail_level(settings.detail_level())
	hud.set_settings_values(settings.resolution, settings.fps_cap, settings.fullscreen, settings.graphics, _mode, settings.difficulty, settings.fsr, settings.volume)

	_load_best()
	if _mode == "kirk_many":
		enemy = _spawn_enemy(ENEMY_SPAWNS[randi() % ENEMY_SPAWNS.size()])
		_spawn_timer = WAVE_SPAWN_DELAY
		hud.set_enemy_health(enemies.size(), 4)
		hud.set_objective("KIRK MANY TIMES  ·  KILLS 0  ·  BEST %d" % _best_kills)
	else:
		enemy = _spawn_enemy(ENEMY_SPAWNS[randi() % ENEMY_SPAWNS.size()])
		enemy.health_changed.connect(hud.set_enemy_health)
		hud.set_enemy_health(enemy.health, enemy.max_health)
		hud.set_objective("DEFEND DOORS  ·  ALLIES %d/%d" % [allies.size(), allies.size()])

	hud.set_player_health(player.health, player.max_health)
	hud.set_ammo(player.ammo, player.magazine_size, false)
	hud.set_score(_player_wins, _enemy_wins)
	hud.set_audio_state(sfx.sfx_enabled, sfx.ambient_enabled)
	hud.set_view_mode(player.first_person)
	hud.set_best(_best)
	hud.set_hint(HINT_IDLE)
	hud.show_message("KIRKED — CLICK TO PLAY")
	sfx.play("announce_start", 1.0)


func _spawn_enemy(spawn_pos: Vector3) -> Node:
	var e := ENEMY_SCENE.instantiate()
	e.position = spawn_pos
	e.objective_point = BREACH_POINT
	add_child(e)
	e.setup(player)
	e.set_detail_level(settings.detail_level())
	e.set_difficulty(settings.difficulty)
	e.died.connect(func() -> void: _on_enemy_killed(e))
	e.breached.connect(_on_enemy_breached)
	e.fired.connect(func() -> void: sfx.play("shot", -10.0, 0.8))
	enemies.append(e)
	return e


func _on_player_captured() -> void:
	if _running:
		hud.show_message("")


func _on_player_released() -> void:
	if _running and player.alive:
		hud.show_message("PAUSED — CLICK TO RESUME")


func _process(delta: float) -> void:
	if _running:
		_tick_clock(delta)
		if _mode == "kirk_many":
			_spawn_timer -= delta
			var max_active := mini(4, 2 + int(_kills / 3))
			if _spawn_timer <= 0.0 and enemies.size() < max_active:
				_spawn_enemy(ENEMY_SPAWNS[randi() % ENEMY_SPAWNS.size()])
				if enemy == null or not is_instance_valid(enemy):
					enemy = enemies[0]
				hud.set_enemy_health(enemies.size(), 4)
				_spawn_timer = WAVE_SPAWN_DELAY
	if Input.is_action_just_pressed("toggle_sfx"):
		sfx.toggle_sfx()
		hud.set_audio_state(sfx.sfx_enabled, sfx.ambient_enabled)
	if Input.is_action_just_pressed("toggle_ambient"):
		sfx.toggle_ambient()
		hud.set_audio_state(sfx.sfx_enabled, sfx.ambient_enabled)
	if InputMap.has_action("toggle_bodycam") and Input.is_action_just_pressed("toggle_bodycam"):
		hud.toggle_bodycam()
	if InputMap.has_action("toggle_settings") and Input.is_action_just_pressed("toggle_settings"):
		hud.toggle_settings()
	if Input.is_action_just_pressed("restart"):
		get_tree().reload_current_scene()


func _on_settings_changed(cfg: Dictionary) -> void:
	var new_mode := str(cfg.get("mode", settings.mode))
	var mode_changed: bool = (new_mode != str(settings.mode))
	var new_diff := str(cfg.get("difficulty", settings.difficulty))
	var diff_changed: bool = (new_diff != str(settings.difficulty))
	var new_gfx := str(cfg.get("graphics", settings.graphics))
	var gfx_changed: bool = (new_gfx != str(settings.graphics))
	settings.mode = new_mode
	settings.difficulty = new_diff
	settings.resolution = str(cfg.get("resolution", settings.resolution))
	settings.fps_cap = int(cfg.get("fps_cap", settings.fps_cap))
	settings.fullscreen = bool(cfg.get("fullscreen", settings.fullscreen))
	settings.graphics = new_gfx
	settings.fsr = str(cfg.get("fsr", settings.fsr))
	settings.volume = clampi(int(cfg.get("volume", settings.volume)), 0, 100)
	settings.save_settings()
	settings.apply(get_tree(), _environment, _sun)
	if mode_changed:
		get_tree().reload_current_scene()
		return
	if gfx_changed or diff_changed:
		for e in enemies:
			if is_instance_valid(e):
				if gfx_changed:
					e.set_detail_level(settings.detail_level())
				if diff_changed:
					e.set_difficulty(settings.difficulty)
	if gfx_changed:
		for ally in allies:
			if is_instance_valid(ally):
				ally.set_detail_level(settings.detail_level())


func _on_settings_opened() -> void:
	if sfx != null:
		sfx.play("ui_click", -8.0)
	if is_instance_valid(player):
		player.ui_open = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _on_settings_closed() -> void:
	if sfx != null:
		sfx.play("ui_click", -10.0)
	if is_instance_valid(player):
		player.ui_open = not _running


func _on_suppressor_changed(enabled: bool) -> void:
	if sfx != null:
		sfx.play("ui_click", -6.0, 1.15 if enabled else 0.85)
	hud.set_weapon_name("%s [SUP]" % _current_weapon_name if enabled else _current_weapon_name)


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
	var is_sup: bool = is_instance_valid(player) and bool(player.suppressed)
	sfx.play("shot", -10.0 if is_sup else -3.0, randf_range(1.25, 1.35) if is_sup else randf_range(0.96, 1.04))
	var hear_radius := 18.0 if is_sup else 45.0
	if _running:
		for e in enemies:
			if is_instance_valid(e) and e.alive:
				e.ai_hears(origin, hear_radius)


func _on_player_tagged() -> void:
	sfx.play("hit", -5.0, randf_range(0.95, 1.05))
	sfx.play("marker", -13.0)


func _on_weapon_changed(weapon_name: String) -> void:
	_current_weapon_name = weapon_name
	hud.set_weapon_name(weapon_name)


func _on_hit_confirmed(headshot: bool) -> void:
	_last_hit_headshot = headshot
	hud.show_hit(headshot)


func _on_player_dry_fired() -> void:
	sfx.play("dry_fire", -2.0, randf_range(0.95, 1.05))
	hud.show_jam()


func _on_player_hurt() -> void:
	sfx.play("hurt", -4.0)
	hud.flash_damage()


func _on_enemy_killed(dead_enemy: Node) -> void:
	if not _running:
		return
	if _mode == "kirk_many":
		_kills += 1
		if _kills > _best_kills:
			_best_kills = _kills
			_save_best(_best)
		sfx.play("down", -3.0)
		hud.show_kill_banner(_current_weapon_name, _last_hit_headshot, _kills, "CHUD #%d" % _kills)
		_last_hit_headshot = false
		enemies.erase(dead_enemy)
		hud.set_enemy_health(enemies.size(), 4)
		hud.set_objective("KIRK MANY TIMES  ·  KILLS %d  ·  BEST %d" % [_kills, _best_kills])
		_spawn_timer = maxf(_spawn_timer, KILL_RESPAWN_DELAY)
		await get_tree().create_timer(1.6).timeout
		if is_instance_valid(dead_enemy):
			dead_enemy.queue_free()
		if not is_inside_tree() or not _running:
			return
		if enemies.is_empty():
			await get_tree().create_timer(KILL_RESPAWN_DELAY).timeout
			if is_inside_tree() and _running and enemies.is_empty():
				enemy = _spawn_enemy(ENEMY_SPAWNS[randi() % ENEMY_SPAWNS.size()])
				hud.set_enemy_health(enemies.size(), 4)
		return

	_running = false
	_player_wins += 1
	hud.set_score(_player_wins, _enemy_wins)
	var new_best := _best <= 0.0 or _elapsed < _best
	if new_best:
		_best = _elapsed
		_save_best(_best)
		hud.set_best(_best)
	if is_instance_valid(player):
		player.ui_open = true
	hud.set_hint("")
	sfx.play("down", -3.0)
	hud.show_kill_banner(_current_weapon_name, _last_hit_headshot, 1, "CHUD")
	_last_hit_headshot = false
	var wait_time := maxf(1.1, sfx.cue_length("down") + 0.12)
	await get_tree().create_timer(wait_time).timeout
	if not is_inside_tree():
		return
	sfx.play("announce_win", 1.0)
	var title := "CONGRATULATIONS — YOU KIRKED HIM"
	var best_tag := "  ·  NEW BEST %0.2fs" % _elapsed if new_best else ""
	var stats := "TIME %0.2fs%s  ·  YOU %d / %d Chud" % [_elapsed, best_tag, _player_wins, _enemy_wins]
	hud.show_end_modal(title, stats)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if is_instance_valid(dead_enemy):
		dead_enemy.queue_free()


func _load_best() -> float:
	var config := ConfigFile.new()
	if config.load(BEST_PATH) != OK:
		return 0.0
	_best = float(config.get_value("best", "seconds", 0.0))
	_best_kills = int(config.get_value("best", "kills", 0))
	return _best


func _save_best(seconds: float) -> void:
	var config := ConfigFile.new()
	config.set_value("best", "seconds", seconds)
	config.set_value("best", "kills", _best_kills)
	config.save(BEST_PATH)


func _end_stats_text() -> String:
	if _mode == "kirk_many":
		return "YOU KIRKED %d  ·  BEST %d  ·  TIME %0.2fs" % [_kills, _best_kills, _elapsed]
	return "TIME %0.2fs  ·  YOU %d / %d Chud" % [_elapsed, _player_wins, _enemy_wins]


func _on_player_died() -> void:
	if not _running:
		return
	_running = false
	_enemy_wins += 1
	hud.set_score(_player_wins, _enemy_wins)
	hud.set_player_health(0, player.max_health)
	hud.show_end_modal("YOU WERE SHOT", _end_stats_text())
	hud.set_hint("")
	if is_instance_valid(player):
		player.ui_open = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	sfx.play("hurt", -1.0, 0.72)
	if _mode == "kirk_many" and _kills > 0:
		sfx.play("announce_win", 1.0)


func _on_ally_injured(by_player: bool) -> void:
	if not _running:
		return
	_running = false
	_enemy_wins += 1
	hud.set_score(_player_wins, _enemy_wins)
	hud.set_objective("ALLY INJURED — MISSION FAILED", Color("e85d4a"))
	var title := "FRIENDLY FIRE — ALLY INJURED" if by_player else "MISSION FAILED — ALLY INJURED"
	hud.show_end_modal(title, _end_stats_text())
	hud.set_hint("")
	if is_instance_valid(player):
		player.ui_open = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	sfx.play("hurt", -1.0, 0.72)


func _on_enemy_breached() -> void:
	if not _running:
		return
	_running = false
	_enemy_wins += 1
	hud.set_score(_player_wins, _enemy_wins)
	hud.set_objective("COMMUNITY CENTER BREACHED", Color("e85d4a"))
	hud.show_end_modal("MISSION FAILED — COMMUNITY CENTER BREACHED", _end_stats_text())
	hud.set_hint("")
	if is_instance_valid(player):
		player.ui_open = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	sfx.play("hurt", -1.0, 0.72)


func _build_environment() -> void:
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color("7fa8cc")
	sky_material.sky_horizon_color = Color("dce6ee")
	sky_material.ground_horizon_color = Color("cfd8de")
	sky_material.ground_bottom_color = Color("869199")
	sky_material.sun_angle_max = 0.0
	sky_material.sun_curve = 0.12

	# Cloud cover from a runtime noise texture. The ramp is what turns flat noise into
	# puffs: below the threshold the alpha is zero, so most of the sky stays pale blue.
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.54, 0.64, 1.0])
	ramp.colors = PackedColorArray([
		Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.85), Color(1, 1, 1, 0.92)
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
	sky_material.sky_cover_modulate = Color(1.0, 1.0, 1.0, 0.72)

	var sky := Sky.new()
	sky.sky_material = sky_material

	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("cbd8e4")
	environment.ambient_light_energy = 0.42
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	environment.tonemap_mode = Environment.TONE_MAPPER_ACES
	environment.tonemap_exposure = 0.92
	environment.tonemap_white = 6.0
	environment.adjustment_enabled = true
	environment.adjustment_contrast = 1.04
	environment.adjustment_saturation = 0.94
	environment.fog_enabled = true
	environment.fog_light_color = Color("cfdbe5")
	environment.fog_density = 0.0026
	environment.fog_sky_affect = 0.22
	# Vega 7 performance preset: disable heavy SSAO/glow; rely on crisp directional
	# shadows and baked low-poly contact-shadow slabs under vehicles and props.
	environment.ssao_enabled = false
	environment.glow_enabled = false

	var world_environment := WorldEnvironment.new()
	world_environment.environment = environment
	_environment = environment
	add_child(world_environment)

	var sun := DirectionalLight3D.new()
	_sun = sun
	sun.rotation_degrees = Vector3(-42.0, 38.0, 0.0)
	sun.light_color = Color("fff2d8")
	sun.light_energy = 1.3
	sun.shadow_enabled = true
	sun.shadow_blur = 2.0
	sun.shadow_bias = 0.14
	sun.shadow_normal_bias = 2.2
	sun.directional_shadow_max_distance = 65.0
	add_child(sun)

	# Cool fill from the shadow side. No shadows: it is only there to lift the dark faces.
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-20.0, -140.0, 0.0)
	fill.light_color = Color("a8c4e0")
	fill.light_energy = 0.48
	fill.shadow_enabled = false
	add_child(fill)
