extends SceneTree
## Headless smoke test: boots the real main scene, steps physics, asserts behaviour.
##
## Run with:  godot --headless --path . --script res://tests/smoke_test.gd

const MAIN_SCENE := "res://scenes/main.tscn"

var _main: Node
var _frames := 0
var _enemy_start := Vector3.ZERO
var _enemy_health_before_shot := 0
var _ammo_before_shot := 0
var _hurt_events := 0
var _tag_events := 0
var _health_before_pickup := 0
var _failures: Array[String] = []


func _initialize() -> void:
	_register_input_actions()
	var packed: PackedScene = load(MAIN_SCENE)
	if packed == null:
		_fail("main scene failed to load")
		quit(1)
		return
	_main = packed.instantiate()
	root.add_child(_main)


func _process(_delta: float) -> bool:
	_frames += 1

	if _frames == 3:
		_main.player.hurt.connect(func() -> void: _hurt_events += 1)
		_main.player.tagged.connect(func() -> void: _tag_events += 1)
		_check("player exists", _main.player != null)
		_check("enemy exists", _main.enemy != null)
		_check("player has a camera", _main.player.camera != null)
		_check("weapon starts loaded", _main.player.ammo == _main.player.magazine_size)
		_check(
			"all sound cues loaded",
			_main.sfx != null and _main.sfx.cue_count() >= 11
		)
		var cars: Array = get_nodes_in_group("destructible_car")
		_check("destructible cars spawned", cars.size() >= 10)
		if cars.size() > 0:
			var car: Node = cars[0]
			var glass_before: int = car._glass_parts.size()
			var tire_before: int = car._tire_parts.size()
			if glass_before > 0:
				car._glass_parts[0].take_damage(30, Vector3.ZERO)
			if tire_before > 0:
				car._tire_parts[0].take_damage(30, Vector3.ZERO)
			_check("car glass shatters on damage", car._glass_parts.size() == glass_before - 1)
			_check("car tire pops on damage", car._tire_parts.size() == tire_before - 1)
		_main.player.set_first_person(false)
		_check("third-person toggle works", not _main.player.first_person)
		_main.player.set_first_person(true)
		_check("first-person toggle works", _main.player.first_person)
		_main.player.set_stance(_main.player.Stance.CROUCH)
		_check("crouch stance lowers capsule", (_main.player.body_shape.shape as CapsuleShape3D).height < 1.5)
		_main.player.set_stance(_main.player.Stance.PRONE)
		_check("prone stance lowers capsule further", (_main.player.body_shape.shape as CapsuleShape3D).height < 0.8)
		_main.player.set_stance(_main.player.Stance.STAND)
		_main.player.set_weapon_variant(1)
		_check("AK-47 variant updates damage", _main.player.shot_damage == 25)
		_main.player.set_weapon_variant(2)
		_check("AK-74M variant updates fire rate", _main.player.fire_interval < 0.095)
		_main.player.set_weapon_variant(0)
		if _main.enemy != null:
			_enemy_start = _main.enemy.global_position

	if _frames == 40:
		_check("player is standing on the floor", _main.player.is_on_floor())
		_check("player health is full", _main.player.health == _main.player.max_health)
		_check("enemy is alive", _main.enemy.alive)

	if _frames == 220:
		var moved: float = _main.enemy.global_position.distance_to(_enemy_start)
		_check("enemy pathfind toward the player (moved %.2f m)" % moved, moved > 0.5)
		_check("enemy kept its feet on the ground", absf(_main.enemy.global_position.y) < 2.0)

		var before: int = _main.player.health
		_main.player.take_damage(25)
		_check("player damage applies", _main.player.health == before - 25)

		# Park the runner directly ahead of the player, on open ground, for a clean shot.
		# Freeze its physics so the projectile test is deterministic.
		_main.enemy.global_position = _main.player.global_position + Vector3(0.0, 0.0, -6.0)
		_main.enemy.set_physics_process(false)
		_main.player.shot_spread = 0.0
		_main.player._bloom = 0.0

	if _frames == 228:
		var aim: Vector3 = (_main.enemy.global_position + Vector3.UP * 1.2) - _main.player.camera.global_position
		_main.player.rotation.y = atan2(-aim.x, -aim.z)
		_main.player.head.rotation.x = asin(clampf(aim.normalized().y, -1.0, 1.0))

	if _frames == 232:
		_enemy_health_before_shot = _main.enemy.health
		_ammo_before_shot = _main.player.ammo
		_main.player._shoot()

	if _frames == 244:
		_check(
			"paintball damages the enemy (%d -> %d)" % [_enemy_health_before_shot, _main.enemy.health],
			_main.enemy.health < _enemy_health_before_shot
		)
		_check(
			"firing spends one paintball (%d -> %d)" % [_ammo_before_shot, _main.player.ammo],
			_main.player.ammo == _ammo_before_shot - 1
		)
		_check("damage emitted the hurt cue", _hurt_events > 0)
		_check("hit emitted the tag cue", _tag_events > 0)

	if _frames == 248:
		_main.enemy.take_damage(_main.enemy.max_health)
		_check("enemy dies at zero health", not _main.enemy.alive)

	if _frames == 254:
		var loots: Array = get_nodes_in_group("loot")
		_check("death dropped two loot pickups", loots.size() == 2)
		_main.player.take_damage(30)
		_health_before_pickup = _main.player.health
		if loots.size() >= 2:
			_main.player.global_position = (loots[1] as Node3D).global_position + Vector3.UP * 0.2

	if _frames == 268:
		_check(
			"loot heals on pickup (%d -> %d)" % [_health_before_pickup, _main.player.health],
			_main.player.health > _health_before_pickup
		)
		_main.player.ammo = 0
		_main.player._fire_cooldown = 0.0
		_main.player._shoot()
		_check("empty mag jams without auto-reload", _main.player.jammed and not _main.player.reloading)
		_main.player._start_reload()
		_main.player._reload_left = 0.01

	if _frames == 274:
		_check(
			"reload refills the magazine (%d / %d)" % [_main.player.ammo, _main.player.magazine_size],
			_main.player.ammo == _main.player.magazine_size
		)

	if _frames == 280:
		_report()
	return false


func _check(label: String, passed: bool) -> void:
	if passed:
		print("  PASS  ", label)
	else:
		_fail(label)


func _fail(label: String) -> void:
	_failures.append(label)
	print("  FAIL  ", label)


func _report() -> void:
	if _main != null:
		if _main.sfx != null:
			_main.sfx.stop_all()
		_main.free()
	if _failures.is_empty():
		print("SMOKE TEST: PASS")
		quit(0)
	else:
		print("SMOKE TEST: FAIL (%d checks)" % _failures.size())
		quit(1)


func _register_input_actions() -> void:
	# Autoloads do not run under --script, so replay the bindings the game needs.
	for action in [
		"move_forward", "move_back", "move_left", "move_right",
		"jump", "crouch", "prone", "fire", "aim", "reload", "restart",
		"toggle_view", "toggle_sfx", "toggle_ambient", "toggle_bodycam",
		"weapon_1", "weapon_2", "weapon_3"
	]:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
