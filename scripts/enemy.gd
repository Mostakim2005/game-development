extends CharacterBody3D
## The runner. A low-poly cartoon operative with grid-free steering, three-ray obstacle
## avoidance, a reaction delay before it may fire, and a decaying memory of where it last
## saw or heard the player.
##
## The reaction window is the single most important tuning value: it is what makes a
## cheap AI feel deliberate instead of unfair.
##
## The figure is fictional and deliberately generic: balaclava, goggles, vest, gloves.
## No real person, unit or insignia is referenced. Keep it that way.

signal died
signal health_changed(current: int, maximum: int)
signal fired

const LowPoly := preload("res://scripts/lowpoly.gd")
const Loot := preload("res://scripts/loot.gd")
const Paintball := preload("res://scripts/paintball.gd")

## Resting arm lean, in radians. The arms are single pivots with no elbow, so a
## large forward lean is what lifts the hands to chest height for the ready pose.
const ARM_REST_R := 1.12
const ARM_REST_L := 1.0

@export var max_health := 60
@export var move_speed := 4.6
@export var pursuit_speed := 5.3
@export var preferred_distance := 9.0
@export var engage_range := 24.0
@export var reaction_time := 0.38
@export var fire_interval := 0.55
@export var burst_shots := 4
@export var burst_interval := 0.13
@export var projectile_speed := 210.0
@export var shot_damage := 11
@export var shot_spread := 0.045
@export var turn_speed := 7.0
@export var memory_seconds := 7.5

var health := 60
var alive := true
var target: Node3D

var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 24.0)
var _materials: Array[StandardMaterial3D] = []
var _rig: Node3D
var _leg_l: Node3D
var _leg_r: Node3D
var _arm_l: Node3D
var _arm_r: Node3D
var _head: Node3D
var _gun: Node3D
var _muzzle_flash: MeshInstance3D
var _muzzle_point: Node3D
var _walk := 0.0
var _fall := 0.0
var _muzzle := 0.0
var _seen_time := 0.0
var _memory := Vector3.ZERO
var _memory_time := 0.0
var _has_memory := false
var _fire_cooldown := 0.0
var _strafe_sign := 1.0
var _strafe_timer := 1.5
var _flank_bias := 0.2
var _search_time := 0.0
const PATROL_POINTS: Array[Vector3] = [
	Vector3(-10.0, 0.0, -1.5),
	Vector3(0.0, 0.0, 1.5),
	Vector3(10.0, 0.0, -1.0),
	Vector3(-6.0, 0.0, 9.5),
	Vector3(6.5, 0.0, 6.0),
	Vector3(0.0, 0.0, -9.8),
]
const VISION_COS := 0.469  # cos(62 deg) -> ~124 deg forward visual cone

var _burst_left := 0
var _hit_flash := 0.0
var _ammo := 14
var _reload_timer := 0.0
var _panic_timer := 0.0
var _pose_pause := 0.0
var _crouching := false
var _patrol_index := 0
var _scan_time := 0.0


func _ready() -> void:
	health = max_health
	add_to_group("enemy")
	_build_figure()
	health_changed.emit(health, max_health)
	_patrol_index = randi() % PATROL_POINTS.size()


func setup(player: Node3D) -> void:
	target = player


func ai_hears(origin: Vector3) -> void:
	_memory = origin
	# A shot is a much stronger cue than a footstep, so it holds the memory longer.
	_memory_time = memory_seconds * 1.5
	_has_memory = true
	_search_time = 0.0


