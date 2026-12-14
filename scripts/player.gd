extends CharacterBody3D
## First-person controller: walk, sprint, jump, hitscan tag.
##
## Collision layers: 1 world, 2 player, 3 enemy.

signal health_changed(current: int, maximum: int)
signal died
signal fired(origin: Vector3, direction: Vector3)
signal tagged
signal hurt
signal stepped

@export var walk_speed := 6.2
@export var sprint_speed := 9.4
@export var ground_accel := 14.0
@export var air_accel := 3.0
@export var jump_velocity := 8.2
@export var mouse_sensitivity := 0.0022
@export var max_health := 100
@export var shot_damage := 12
@export var fire_interval := 0.12
@export var shot_spread := 0.011
@export var shot_range := 120.0

var health := 100
var alive := true

@onready var head: Node3D = $Head
@onready var camera: Camera3D = $Head/Camera

var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 24.0)
var _fire_cooldown := 0.0
var _tracer_material: StandardMaterial3D
var _skip_motion := true
var _step_accum := 0.0


func _ready() -> void:
	health = max_health
	add_to_group("player")
	health_changed.emit(health, max_health)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

	_tracer_material = StandardMaterial3D.new()
	_tracer_material.albedo_color = Color(1.0, 0.86, 0.45)
	_tracer_material.emission_enabled = true
	_tracer_material.emission = Color(1.0, 0.72, 0.3)
	_tracer_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		# Warping the cursor into the window emits one huge relative delta. Drop it.
		if _skip_motion:
			_skip_motion = false
			return
		var motion := event as InputEventMouseMotion
		rotate_y(-motion.relative.x * mouse_sensitivity)
		head.rotation.x = clampf(head.rotation.x - motion.relative.y * mouse_sensitivity, -1.45, 1.45)
	elif event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and alive:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _physics_process(delta: float) -> void:
	if not alive:
		velocity = Vector3.ZERO
		return

	_fire_cooldown = maxf(0.0, _fire_cooldown - delta)
	_apply_gravity(delta)
	_apply_movement(delta)

	if Input.is_action_pressed("fire") and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_shoot()


func _apply_gravity(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= _gravity * delta
	elif Input.is_action_just_pressed("jump"):
		velocity.y = jump_velocity


func _apply_movement(delta: float) -> void:
	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var direction := (transform.basis * Vector3(input.x, 0.0, input.y))
	direction.y = 0.0
	if direction.length_squared() > 0.0:
		direction = direction.normalized()

	var speed := sprint_speed if Input.is_key_pressed(KEY_SHIFT) else walk_speed
	var target := direction * speed
	var weight := 1.0 - exp(-(ground_accel if is_on_floor() else air_accel) * delta)
	velocity.x = lerpf(velocity.x, target.x, weight)
	velocity.z = lerpf(velocity.z, target.z, weight)
	move_and_slide()

	var travelled := Vector2(get_real_velocity().x, get_real_velocity().z).length() * delta
	if is_on_floor() and travelled > 0.001:
		_step_accum += travelled
		if _step_accum >= 2.1:
			_step_accum = 0.0
			stepped.emit()


func _shoot() -> void:
	if _fire_cooldown > 0.0:
		return
	_fire_cooldown = fire_interval

	var origin := camera.global_position
	var basis := camera.global_transform.basis
	var direction := (basis * Vector3(
		randf_range(-shot_spread, shot_spread),
		randf_range(-shot_spread, shot_spread),
		-1.0
	)).normalized()

	var query := PhysicsRayQueryParameters3D.create(origin, origin + direction * shot_range, 5)
	query.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)

	var impact := origin + direction * shot_range
	if not hit.is_empty():
		impact = hit.position
		var collider: Object = hit.collider
		if collider != null and collider.has_method("take_damage"):
			collider.take_damage(shot_damage, impact)
			tagged.emit()

	fired.emit(origin, direction)
	_spawn_tracer(origin, impact)


func _spawn_tracer(from: Vector3, to: Vector3) -> void:
	var length := from.distance_to(to)
	if length < 0.2:
		return

	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.018, 0.018, length)
	mesh.material = _tracer_material

	var tracer := MeshInstance3D.new()
	tracer.mesh = mesh
	tracer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	get_parent().add_child(tracer)
	tracer.global_position = (from + to) * 0.5

	var up := Vector3.UP
	if absf((to - from).normalized().dot(up)) > 0.98:
		up = Vector3.RIGHT
	tracer.look_at(to, up)
	get_tree().create_timer(0.045).timeout.connect(tracer.queue_free)


func take_damage(amount: int, _at: Vector3 = Vector3.ZERO) -> void:
	if not alive:
		return
	health = maxi(0, health - amount)
	health_changed.emit(health, max_health)
	hurt.emit()
	if health == 0:
		alive = false
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		died.emit()
