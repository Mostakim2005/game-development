extends CharacterBody3D
## The runner. Grid-free steering plus three-ray obstacle avoidance, a reaction delay
## before it may fire, and a decaying memory of where it last saw or heard the player.
##
## The reaction window is the single most important tuning value: it is what makes a
## cheap AI feel deliberate instead of unfair.

signal died
signal health_changed(current: int, maximum: int)
signal fired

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

@onready var mesh_instance: MeshInstance3D = $Mesh

var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 24.0)
var _material: StandardMaterial3D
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
	var source_material := (mesh_instance.mesh as PrimitiveMesh).material
	if source_material != null:
		_material = source_material.duplicate()
		mesh_instance.material_override = _material
	health_changed.emit(health, max_health)


func setup(player: Node3D) -> void:
	target = player


func ai_hears(origin: Vector3) -> void:
	_memory = origin
	_memory_time = memory_seconds
	_has_memory = true


func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= _gravity * delta

	if not alive or target == null or not is_instance_valid(target):
		velocity.x = 0.0
		velocity.z = 0.0
		move_and_slide()
		_tick_flash(delta)
		return

	_fire_cooldown = maxf(0.0, _fire_cooldown - delta)
	_tick_flash(delta)
	_perceive(delta)
	_move(delta)
	_try_fire()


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
	if _material == null:
		return
	if _hit_flash > 0.0:
		_hit_flash = maxf(0.0, _hit_flash - delta * 5.0)
		_material.emission_enabled = _hit_flash > 0.0
		_material.emission = Color(1.0, 0.25, 0.15) * _hit_flash
	if not alive:
		visible = _hit_flash > 0.0