func _physics_process(delta: float) -> void:
	if not alive:
		# The body is frozen on death: its collider is disabled, so simulating gravity
		# would drop the corpse through the floor.
		velocity = Vector3.ZERO
		_tick_flash(delta)
		_animate(delta)
		return

	if not is_on_floor():
		velocity.y -= _gravity * delta

	if target == null or not is_instance_valid(target):
		velocity.x = 0.0
		velocity.z = 0.0
		move_and_slide()
		_tick_flash(delta)
		_animate(delta)
		return

	_fire_cooldown = maxf(0.0, _fire_cooldown - delta)
	_panic_timer = maxf(0.0, _panic_timer - delta)
	_pose_pause = maxf(0.0, _pose_pause - delta)
	if _reload_timer > 0.0:
		_reload_timer = maxf(0.0, _reload_timer - delta)
		if _reload_timer <= 0.0:
			_ammo = 14
	_tick_flash(delta)
	_perceive(delta)
	_move(delta)
	_try_fire()
	_animate(delta)


func _perceive(delta: float) -> void:
	if _can_see_player():
		_seen_time += delta
		_memory = target.global_position
		_memory_time = memory_seconds
		_has_memory = true
	else:
		_seen_time = 0.0
		_memory_time = maxf(0.0, _memory_time - delta)
		if _memory_time == 0.0:
			_has_memory = false


func _move(delta: float) -> void:
	var flat := target.global_position - global_position
	flat.y = 0.0
	var distance := flat.length()
	var visible := _can_see_player()

	var desired := Vector3.ZERO
	if _pose_pause > 0.0 and _panic_timer <= 0.0 and _reload_timer <= 0.0:
		# Amateur "tacticool" crouch-pause in the open before resuming.
		_crouching = true
		desired = Vector3.ZERO
	elif _reload_timer > 0.0 and distance > 0.2:
		# Fumbling a reload: awkwardly crouch and back away from the player.
		_crouching = true
		var away := -flat / distance
		desired = away + Vector3(-away.z, 0.0, away.x) * _strafe_sign * 0.5
	elif visible and distance > 0.2:
		var forward := flat / distance
		var side := Vector3(-forward.z, 0.0, forward.x) * _strafe_sign
		_crouching = _panic_timer <= 0.0 and distance > 8.0 and distance < 16.0 and randf() < 0.015

		if _panic_timer > 0.0:
			# Panicked after being hit: scramble sideways aggressively.
			desired = -forward * 0.4 + side * 1.35
		elif distance > preferred_distance + 2.0:
			desired = forward + side * 0.3
		elif distance < preferred_distance - 3.0:
			desired = -forward + side * 0.4
		elif health < max_health * 0.5:
			desired = -forward * 0.6 + side
		else:
			# Amateur over-peek: occasionally commits too wide into the open lane.
			desired = forward * 0.14 + side * 1.15

		desired += side * _flank_bias
	else:
		_crouching = false
		desired = _search_step(delta)

	_strafe_timer -= delta
	if _strafe_timer <= 0.0:
		_strafe_sign = -_strafe_sign
		_strafe_timer = randf_range(1.1, 2.5)
		_flank_bias = randf_range(-0.32, 0.32)
		if visible and _panic_timer <= 0.0 and _reload_timer <= 0.0 and randf() < 0.25:
			_pose_pause = 0.55

	var speed := (move_speed * 0.68 if _crouching else move_speed) if visible else pursuit_speed
	if desired.length_squared() > 0.0001:
		var steered := _steer(desired.normalized())
		var planar := steered * speed
		var weight := 1.0 - exp(-9.0 * delta)
		velocity.x = lerpf(velocity.x, planar.x, weight)
		velocity.z = lerpf(velocity.z, planar.z, weight)
	else:
		velocity.x = lerpf(velocity.x, 0.0, 1.0 - exp(-9.0 * delta))
		velocity.z = lerpf(velocity.z, 0.0, 1.0 - exp(-9.0 * delta))
	move_and_slide()

	# Face the player when visible, otherwise face memory or patrol direction with visual scanning.
	_scan_time += delta
	var face_point := target.global_position if visible else (_memory if _has_memory else PATROL_POINTS[_patrol_index])
	var to_face := face_point - global_position
	to_face.y = 0.0
	if to_face.length_squared() > 0.01:
		var scan_offset := 0.0 if visible else sin(_scan_time * 1.35) * 0.48
		var wanted := atan2(-to_face.x, -to_face.z) + scan_offset
		rotation.y = lerp_angle(rotation.y, wanted, clampf(turn_speed * delta, 0.0, 1.0))


