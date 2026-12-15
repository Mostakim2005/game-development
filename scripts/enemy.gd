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

## Resting arm lean, in radians. The arms are single pivots with no elbow, so a
## large forward lean is what lifts the hands to chest height for the ready pose.
const ARM_REST_R := 1.12
const ARM_REST_L := 1.0

@export var max_health := 60
@export var move_speed := 4.6
@export var preferred_distance := 9.0
@export var engage_range := 24.0
@export var reaction_time := 0.34
@export var fire_interval := 0.6
@export var shot_damage := 7
@export var shot_spread := 0.045
@export var turn_speed := 7.0
@export var memory_seconds := 6.0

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
var _hit_flash := 0.0


func _ready() -> void:
	health = max_health
	add_to_group("enemy")
	_build_figure()
	health_changed.emit(health, max_health)


func setup(player: Node3D) -> void:
	target = player


func ai_hears(origin: Vector3) -> void:
	_memory = origin
	_memory_time = memory_seconds
	_has_memory = true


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

	var desired := Vector3.ZERO
	if distance > 0.2:
		var forward := flat / distance
		var side := Vector3(-forward.z, 0.0, forward.x) * _strafe_sign

		if distance > preferred_distance + 1.5:
			desired = forward * 1.0
		elif distance < preferred_distance - 2.5:
			desired = forward * -0.9
		else:
			desired = forward * 0.15 + side * 0.85

		_strafe_timer -= delta
		if _strafe_timer <= 0.0:
			_strafe_sign = -_strafe_sign
			_strafe_timer = randf_range(1.4, 2.8)

	if not _can_see_player() and _has_memory:
		desired = _memory - global_position
		desired.y = 0.0
		if desired.length_squared() > 0.01:
			desired = desired.normalized()

	if desired.length_squared() > 0.0:
		desired = _steer(desired.normalized())

	var planar := desired * move_speed
	var weight := 1.0 - exp(-9.0 * delta)
	velocity.x = lerpf(velocity.x, planar.x, weight)
	velocity.z = lerpf(velocity.z, planar.z, weight)
	move_and_slide()

	if flat.length_squared() > 0.01:
		var wanted := atan2(-flat.x, -flat.z)
		rotation.y = lerp_angle(rotation.y, wanted, clampf(turn_speed * delta, 0.0, 1.0))


func _steer(desired: Vector3) -> Vector3:
	if not _blocked(desired):
		return desired
	for angle in [0.9, -0.9, 1.8, -1.8]:
		var candidate := desired.rotated(Vector3.UP, angle)
		if not _blocked(candidate):
			return candidate
	return -desired


func _blocked(direction: Vector3, distance := 2.0) -> bool:
	var from := global_position + Vector3.UP * 1.0
	var query := PhysicsRayQueryParameters3D.create(from, from + direction * distance, 1)
	query.exclude = [get_rid()]
	return not get_world_3d().direct_space_state.intersect_ray(query).is_empty()


func _can_see_player() -> bool:
	if target == null or not is_instance_valid(target):
		return false
	var eyes := global_position + Vector3.UP * 1.55
	var chest: Vector3 = target.global_position + Vector3.UP * 1.2
	var distance := eyes.distance_to(chest)
	if distance > engage_range:
		return false
	var query := PhysicsRayQueryParameters3D.create(eyes, chest, 3)
	query.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return not hit.is_empty() and hit.collider == target


func _try_fire() -> void:
	if _fire_cooldown > 0.0 or _seen_time < reaction_time:
		return
	if not _can_see_player():
		return
	_fire_cooldown = fire_interval
	_muzzle = 1.0

	var eyes := global_position + Vector3.UP * 1.55
	var aim: Vector3 = (target.global_position + Vector3.UP * 1.2) - eyes
	var direction := aim.normalized()
	direction = (direction + Vector3(
		randf_range(-shot_spread, shot_spread),
		randf_range(-shot_spread, shot_spread),
		0.0
	)).normalized()

	var query := PhysicsRayQueryParameters3D.create(eyes, eyes + direction * engage_range, 3)
	query.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return
	var collider: Object = hit.collider
	if collider != null and collider.has_method("take_damage"):
		collider.take_damage(shot_damage, hit.position)
	fired.emit()


