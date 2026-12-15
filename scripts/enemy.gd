extends CharacterBody3D
## The runner. Brick-built minifig with grid-free steering, three-ray obstacle avoidance,
## a reaction delay before it may fire, and a decaying memory of where it last saw or heard
## the player.
##
## The reaction window is the single most important tuning value: it is what makes a
## cheap AI feel deliberate instead of unfair.

signal died
signal health_changed(current: int, maximum: int)
signal fired

const Brick := preload("res://scripts/brick.gd")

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


func _tick_flash(delta: float) -> void:
	if _hit_flash > 0.0:
		_hit_flash = maxf(0.0, _hit_flash - delta * 5.0)
	for material in _materials:
		material.emission_enabled = _hit_flash > 0.0
		# Hot yellow-white, not red: a red flash on the red torso is invisible.
		material.emission = Color(1.0, 0.82, 0.42) * _hit_flash
		material.emission_energy_multiplier = 2.2 * _hit_flash

	if _muzzle_flash != null:
		_muzzle = maxf(0.0, _muzzle - delta * 14.0)
		_muzzle_flash.visible = _muzzle > 0.0
		_muzzle_flash.scale = Vector3.ONE * (0.55 + _muzzle * 0.9)


## A brick minifig does not have a skeleton: the limbs are pivots on a rig.
func _animate(delta: float) -> void:
	if _rig == null:
		return
	if not alive:
		# Falls forward about the feet, then lifts by half a torso so it lies on the
		# floor instead of sinking through it.
		_fall = minf(1.0, _fall + delta * 2.6)
		_rig.rotation.x = _fall * 1.5
		_rig.position.y = _fall * 0.24
		return

	var speed := Vector2(velocity.x, velocity.z).length()
	var settle := 1.0 - exp(-9.0 * delta)
	if speed > 0.25:
		_walk += delta * speed * 3.2
		var swing := sin(_walk) * 0.58
		_leg_l.rotation.x = swing
		_leg_r.rotation.x = -swing
		_arm_l.rotation.x = -swing * 0.7
		_arm_r.rotation.x = swing * 0.3
		_rig.position.y = absf(cos(_walk)) * 0.035
		_head.rotation.y = sin(_walk * 0.5) * 0.12
	else:
		_leg_l.rotation.x = lerpf(_leg_l.rotation.x, 0.0, settle)
		_leg_r.rotation.x = lerpf(_leg_r.rotation.x, 0.0, settle)
		_arm_l.rotation.x = lerpf(_arm_l.rotation.x, 0.0, settle)
		_arm_r.rotation.x = lerpf(_arm_r.rotation.x, 0.0, settle)
		_rig.position.y = lerpf(_rig.position.y, 0.0, settle)
		_head.rotation.y = lerpf(_head.rotation.y, 0.0, settle)


# --- figure ----------------------------------------------------------------

func _build_figure() -> void:
	_rig = Node3D.new()
	_rig.name = "Rig"
	add_child(_rig)

	var red := _material(Color("b8322a"))
	var blue := _material(Color("2a4f9e"))
	var yellow := _material(Color("f0c024"))
	var orange := _material(Color("e8832a"))
	var dark := _material(Color("2b3038"))
	var light := _material(Color("cfd4d2"))

	# Legs pivot at the hip.
	_leg_l = _pivot(_rig, Vector3(-0.17, 0.72, 0.0))
	_leg_r = _pivot(_rig, Vector3(0.17, 0.72, 0.0))
	_part(_leg_l, Vector3(0.28, 0.72, 0.34), blue, Vector3(0.0, -0.36, 0.0))
	_part(_leg_r, Vector3(0.28, 0.72, 0.34), blue, Vector3(0.0, -0.36, 0.0))
	_part(_rig, Vector3(0.62, 0.16, 0.36), blue, Vector3(0.0, 0.78, 0.0))

	# Torso and a chest plate print. -Z is the figure's front.
	_part(_rig, Vector3(0.84, 0.58, 0.42), red, Vector3(0.0, 1.12, 0.0))
	_part(_rig, Vector3(0.26, 0.26, 0.02), yellow, Vector3(0.0, 1.14, -0.215))

	# Arms hang from the shoulders, thinner than the torso so the silhouette stays readable.
	_arm_l = _pivot(_rig, Vector3(-0.5, 1.34, 0.0))
	_arm_r = _pivot(_rig, Vector3(0.5, 1.34, 0.0))
	_part(_arm_l, Vector3(0.15, 0.44, 0.19), red, Vector3(0.0, -0.19, 0.0), Vector3(0.0, 0.0, 0.1))
	_part(_arm_r, Vector3(0.15, 0.44, 0.19), red, Vector3(0.0, -0.19, 0.0), Vector3(0.0, 0.0, -0.1))
	# Minifig "clips", seen edge-on as a yellow ring.
	_cylinder(_arm_l, 0.078, 0.11, yellow, Vector3(0.0, -0.44, -0.01), Vector3(PI * 0.5, 0.0, 0.0))
	_cylinder(_arm_r, 0.078, 0.11, yellow, Vector3(0.0, -0.44, -0.01), Vector3(PI * 0.5, 0.0, 0.0))

	# Head: cylinder, stud on top, printed face.
	_head = _pivot(_rig, Vector3(0.0, 1.42, 0.0))
	_cylinder(_rig, 0.11, 0.08, yellow, Vector3(0.0, 1.42, 0.0))
	_cylinder(_head, 0.22, 0.3, yellow, Vector3(0.0, 0.17, 0.0))
	_cylinder(_head, Brick.STUD_RADIUS, Brick.STUD_HEIGHT, yellow, Vector3(0.0, 0.36, 0.0))
	_cylinder(_head, 0.036, 0.03, dark, Vector3(-0.075, 0.2, -0.21), Vector3(PI * 0.5, 0.0, 0.0))
	_cylinder(_head, 0.036, 0.03, dark, Vector3(0.075, 0.2, -0.21), Vector3(PI * 0.5, 0.0, 0.0))
	_part(_head, Vector3(0.12, 0.024, 0.02), dark, Vector3(0.0, 0.115, -0.216))

	# Blaster, held in the right hand so it swings with the arm.
	_part(_arm_r, Vector3(0.13, 0.17, 0.42), dark, Vector3(0.0, -0.43, -0.2))
	_part(_arm_r, Vector3(0.135, 0.035, 0.12), orange, Vector3(0.0, -0.42, -0.07))
	_cylinder(_arm_r, 0.045, 0.22, light, Vector3(0.0, -0.4, -0.5), Vector3(PI * 0.5, 0.0, 0.0))
	_muzzle_flash = _cylinder(_arm_r, 0.075, 0.12, _emit_material(), Vector3(0.0, -0.4, -0.6), Vector3(PI * 0.5, 0.0, 0.0))
	_muzzle_flash.visible = false
	_muzzle_flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _material(color: Color) -> StandardMaterial3D:
	var material: StandardMaterial3D = Brick.plastic(color).duplicate()
	material.emission_enabled = false
	_materials.append(material)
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


func _part(parent: Node3D, size: Vector3, material: StandardMaterial3D, at: Vector3, rotation := Vector3.ZERO) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = Brick.box(size)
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
	instance.mesh = Brick.drum_mesh(radius, height)
	instance.material_override = material
	instance.position = at
	instance.rotation = rotation
	parent.add_child(instance)
	return instance