## Walks to the last known position if alerted; otherwise patrols the parking lot visually scanning.
func _search_step(delta: float) -> Vector3:
	if _has_memory:
		var to_memory := _memory - global_position
		to_memory.y = 0.0
		if to_memory.length() > 1.2:
			return to_memory.normalized()
		_search_time += delta
		return Vector3(-sin(_search_time * 1.4), 0.0, -cos(_search_time * 1.4))

	var wp: Vector3 = PATROL_POINTS[_patrol_index]
	var to_wp := wp - global_position
	to_wp.y = 0.0
	if to_wp.length() < 1.8:
		_patrol_index = (_patrol_index + 1 + (randi() % 2)) % PATROL_POINTS.size()
		wp = PATROL_POINTS[_patrol_index]
		to_wp = wp - global_position
		to_wp.y = 0.0
	return to_wp.normalized() if to_wp.length_squared() > 0.01 else Vector3.ZERO


func _steer(desired: Vector3) -> Vector3:
	if not _blocked(desired):
		return desired
	for angle in [0.6, -0.6, 1.2, -1.2, 1.9, -1.9]:
		var candidate := desired.rotated(Vector3.UP, angle)
		if not _blocked(candidate):
			return candidate
	return -desired


func _blocked(direction: Vector3, distance := 1.7) -> bool:
	var from := global_position + Vector3.UP * 1.0
	var query := PhysicsRayQueryParameters3D.create(from, from + direction * distance, 1)
	query.exclude = [get_rid()]
	return not get_world_3d().direct_space_state.intersect_ray(query).is_empty()


func _can_see_player() -> bool:
	if target == null or not is_instance_valid(target):
		return false
	var eyes := global_position + Vector3.UP * (1.15 if _crouching else 1.55)
	var aim_h: float = float(target.call("get_aim_target_height")) if target.has_method("get_aim_target_height") else 1.2
	var chest: Vector3 = target.global_position + Vector3.UP * aim_h
	var distance := eyes.distance_to(chest)
	if distance > engage_range:
		return false
	# True visual FOV cone: enemy must actually be facing toward the player to spot them.
	var to_player_flat := chest - eyes
	to_player_flat.y = 0.0
	if to_player_flat.length_squared() > 0.01:
		var fwd := -global_transform.basis.z
		fwd.y = 0.0
		if fwd.length_squared() > 0.01 and fwd.normalized().dot(to_player_flat.normalized()) < VISION_COS:
			return false
	var query := PhysicsRayQueryParameters3D.create(eyes, chest, 3)
	query.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return not hit.is_empty() and hit.collider == target


func _try_fire() -> void:
	if _fire_cooldown > 0.0 or _reload_timer > 0.0 or not _can_see_player():
		return
	if _ammo <= 0:
		_reload_timer = 2.4
		_burst_left = 0
		return

	# Reaction scales with range: a runner in your face reacts faster than one across
	# the field. That single curve is most of what makes the AI feel fair.
	var flat := target.global_position - global_position
	flat.y = 0.0
	var needed := reaction_time * clampf(flat.length() / 12.0, 0.6, 1.4)
	if _seen_time < needed:
		return

	if _burst_left <= 0:
		_burst_left = randi_range(3, burst_shots + 1)
	_fire_ball()
	_ammo -= 1
	_burst_left -= 1
	if _ammo <= 0:
		_reload_timer = 2.4
		_burst_left = 0
		return

	if _burst_left > 0:
		_fire_cooldown = burst_interval
	else:
		# Between bursts: change the angle instead of trading shots from a standstill.
		_fire_cooldown = randf_range(0.55, 1.15)
		_strafe_timer = minf(_strafe_timer, randf_range(0.35, 0.8))
		if randf() < 0.5:
			_strafe_sign = -_strafe_sign


