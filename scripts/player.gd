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
signal captured
signal released

const LowPoly := preload("res://scripts/lowpoly.gd")

const VIEW_POSITION := Vector3(0.23, -0.225, -0.56)
const VIEW_ROTATION := Vector3(-0.045, -0.19, 0.03)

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
var _chip_material: StandardMaterial3D
var _viewmodel: Node3D
var _muzzle: MeshInstance3D
var _recoil := 0.0
var _flash := 0.0
var _skip_motion := true
var _step_accum := 0.0


func _ready() -> void:
	health = max_health
	add_to_group("player")
	health_changed.emit(health, max_health)
	# No capture at boot: the window grabbing the cursor unasked is hostile, and
	# headless/probe runs would trap the desktop pointer. The first click captures.

	_tracer_material = StandardMaterial3D.new()
	_tracer_material.albedo_color = Color(1.0, 0.86, 0.45)
	_tracer_material.emission_enabled = true
	_tracer_material.emission = Color(1.0, 0.72, 0.3)
	_tracer_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	_chip_material = StandardMaterial3D.new()
	_chip_material.albedo_color = Color("f2b23a")
	_chip_material.emission_enabled = true
	_chip_material.emission = Color("ff9c26")
	_chip_material.emission_energy_multiplier = 2.0
	_chip_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	_build_viewmodel()


func _process(delta: float) -> void:
	if _viewmodel == null:
		return
	_recoil = maxf(0.0, _recoil - delta * 7.0)
	_flash = maxf(0.0, _flash - delta * 20.0)
	var kick := _recoil * _recoil
	_viewmodel.position = VIEW_POSITION + Vector3(0.0, 0.014, 0.07) * kick
	_viewmodel.rotation = VIEW_ROTATION + Vector3(0.24, 0.03, 0.0) * kick
	_muzzle.visible = _flash > 0.0
	_muzzle.scale = Vector3.ONE * (0.5 + _flash * 0.9)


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
			captured.emit()
	elif event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		released.emit()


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
	_recoil = 1.0
	_flash = 1.0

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
	var normal := -direction
	if not hit.is_empty():
		impact = hit.position
		normal = hit.normal
		var collider: Object = hit.collider
		if collider != null and collider.has_method("take_damage"):
			collider.take_damage(shot_damage, impact)
			tagged.emit()

	fired.emit(origin, direction)
	_spawn_impact(impact, normal)
	_spawn_tracer(origin, impact)


## Faceted chips at the impact point. Unshaded and short-lived: it reads as a hit spark.
func _spawn_impact(at: Vector3, normal: Vector3) -> void:
	var particles := CPUParticles3D.new()
	particles.one_shot = true
	particles.emitting = true
	particles.amount = 9
	particles.lifetime = 0.45
	particles.explosiveness = 1.0
	particles.direction = normal
	particles.spread = 55.0
	particles.initial_velocity_min = 2.2
	particles.initial_velocity_max = 5.2
	particles.gravity = Vector3(0.0, -20.0, 0.0)
	particles.damping_min = 1.0
	particles.damping_max = 2.4
	particles.scale_amount_min = 0.45
	particles.scale_amount_max = 0.95

	var chip := BoxMesh.new()
	chip.size = Vector3(0.06, 0.06, 0.06)
	chip.material = _chip_material
	particles.mesh = chip

	get_parent().add_child(particles)
	particles.global_position = at + normal * 0.05
	get_tree().create_timer(0.9).timeout.connect(particles.queue_free)


## Chunky faceted blaster in view. Built in code so the scene files stay text-only.
func _build_viewmodel() -> void:
	_viewmodel = Node3D.new()
	_viewmodel.name = "Viewmodel"
	_viewmodel.position = VIEW_POSITION
	_viewmodel.rotation = VIEW_ROTATION
	camera.add_child(_viewmodel)

	var dark := LowPoly.paint(Color("2f363d"))
	var orange := LowPoly.paint(Color("f2912b"))
	var steel := LowPoly.paint(Color("aeb6b8"))

	# Marker body, barrel and tip: one long readable silhouette.
	_part(Vector3(0.075, 0.09, 0.26), dark, Vector3(0.0, 0.0, -0.04))
	_part(Vector3(0.046, 0.046, 0.3), steel, Vector3(0.0, 0.01, -0.32))
	_cylinder(0.034, 0.05, orange, Vector3(0.0, 0.01, -0.47), Vector3(PI * 0.5, 0.0, 0.0))

	# Hopper: feed neck and a faceted ball hopper on top, the giveaway marker shape.
	_cylinder(0.022, 0.04, dark, Vector3(0.0, 0.058, -0.05), Vector3.ZERO)
	_sphere(0.058, orange, Vector3(0.0, 0.104, -0.05))
	_part(Vector3(0.024, 0.016, 0.04), dark, Vector3(0.0, 0.16, -0.05))

	# Orange side panel and a short rail under the barrel.
	_part(Vector3(0.008, 0.05, 0.18), orange, Vector3(-0.042, 0.0, -0.08))
	_part(Vector3(0.03, 0.02, 0.14), dark, Vector3(0.0, -0.052, -0.22))

	# Grip, trigger guard, stock and the air tank angled off the back.
	_part(Vector3(0.042, 0.11, 0.055), dark, Vector3(0.0, -0.08, 0.04), Vector3(0.3, 0.0, 0.0))
	_part(Vector3(0.02, 0.012, 0.07), dark, Vector3(0.0, -0.048, -0.03))
	_part(Vector3(0.05, 0.06, 0.1), dark, Vector3(0.0, 0.0, 0.16))
	_cylinder(0.046, 0.17, dark, Vector3(0.0, -0.03, 0.235), Vector3(PI * 0.5 + 0.18, 0.0, 0.0))
	_cylinder(0.048, 0.03, orange, Vector3(0.0, -0.045, 0.315), Vector3(PI * 0.5 + 0.18, 0.0, 0.0))

	_muzzle = MeshInstance3D.new()
	_muzzle.mesh = LowPoly.sphere(0.04, 8, 4)
	_muzzle.material_override = _emissive()
	_muzzle.position = Vector3(0.0, 0.01, -0.52)
	_muzzle.visible = false
	_muzzle.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_viewmodel.add_child(_muzzle)


func _part(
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
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_viewmodel.add_child(instance)
	return instance


func _cylinder(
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
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_viewmodel.add_child(instance)
	return instance


func _sphere(
	radius: float,
	material: StandardMaterial3D,
	at: Vector3
) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = LowPoly.sphere(radius, 8, 4)
	instance.material_override = material
	instance.position = at
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_viewmodel.add_child(instance)
	return instance


func _emissive() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("ffb347")
	material.emission_enabled = true
	material.emission = Color("ff8a14")
	material.emission_energy_multiplier = 3.0
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return material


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


func heal(amount: int) -> void:
	if not alive:
		return
	var before := health
	health = mini(max_health, health + amount)
	if health != before:
		health_changed.emit(health, max_health)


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