func take_damage(amount: int, _at: Vector3 = Vector3.ZERO) -> void:
	if not alive:
		return
	health = maxi(0, health - amount)
	_hit_flash = 1.0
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
	if speed > 0.25:
		_walk += delta * speed * 3.2
		var swing := sin(_walk) * 0.58
		_leg_l.rotation.x = swing
		_leg_r.rotation.x = -swing
		_arm_l.rotation.x = ARM_REST_L - swing * 0.2
		_arm_r.rotation.x = ARM_REST_R + swing * 0.1
		_rig.position.y = absf(cos(_walk)) * 0.035
		_head.rotation.y = sin(_walk * 0.5) * 0.12
	else:
		_leg_l.rotation.x = lerpf(_leg_l.rotation.x, 0.0, settle)
		_leg_r.rotation.x = lerpf(_leg_r.rotation.x, 0.0, settle)
		_arm_l.rotation.x = lerpf(_arm_l.rotation.x, ARM_REST_L, settle)
		_arm_r.rotation.x = lerpf(_arm_r.rotation.x, ARM_REST_R, settle)
		_rig.position.y = lerpf(_rig.position.y, 0.0, settle)
		_head.rotation.y = lerpf(_head.rotation.y, 0.0, settle)


# --- figure ----------------------------------------------------------------