func _fire_ball() -> void:
	var origin := _muzzle_point.global_position
	var direction := (_lead_target(origin) - origin).normalized()
	var spread := shot_spread * (2.4 if _panic_timer > 0.0 else 1.0)
	direction = _spread_direction(direction, spread)

	var ball: Node3D = Paintball.new()
	ball.set("is_bullet", true)
	ball.set("base_damage", shot_damage)
	ball.set("color", Color("ffb85c"))
	ball.set("falloff_start", 12.0)
	ball.set("falloff_end", 48.0)
	ball.set("minimum_damage_scale", 0.7)
	ball.set("gravity", 3.0)
	get_parent().add_child(ball)
	ball.global_position = origin
	ball.call("launch", direction * projectile_speed, get_rid())

	_muzzle = 1.0
	fired.emit()


func _lead_target(origin: Vector3) -> Vector3:
	var aim_h: float = float(target.call("get_aim_target_height")) if target.has_method("get_aim_target_height") else 1.15
	var aim: Vector3 = target.global_position + Vector3.UP * aim_h
	if target is CharacterBody3D:
		var travel := origin.distance_to(aim) / maxf(1.0, projectile_speed)
		var drift: Vector3 = (target as CharacterBody3D).velocity
		aim += Vector3(drift.x, 0.0, drift.z) * travel * 0.75
	return aim


func _spread_direction(direction: Vector3, spread: float) -> Vector3:
	if spread <= 0.0:
		return direction
	var basis := Basis.looking_at(direction, Vector3.UP)
	return (basis * Vector3(
		randf_range(-spread, spread),
		randf_range(-spread, spread),
		-1.0
	)).normalized()


## Paintballs ask for this to work out whether the hit was a head hit.
func hit_multiplier_at(at: Vector3) -> float:
	return 2.0 if at.y - global_position.y > 1.5 else 1.0


func take_damage(amount: int, _at: Vector3 = Vector3.ZERO) -> void:
	if not alive:
		return
	health = maxi(0, health - amount)
	_hit_flash = 1.0
	_panic_timer = 1.4
	_pose_pause = 0.0
	_strafe_sign = -_strafe_sign
	health_changed.emit(health, max_health)
	if health == 0:
		alive = false
		velocity = Vector3.ZERO
		($Body as CollisionShape3D).set_deferred("disabled", true)
		died.emit()
		_drop_loot()


## Two pickups pop out of the operative: a weapon and a medkit. They land beside the
## corpse and are collected by walking into them (see scripts/loot.gd).
func _drop_loot() -> void:
	for drop in [["weapon", Vector3(-0.95, 0.0, -0.55)], ["medkit", Vector3(0.95, 0.0, -0.55)]]:
		var loot: Area3D = Loot.new()
		loot.set("kind", drop[0])
		loot.position = global_position + drop[1]
		get_parent().add_child(loot)


func _tick_flash(delta: float) -> void:
	if _hit_flash > 0.0:
		_hit_flash = maxf(0.0, _hit_flash - delta * 5.0)
	for material in _materials:
		material.emission_enabled = _hit_flash > 0.0
		# Hot yellow-white, not red: a red flash on a red vest is invisible.
		material.emission = Color(1.0, 0.82, 0.42) * _hit_flash
		material.emission_energy_multiplier = 2.2 * _hit_flash

	if _muzzle_flash != null:
		_muzzle = maxf(0.0, _muzzle - delta * 14.0)
		_muzzle_flash.visible = _muzzle > 0.0
		_muzzle_flash.scale = Vector3.ONE * (0.55 + _muzzle * 0.9)