func _build_figure() -> void:
	_rig = Node3D.new()
	_rig.name = "Rig"
	add_child(_rig)

	var cloth := _material(Color("4a545c"))
	var vest := _material(Color("6b7a58"))
	var pouch := _material(Color("58654a"))
	var dark := _material(Color("2a3036"))
	var boot := _material(Color("202428"))
	var glove := _material(Color("333a40"))
	var helmet := _material(Color("5a6650"))
	var accent := _material(Color("ef9a33"))
	var steel := _material(Color("a3abae"))
	var visor := _visor_material()

	# Legs pivot at the hip. Boots reach the ground at y = 0.
	_leg_l = _pivot(_rig, Vector3(-0.18, 0.86, 0.0))
	_leg_r = _pivot(_rig, Vector3(0.18, 0.86, 0.0))
	for leg in [_leg_l, _leg_r]:
		_part(leg, Vector3(0.26, 0.68, 0.3), cloth, Vector3(0.0, -0.36, 0.0))
		_part(leg, Vector3(0.2, 0.16, 0.06), dark, Vector3(0.0, -0.38, -0.17))
		_part(leg, Vector3(0.3, 0.16, 0.42), boot, Vector3(0.0, -0.78, -0.04))

	# Hips and belt.
	_part(_rig, Vector3(0.6, 0.2, 0.36), cloth, Vector3(0.0, 0.9, 0.0))
	_part(_rig, Vector3(0.66, 0.08, 0.4), dark, Vector3(0.0, 1.0, 0.0))

	# Torso: body, vest, pouches, backpack. -Z is the figure's front.
	_part(_rig, Vector3(0.64, 0.52, 0.38), cloth, Vector3(0.0, 1.24, 0.0))
	_part(_rig, Vector3(0.7, 0.4, 0.44), vest, Vector3(0.0, 1.24, 0.0))
	for x in [-0.2, 0.0, 0.2]:
		_part(_rig, Vector3(0.14, 0.16, 0.07), pouch, Vector3(x, 1.14, -0.235))
	_part(_rig, Vector3(0.42, 0.44, 0.2), vest, Vector3(0.0, 1.28, 0.28))
	_part(_rig, Vector3(0.08, 0.3, 0.02), accent, Vector3(-0.28, 1.26, -0.225))
	_part(_rig, Vector3(0.08, 0.3, 0.02), accent, Vector3(0.28, 1.26, -0.225))

	# Radio on the left shoulder, with a small status light.
	_part(_rig, Vector3(0.07, 0.16, 0.06), dark, Vector3(-0.3, 1.34, -0.19))
	_sphere(_rig, 0.018, visor, Vector3(-0.3, 1.41, -0.225))

	# Shoulder pads and arms. The right hand carries the blaster.
	_sphere(_rig, 0.15, vest, Vector3(-0.42, 1.42, 0.0), Vector3(1.0, 0.85, 1.0))
	_sphere(_rig, 0.15, vest, Vector3(0.42, 1.42, 0.0), Vector3(1.0, 0.85, 1.0))
	_arm_l = _pivot(_rig, Vector3(-0.42, 1.4, 0.0))
	_arm_r = _pivot(_rig, Vector3(0.42, 1.4, 0.0))
	# Forward, weapon-ready pose. The arm has no elbow, so it leans a long way
	# forward to bring the hands up to chest height. _animate adds the walk swing.
	_arm_l.rotation.z = 0.3
	_arm_r.rotation.z = -0.14
	_arm_l.rotation.x = ARM_REST_L
	_arm_r.rotation.x = ARM_REST_R
	for arm in [_arm_l, _arm_r]:
		_part(arm, Vector3(0.17, 0.4, 0.19), cloth, Vector3(0.0, -0.2, 0.0))
		_part(arm, Vector3(0.16, 0.08, 0.18), dark, Vector3(0.0, -0.4, 0.0))
		_part(arm, Vector3(0.15, 0.3, 0.17), cloth, Vector3(0.0, -0.55, 0.0))
		_part(arm, Vector3(0.17, 0.15, 0.19), glove, Vector3(0.0, -0.74, 0.0))

	# Head: balaclava, helmet, visor bar, breather. No face and no insignia.
	_head = _pivot(_rig, Vector3(0.0, 1.5, 0.0))
	_part(_rig, Vector3(0.2, 0.1, 0.2), dark, Vector3(0.0, 1.5, 0.0))
	_part(_head, Vector3(0.34, 0.27, 0.32), dark, Vector3(0.0, 0.11, 0.0))
	_sphere(_head, 0.22, helmet, Vector3(0.0, 0.18, 0.0), Vector3(1.06, 0.92, 1.06))
	_part(_head, Vector3(0.3, 0.1, 0.05), visor, Vector3(0.0, 0.14, -0.165))
	_part(_head, Vector3(0.12, 0.07, 0.07), dark, Vector3(0.0, 0.03, -0.17))
	_cylinder(_head, 0.07, 0.06, dark, Vector3(-0.17, 0.13, 0.0), Vector3(0.0, 0.0, PI * 0.5))
	_cylinder(_head, 0.07, 0.06, dark, Vector3(0.17, 0.13, 0.0), Vector3(0.0, 0.0, PI * 0.5))

	# Blaster, carried in the right hand. The pivot cancels the arm's lean and
	# outward angle so the barrel stays level while the arm swings.
	_gun = _pivot(_arm_r, Vector3(0.0, -0.7, 0.0))
	_gun.rotation.x = -ARM_REST_R
	_gun.rotation.z = 0.14
	_gun.position += Vector3(-0.1, 0.05, 0.0)
	_gun.scale = Vector3.ONE * 1.16
	_part(_gun, Vector3(0.13, 0.16, 0.42), dark, Vector3(0.0, 0.04, -0.22))
	_part(_gun, Vector3(0.11, 0.11, 0.26), dark, Vector3(0.0, 0.05, -0.52))
	# Hopper and air tank: the marker silhouette, readable even at 10 m.
	_cylinder(_gun, 0.03, 0.07, dark, Vector3(0.0, 0.15, -0.18), Vector3.ZERO)
	_sphere(_gun, 0.075, accent, Vector3(0.0, 0.215, -0.18))
	_cylinder(_gun, 0.065, 0.24, steel, Vector3(0.0, -0.02, 0.18), Vector3(PI * 0.5 + 0.16, 0.0, 0.0))
	_part(_gun, Vector3(0.135, 0.135, 0.05), accent, Vector3(0.0, 0.05, -0.6))
	_part(_gun, Vector3(0.09, 0.18, 0.1), accent, Vector3(0.0, -0.1, -0.2))
	_part(_gun, Vector3(0.08, 0.1, 0.14), dark, Vector3(0.0, 0.08, 0.0))
	_part(_gun, Vector3(0.012, 0.07, 0.2), accent, Vector3(0.07, 0.04, -0.22))
	_part(_gun, Vector3(0.012, 0.07, 0.2), accent, Vector3(-0.07, 0.04, -0.22))
	_part(_gun, Vector3(0.016, 0.04, 0.16), steel, Vector3(0.0, 0.125, -0.2))
	_cylinder(_gun, 0.045, 0.12, steel, Vector3(0.0, 0.05, -0.68), Vector3(PI * 0.5, 0.0, 0.0))
	_muzzle_flash = _cylinder(
		_gun, 0.07, 0.1, _emit_material(), Vector3(0.0, 0.05, -0.79), Vector3(PI * 0.5, 0.0, 0.0)
	)
	_muzzle_flash.visible = false
	_muzzle_flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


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