## The figure has no skeleton: the limbs are pivots on a rig.
func _animate(delta: float) -> void:
	if _rig == null:
		return
	if not alive:
		# Falls backward about the feet, then lifts a little so it lies on the
		# floor instead of sinking through it. Limbs relax out of the aim pose.
		_fall = minf(1.0, _fall + delta * 2.6)
		_rig.rotation.x = _fall * 1.5
		_rig.position.y = _fall * 0.24
		var limp := 1.0 - exp(-5.0 * delta)
		_arm_l.rotation.x = lerpf(_arm_l.rotation.x, -0.15, limp)
		_arm_r.rotation.x = lerpf(_arm_r.rotation.x, -0.1, limp)
		_leg_l.rotation.x = lerpf(_leg_l.rotation.x, 0.0, limp)
		_leg_r.rotation.x = lerpf(_leg_r.rotation.x, 0.0, limp)
		return

	var speed := Vector2(velocity.x, velocity.z).length()
	var settle := 1.0 - exp(-9.0 * delta)
	var crouch_drop := -0.34 if _crouching else 0.0
	if speed > 0.25:
		_walk += delta * speed * 3.2
		var swing := sin(_walk) * 0.58
		_leg_l.rotation.x = swing
		_leg_r.rotation.x = -swing
		_arm_l.rotation.x = ARM_REST_L - swing * 0.2
		_arm_r.rotation.x = ARM_REST_R + swing * 0.1
		_rig.position.y = lerpf(_rig.position.y, crouch_drop + absf(cos(_walk)) * 0.035, settle)
		_head.rotation.y = sin(_walk * 0.5) * 0.12
	else:
		_leg_l.rotation.x = lerpf(_leg_l.rotation.x, 0.0, settle)
		_leg_r.rotation.x = lerpf(_leg_r.rotation.x, 0.0, settle)
		_arm_l.rotation.x = lerpf(_arm_l.rotation.x, ARM_REST_L, settle)
		_arm_r.rotation.x = lerpf(_arm_r.rotation.x, ARM_REST_R, settle)
		_rig.position.y = lerpf(_rig.position.y, crouch_drop, settle)
		_head.rotation.y = lerpf(_head.rotation.y, 0.0, settle)


# --- figure ----------------------------------------------------------------

## Refined realistic-ish low-poly human "wannabe tactical larper":
## Uses tapered low-poly cylinders and spheres for natural human proportions (less boxy)
## while staying flat-shaded low-poly: cap dome + brim, sunglasses, nose, beard, collar,
## rolled hoodie sleeves, plate carrier with straps/radio, cargo pants with kneepads, AK rifle.
func _build_figure() -> void:
	_rig = Node3D.new()
	_rig.name = "Rig"
	add_child(_rig)

	var pants := _material(Color("8a7e64"))
	var shirt := _material(Color("4c5359"))
	var vest := _material(Color("9d8a68"))
	var pouch := _material(Color("6d614a"))
	var dark := _material(Color("24282c"))
	var boot := _material(Color("1e2124"))
	var glove := _material(Color("2e3236"))
	var skin := _material(Color("cfa07a"))
	var beard := _material(Color("473629"))
	var cap := _material(Color("4b5442"))
	var shades := _material(Color("161a1e"))
	var steel := _material(Color("454b50"))
	var wood := _material(Color("6d462a"))

	# Legs: anatomically tapered thighs & calves, kneepads, shaped boots.
	_leg_l = _pivot(_rig, Vector3(-0.14, 0.86, 0.0))
	_leg_r = _pivot(_rig, Vector3(0.14, 0.86, 0.0))
	for leg in [_leg_l, _leg_r]:
		_tcylinder(leg, 0.115, 0.088, 0.36, pants, Vector3(0.0, -0.18, 0.0))
		_tcylinder(leg, 0.090, 0.068, 0.34, pants, Vector3(0.0, -0.52, 0.0))
		_part(leg, Vector3(0.13, 0.13, 0.06), dark, Vector3(0.0, -0.36, -0.10))
		_part(leg, Vector3(0.18, 0.12, 0.28), boot, Vector3(0.0, -0.77, -0.04))

	# Pelvis, duty belt, and pouches.
	_part(_rig, Vector3(0.46, 0.20, 0.28), pants, Vector3(0.0, 0.90, 0.0))
	_part(_rig, Vector3(0.50, 0.075, 0.31), dark, Vector3(0.0, 1.00, 0.0))

	# Torso: anatomical chest/waist + oversized tan plate carrier + shoulder straps + radio.
	_part(_rig, Vector3(0.48, 0.48, 0.26), shirt, Vector3(0.0, 1.24, 0.0))
	_part(_rig, Vector3(0.46, 0.36, 0.32), vest, Vector3(0.0, 1.23, 0.0))
	for sx in [-0.15, 0.15]:
		_part(_rig, Vector3(0.07, 0.12, 0.28), vest, Vector3(sx, 1.44, 0.0))
	for x in [-0.14, 0.0, 0.14]:
		_part(_rig, Vector3(0.10, 0.15, 0.07), pouch, Vector3(x, 1.14, -0.18))
	_part(_rig, Vector3(0.28, 0.32, 0.13), pouch, Vector3(0.0, 1.25, 0.21))
	# Radio + antenna on left shoulder strap.
	_part(_rig, Vector3(0.06, 0.13, 0.05), dark, Vector3(-0.18, 1.32, -0.16))
	_cylinder(_rig, 0.008, 0.24, dark, Vector3(-0.19, 1.48, -0.16))

	# Rounded shoulders + cylindrical rolled-sleeve upper arms + tapered forearms + gloves.
	_sphere(_rig, 0.11, shirt, Vector3(-0.31, 1.41, 0.0))
	_sphere(_rig, 0.11, shirt, Vector3(0.31, 1.41, 0.0))
	_arm_l = _pivot(_rig, Vector3(-0.31, 1.40, 0.0))
	_arm_r = _pivot(_rig, Vector3(0.31, 1.40, 0.0))
	_arm_l.rotation.z = 0.24
	_arm_r.rotation.z = -0.14
	_arm_l.rotation.x = ARM_REST_L
	_arm_r.rotation.x = ARM_REST_R
	for arm in [_arm_l, _arm_r]:
		_tcylinder(arm, 0.082, 0.066, 0.34, shirt, Vector3(0.0, -0.18, 0.0))
		_tcylinder(arm, 0.064, 0.048, 0.28, skin, Vector3(0.0, -0.48, 0.0))
		_sphere(arm, 0.064, glove, Vector3(0.0, -0.66, 0.0), Vector3(0.95, 1.15, 0.95))

	# Realistic low-poly head: cylindrical neck, rounded skull, nose, beard, shades, curved cap.
	_head = _pivot(_rig, Vector3(0.0, 1.48, 0.0))
	_cylinder(_head, 0.065, 0.10, skin, Vector3(0.0, 0.04, 0.0))
	_sphere(_head, 0.135, skin, Vector3(0.0, 0.18, 0.0), Vector3(0.92, 1.08, 0.96))
	_part(_head, Vector3(0.04, 0.05, 0.05), skin, Vector3(0.0, 0.17, -0.13))
	_sphere(_head, 0.115, beard, Vector3(0.0, 0.11, -0.045), Vector3(0.96, 0.72, 0.85))
	_part(_head, Vector3(0.21, 0.058, 0.06), shades, Vector3(0.0, 0.20, -0.11))
	_sphere(_head, 0.142, cap, Vector3(0.0, 0.25, 0.01), Vector3(0.96, 0.68, 1.02))
	_part(_head, Vector3(0.19, 0.024, 0.13), cap, Vector3(0.0, 0.245, -0.15), Vector3(0.08, 0.0, 0.0))

	# AK-style rifle in right hand.
	_gun = _pivot(_arm_r, Vector3(0.0, -0.64, 0.0))
	_gun.rotation.x = -ARM_REST_R
	_gun.rotation.z = 0.14
	_gun.position += Vector3(-0.08, 0.05, 0.0)
	_gun.scale = Vector3.ONE * 1.10
	_part(_gun, Vector3(0.072, 0.095, 0.34), dark, Vector3(0.0, 0.04, -0.14))
	_part(_gun, Vector3(0.064, 0.038, 0.28), steel, Vector3(0.0, 0.095, -0.14))
	_part(_gun, Vector3(0.055, 0.10, 0.25), wood, Vector3(0.0, 0.015, 0.15), Vector3(-0.08, 0.0, 0.0))
	_part(_gun, Vector3(0.068, 0.074, 0.22), wood, Vector3(0.0, 0.045, -0.41))
	_cylinder(_gun, 0.015, 0.34, steel, Vector3(0.0, 0.055, -0.56), Vector3(PI * 0.5, 0.0, 0.0))
	_part(_gun, Vector3(0.046, 0.14, 0.082), wood, Vector3(0.0, -0.07, -0.22), Vector3(-0.18, 0.0, 0.0))
	_part(_gun, Vector3(0.044, 0.12, 0.080), wood, Vector3(0.0, -0.18, -0.255), Vector3(-0.34, 0.0, 0.0))

	_muzzle_flash = _cylinder(
		_gun, 0.06, 0.09, _emit_material(), Vector3(0.0, 0.055, -0.78), Vector3(PI * 0.5, 0.0, 0.0)
	)
	_muzzle_flash.visible = false
	_muzzle_flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	_muzzle_point = Node3D.new()
	_muzzle_point.name = "Muzzle"
	_muzzle_point.position = Vector3(0.0, 0.055, -0.76)
	_gun.add_child(_muzzle_point)


func _material(color: Color) -> StandardMaterial3D:
	var material: StandardMaterial3D = LowPoly.paint(color).duplicate()
	material.emission_enabled = false
	_materials.append(material)
	return material


func _visor_material() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("16383c")
	material.emission_enabled = true
	material.emission = Color("4fe3d2")
	material.emission_energy_multiplier = 1.6
	material.roughness = 0.24
	return material


func _emit_material() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("ffd79a")
	material.emission_enabled = true
	material.emission = Color("ff9f2a")
	material.emission_energy_multiplier = 1.7
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return material


func _pivot(parent: Node3D, at: Vector3) -> Node3D:
	var node := Node3D.new()
	node.position = at
	parent.add_child(node)
	return node


func _part(
	parent: Node3D,
	size: Vector3,
	material: StandardMaterial3D,
	at: Vector3,
	rotation := Vector3.ZERO
) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = LowPoly.box(size)
	instance.material_override = material
	instance.position = at
	instance.rotation = rotation
	parent.add_child(instance)
	return instance


func _cylinder(
	parent: Node3D,
	radius: float,
	height: float,
	material: StandardMaterial3D,
	at: Vector3,
	rotation := Vector3.ZERO
) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = LowPoly.cylinder(radius, height, 8)
	instance.material_override = material
	instance.position = at
	instance.rotation = rotation
	parent.add_child(instance)
	return instance


func _tcylinder(
	parent: Node3D,
	r_top: float,
	r_bot: float,
	height: float,
	material: StandardMaterial3D,
	at: Vector3,
	rotation := Vector3.ZERO
) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = LowPoly.tapered_cylinder(r_top, r_bot, height, 8)
	instance.material_override = material
	instance.position = at
	instance.rotation = rotation
	parent.add_child(instance)
	return instance


func _sphere(
	parent: Node3D,
	radius: float,
	material: StandardMaterial3D,
	at: Vector3,
	scale := Vector3.ONE
) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = LowPoly.sphere(radius, 8, 4)
	instance.material_override = material
	instance.position = at
	instance.scale = scale
	parent.add_child(instance)
	return instance
