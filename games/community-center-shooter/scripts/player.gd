extends CharacterBody3D
## Third-person controller: over-the-shoulder camera rig, camera-relative movement, and a
## low-poly paintball marker that behaves like a real weapon.
##
## Collision layers: 1 world, 2 player, 4 enemy. The spring arm only probes the world
## layer, so the camera can never collide with the player's own body.
##
## Shots are travelling paintballs (`scripts/paintball.gd`), not hitscans. The camera
## decides *where* you are aiming; the marker's muzzle decides where the ball starts, and
## the two converge on the aim point. That is what makes a third-person shooter feel
## honest rather than magically accurate from the camera.

signal health_changed(current: int, maximum: int)
signal died
signal fired(origin: Vector3, direction: Vector3)
signal tagged
signal hit_confirmed(headshot: bool)
signal hurt
signal stepped
signal captured
signal released
signal ammo_changed(current: int, maximum: int, reloading: bool)
signal scoped_changed(scoped: bool)
signal view_changed(first_person: bool)
signal dry_fired
signal weapon_changed(variant_name: String)
signal optic_changed(optic_name: String)
signal ads_optic_changed(active: bool, optic_id: int)
signal suppressor_changed(enabled: bool)

const LowPoly := preload("res://scripts/lowpoly.gd")
const Paintball := preload("res://scripts/paintball.gd")
const AKVariants := preload("res://scripts/ak_variants.gd")

## Resting arm lean, in radians. The arms are single pivots with no elbow, so a large
## forward lean is what lifts the hands to chest height for the ready pose.
const ARM_REST_R := 1.1
const ARM_REST_L := 0.98

const BALL_COLOR := Color("ffd87a")
const CAMERA_FOV := 74.0
const SCOPE_FOV := 32.0
const FP_ADS_FOV := 48.0
const SPRING_LENGTH := 3.05
const SPRING_SCOPE_LENGTH := 1.45
const SPRING_OFFSET := Vector3(0.64, 0.26, 0.0)
const SPRING_SCOPE_OFFSET := Vector3(0.88, 0.2, 0.0)
const FP_HIP_POS := Vector3(0.24, -0.22, -0.36)
const FP_ADS_POS := Vector3(0.0, -0.145, -0.28)

enum Stance { STAND, CROUCH, PRONE }

const STANCE_HEIGHT := {Stance.STAND: 1.8, Stance.CROUCH: 1.15, Stance.PRONE: 0.62}
const STANCE_HEAD_Y := {Stance.STAND: 1.5, Stance.CROUCH: 1.02, Stance.PRONE: 0.42}
const ROLL_DURATION := 0.52
const ROLL_COOLDOWN := 0.95
const ROLL_SPEED := 9.2

@export var walk_speed := 5.4
@export var sprint_speed := 8.9
@export var crouch_speed := 3.0
@export var prone_speed := 1.45
@export var ads_speed := 2.6
@export var ground_accel := 16.0
@export var air_accel := 6.0
@export var jump_velocity := 7.8
@export var mouse_sensitivity := 0.0024
@export var max_health := 100
var ui_open := false
var optic: int = AKVariants.Optic.IRON
var suppressed := false
var _pellets := 1
var _peek := 0.0
var _fp_optic: Node3D
var _tp_optic: Node3D
var _fp_suppressor: MeshInstance3D
var _tp_suppressor: MeshInstance3D
var _fp_anim_player: AnimationPlayer
var _ads_reticle_shown := false

@export_group("Weapon")
@export var shot_damage := 18
@export var fire_interval := 0.10
@export var shot_spread := 0.008
@export var scoped_spread := 0.0018
@export var spread_bloom := 0.009
@export var max_bloom := 0.045
@export var shot_range := 180.0
@export var projectile_speed := 450.0
@export var magazine_size := 30
@export var reload_time := 2.0
@export var recoil_kick := 0.042
@export var recoil_recovery := 7.2

@export_group("Jumping")
@export var coyote_time := 0.12
@export var jump_buffer_time := 0.14

var health := 100
var alive := true
var ammo := 30
var reloading := false
var jammed := false
var first_person := true
var stance := Stance.STAND
var weapon_variant: int = AKVariants.Variant.AK74

@onready var body_shape: CollisionShape3D = $Body
@onready var head: Node3D = $Head
@onready var spring: SpringArm3D = $Head/Spring
@onready var camera: Camera3D = $Head/Spring/Camera

var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 24.0)
var _fire_cooldown := 0.0
var _bloom := 0.0
var _recoil := 0.0
var _camera_roll := 0.0
var _sway_time := 0.0
var _roll_time := 0.0
var _roll_cooldown := 0.0
var _roll_dir := Vector3.ZERO
var _roll_side := 0.0
var _dry_fire_cooldown := 0.0
var _aim_lag := Vector2.ZERO
var _free_aim := Vector2.ZERO
var _muzzle_time := 0.0
var _scope := 0.0
var _scoped := false
var _reload_left := 0.0
var _skip_motion := true
var _step_accum := 0.0
var _coyote := 0.0
var _jump_buffer := 0.0
var _land_dip := 0.0
var _fall_speed := 0.0
var _was_grounded := true

var _rig: Node3D
var _leg_l: Node3D
var _leg_r: Node3D
var _arm_l: Node3D
var _arm_r: Node3D
var _torso: Node3D
var _head_rig: Node3D
var _gun: Node3D
var _gun_rest_z := 0.0
var _muzzle_point: Node3D
var _muzzle_flash: MeshInstance3D
var _fp_viewmodel: Node3D
var _fp_gun: Node3D
var _fp_muzzle_point: Node3D
var _fp_muzzle_flash: MeshInstance3D
var _walk := 0.0
var _fall := 0.0
var _hit_flash := 0.0
var _materials: Array[StandardMaterial3D] = []
var _aim_query: PhysicsRayQueryParameters3D
var _peek_query: PhysicsRayQueryParameters3D
var _turn_sway := Vector2.ZERO

static var _shell_mesh: Mesh
static var _shell_mat: StandardMaterial3D
static var _active_shells: Array[Node3D] = []
const MAX_SHELLS := 16


func _ready() -> void:
	health = max_health
	ammo = magazine_size
	add_to_group("player")
	_aim_query = PhysicsRayQueryParameters3D.create(Vector3.ZERO, Vector3.ZERO, 5)
	_aim_query.exclude = [get_rid()]
	_peek_query = PhysicsRayQueryParameters3D.create(Vector3.ZERO, Vector3.ZERO, 1)
	_peek_query.exclude = [get_rid()]
	health_changed.emit(health, max_health)
	ammo_changed.emit(ammo, magazine_size, false)

	spring.collision_mask = 1
	spring.margin = 0.28
	spring.spring_length = SPRING_LENGTH
	spring.position = SPRING_OFFSET
	camera.fov = CAMERA_FOV
	camera.near = 0.05

	_build_figure()
	_build_fp_viewmodel()
	set_first_person(first_person)
	# No capture at boot: the window grabbing the cursor unasked is hostile, and
	# headless/probe runs would trap the desktop pointer. The first click captures.


func _process(delta: float) -> void:
	_tick_weapon(delta)
	_tick_rig(delta)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		# Warping the cursor into the window emits one huge relative delta. Drop it.
		if _skip_motion:
			_skip_motion = false
			return
		var motion := event as InputEventMouseMotion
		_turn_sway.x = clampf(_turn_sway.x - motion.relative.x * 0.00045, -0.028, 0.028)
		_turn_sway.y = clampf(_turn_sway.y - motion.relative.y * 0.00035, -0.022, 0.022)
		var sensitivity := mouse_sensitivity * lerpf(1.0, 0.42, _scope)
		var dx := -motion.relative.x * sensitivity
		var dy := -motion.relative.y * sensitivity
		rotate_y(dx)
		head.rotation.x = clampf(head.rotation.x + dy, -1.38, 1.28)
		# Bodycam free-aim deadzone + organic weapon lag in first-person.
		if first_person:
			var lag_scale := lerpf(1.0, 0.2, _scope)
			_aim_lag.x = clampf(_aim_lag.x + dx * 0.55 * lag_scale, -0.09, 0.09)
			_aim_lag.y = clampf(_aim_lag.y + dy * 0.55 * lag_scale, -0.07, 0.07)
			if _scope < 0.3:
				_free_aim.x = clampf(_free_aim.x + dx * 0.35, -0.045, 0.045)
				_free_aim.y = clampf(_free_aim.y + dy * 0.35, -0.035, 0.035)
	elif event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and alive and not ui_open:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			captured.emit()
	elif event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		released.emit()


func _physics_process(delta: float) -> void:
	if not alive:
		velocity = Vector3.ZERO
		# Subtle Phantom-Camera-style death pull-back in 3P.
		if spring != null:
			spring.spring_length = lerpf(spring.spring_length, 4.4, 1.0 - exp(-3.5 * delta))
		if first_person:
			set_first_person(false)
		return

	_fire_cooldown = maxf(0.0, _fire_cooldown - delta)
	_dry_fire_cooldown = maxf(0.0, _dry_fire_cooldown - delta)
	_roll_cooldown = maxf(0.0, _roll_cooldown - delta)
	_tick_reload(delta)
	_tick_stance_and_roll(delta)
	_tick_jump_window(delta)
	_apply_gravity(delta)
	_apply_movement(delta)

	if Input.is_action_just_pressed("toggle_view"):
		set_first_person(not first_person)
	if Input.is_action_just_pressed("weapon_1"):
		set_weapon_variant(AKVariants.Variant.AK74)
	elif Input.is_action_just_pressed("weapon_2"):
		set_weapon_variant(AKVariants.Variant.AK47)
	elif Input.is_action_just_pressed("weapon_3"):
		set_weapon_variant(AKVariants.Variant.AK74M)
	elif InputMap.has_action("weapon_4") and Input.is_action_just_pressed("weapon_4"):
		set_weapon_variant(AKVariants.Variant.SHOTGUN)
	elif InputMap.has_action("weapon_5") and Input.is_action_just_pressed("weapon_5"):
		set_weapon_variant(AKVariants.Variant.SCAR_H)
	if InputMap.has_action("toggle_suppressor") and Input.is_action_just_pressed("toggle_suppressor"):
		toggle_suppressor()
	if InputMap.has_action("cycle_optic") and Input.is_action_just_pressed("cycle_optic"):
		set_optic((optic + 1) % 4)
	if Input.is_action_just_pressed("reload"):
		_start_reload()
	if _roll_time <= 0.0 and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		if Input.is_action_pressed("fire"):
			_shoot()


func set_weapon_variant(variant: int) -> void:
	weapon_variant = variant
	var spec: Dictionary = AKVariants.SPECS.get(variant, AKVariants.SPECS[AKVariants.Variant.AK74])
	shot_damage = spec["damage"]
	fire_interval = spec["fire_interval"]
	projectile_speed = spec["speed"]
	recoil_kick = spec["recoil"]
	shot_spread = spec["spread"]
	scoped_spread = spec["scoped_spread"]
	magazine_size = spec["mag"]
	_pellets = int(spec.get("pellets", 1))
	ammo = mini(ammo, magazine_size)
	if _gun != null:
		for child in _gun.get_children():
			child.queue_free()
		_tp_optic = null
		_tp_suppressor = null
		var res: Dictionary = AKVariants.build_mesh(_gun, weapon_variant)
		_muzzle_point = res["muzzle"]
		_muzzle_flash = res["flash"]
		_tp_suppressor = res.get("suppressor", null)
		if _tp_suppressor != null:
			_tp_suppressor.visible = suppressed
	if _fp_gun != null:
		for child in _fp_gun.get_children():
			child.queue_free()
		_fp_optic = null
		_fp_suppressor = null
		var fp_res: Dictionary = AKVariants.build_mesh(_fp_gun, weapon_variant)
		_fp_muzzle_point = fp_res["muzzle"]
		_fp_muzzle_flash = fp_res["flash"]
		_fp_suppressor = fp_res.get("suppressor", null)
		_fp_anim_player = fp_res.get("anim_player", null)
		if _fp_suppressor != null:
			_fp_suppressor.visible = suppressed
		if not bool(fp_res.get("has_baked_arms", false)):
			_attach_fp_hands(_fp_gun)
	set_optic(optic)
	ammo_changed.emit(ammo, magazine_size, reloading)
	weapon_changed.emit(spec["name"])


func toggle_suppressor() -> void:
	suppressed = not suppressed
	if _fp_suppressor != null and is_instance_valid(_fp_suppressor):
		_fp_suppressor.visible = suppressed
	if _tp_suppressor != null and is_instance_valid(_tp_suppressor):
		_tp_suppressor.visible = suppressed
	suppressor_changed.emit(suppressed)


func _play_fp_weapon_anim(keywords: Array[String]) -> void:
	if _fp_anim_player == null or not is_instance_valid(_fp_anim_player):
		return
	var anims := _fp_anim_player.get_animation_list()
	for kw in keywords:
		var kw_l := kw.to_lower()
		for anim_name in anims:
			if str(anim_name).to_lower().contains(kw_l):
				_fp_anim_player.stop()
				_fp_anim_player.play(anim_name)
				return


func set_optic(new_optic: int) -> void:
	optic = posmod(new_optic, 4)
	if _tp_optic != null and is_instance_valid(_tp_optic):
		_tp_optic.queue_free()
		_tp_optic = null
	if _fp_optic != null and is_instance_valid(_fp_optic):
		_fp_optic.queue_free()
		_fp_optic = null
	if _gun != null:
		_tp_optic = AKVariants.build_optic(_gun, optic)
	if _fp_gun != null:
		_fp_optic = AKVariants.build_optic(_fp_gun, optic)
	var ospec: Dictionary = AKVariants.OPTIC_SPECS.get(optic, AKVariants.OPTIC_SPECS[AKVariants.Optic.IRON])
	optic_changed.emit(str(ospec["name"]))


func set_stance(new_stance: Stance) -> void:
	if new_stance == stance:
		return
	stance = new_stance
	_update_capsule_height(STANCE_HEIGHT[stance])


func get_aim_target_height() -> float:
	return maxf(0.32, head.position.y - 0.22)


func _update_capsule_height(target_h: float) -> void:
	if body_shape != null and body_shape.shape is CapsuleShape3D:
		var cap := body_shape.shape as CapsuleShape3D
		cap.height = target_h
		body_shape.position.y = target_h * 0.5


func _tick_stance_and_roll(delta: float) -> void:
	if _roll_time > 0.0:
		_roll_time = maxf(0.0, _roll_time - delta)
		if _roll_time <= 0.0:
			_update_capsule_height(STANCE_HEIGHT[stance])
		head.position.y = lerpf(head.position.y, 0.62, 1.0 - exp(-14.0 * delta))
		return

	if is_on_floor() and _roll_cooldown <= 0.0 and Input.is_key_pressed(KEY_CTRL):
		var raw := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
		if raw.length_squared() > 0.05:
			var dir := transform.basis * Vector3(raw.x, 0.0, raw.y)
			dir.y = 0.0
			if dir.length_squared() > 0.01:
				_start_roll(dir.normalized(), raw.x)
				return

	if Input.is_action_just_pressed("crouch"):
		set_stance(Stance.STAND if stance == Stance.CROUCH else Stance.CROUCH)
	elif Input.is_action_just_pressed("prone"):
		set_stance(Stance.STAND if stance == Stance.PRONE else Stance.PRONE)

	var target_head_y: float = STANCE_HEAD_Y[stance]
	head.position.y = lerpf(head.position.y, target_head_y, 1.0 - exp(-12.0 * delta))


func _start_roll(dir: Vector3, side_sign: float) -> void:
	_roll_dir = dir
	_roll_side = side_sign if absf(side_sign) > 0.1 else 1.0
	_roll_time = ROLL_DURATION
	_roll_cooldown = ROLL_COOLDOWN
	_update_capsule_height(0.85)


func set_first_person(enabled: bool) -> void:
	first_person = enabled
	if _fp_viewmodel != null:
		_fp_viewmodel.visible = first_person
	if _rig != null:
		_rig.visible = not first_person
	if first_person and _scoped:
		_scoped = false
		scoped_changed.emit(false)
	view_changed.emit(first_person)


# --- movement --------------------------------------------------------------

func _tick_jump_window(delta: float) -> void:
	# Coyote time: a jump still works for a moment after walking off a lip, which is
	# what stops small ledges from feeling like they eat the input.
	_coyote = coyote_time if is_on_floor() else maxf(0.0, _coyote - delta)
	# Jump buffer: pressing jump slightly before landing still fires on touchdown.
	if Input.is_action_just_pressed("jump"):
		_jump_buffer = jump_buffer_time
	else:
		_jump_buffer = maxf(0.0, _jump_buffer - delta)


func _apply_gravity(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= _gravity * delta

	if _jump_buffer > 0.0 and _coyote > 0.0:
		if stance != Stance.STAND:
			set_stance(Stance.STAND)
			_jump_buffer = 0.0
		else:
			velocity.y = jump_velocity
			_jump_buffer = 0.0
			_coyote = 0.0

	# Variable jump height: releasing early cuts the rise, so a tap is a hop and a
	# hold is a full jump. Without this every jump is the same height and feels floaty.
	if Input.is_action_just_released("jump") and velocity.y > 0.0:
		velocity.y *= 0.45


func _apply_movement(delta: float) -> void:
	if _roll_time > 0.0:
		velocity.x = _roll_dir.x * ROLL_SPEED
		velocity.z = _roll_dir.z * ROLL_SPEED
		move_and_slide()
		return

	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var direction := transform.basis * Vector3(input.x, 0.0, input.y)
	direction.y = 0.0
	if direction.length_squared() > 0.0:
		direction = direction.normalized()

	var speed := walk_speed
	if stance == Stance.PRONE:
		speed = prone_speed
	elif stance == Stance.CROUCH:
		speed = crouch_speed
	elif _scope > 0.4:
		speed = ads_speed
	elif Input.is_key_pressed(KEY_SHIFT) and input.y <= 0.1:
		speed = sprint_speed

	# GoldGdt-inspired Source/CS ground friction + crisp acceleration & clamped air-strafe.
	var horiz := Vector3(velocity.x, 0.0, velocity.z)
	if is_on_floor():
		var hspeed := horiz.length()
		if hspeed > 0.001:
			var control := maxf(hspeed, 1.6)
			var drop := control * 7.5 * delta
			var new_speed := maxf(0.0, hspeed - drop) / hspeed
			horiz *= new_speed
		var wish_vel := direction * speed
		var add := wish_vel - horiz
		var accel_step := minf(add.length(), speed * ground_accel * delta)
		if add.length_squared() > 0.0001:
			horiz += add.normalized() * accel_step
	else:
		# Subtle air-strafe control without breaking sprint speed cap.
		var air_wish := direction * minf(speed, walk_speed)
		var proj := horiz.dot(direction)
		var add_speed := clampf(air_wish.length() - proj, 0.0, air_accel * delta * 2.2)
		horiz += direction * add_speed
	velocity.x = horiz.x
	velocity.z = horiz.z
	move_and_slide()

	var grounded := is_on_floor()
	if grounded and not _was_grounded and _fall_speed > 3.0:
		# Landing dip, scaled by how hard the landing was.
		_land_dip = clampf(_fall_speed * 0.055, 0.0, 1.0)
	_was_grounded = grounded
	_fall_speed = maxf(0.0, -velocity.y)

	var travelled := Vector2(get_real_velocity().x, get_real_velocity().z).length() * delta
	if grounded and travelled > 0.001:
		_step_accum += travelled
		var stride := 1.35 if speed > walk_speed + 0.5 else 1.9
		if _step_accum >= stride:
			_step_accum = 0.0
			stepped.emit()


# --- weapon ----------------------------------------------------------------

## Screen-centre aim point, found by tracing the camera forward. The muzzle then fires
## at that point, so the ball lands where the reticle is even though it starts at the hip.
func _aim_point(distance: float) -> Vector3:
	var from := camera.global_position
	var direction := -camera.global_transform.basis.z
	_aim_query.from = from
	_aim_query.to = from + direction * distance
	var hit := get_world_3d().direct_space_state.intersect_ray(_aim_query)
	if hit.is_empty():
		return from + direction * distance
	return hit["position"]


func _shoot() -> void:
	if not alive or _fire_cooldown > 0.0 or reloading:
		return
	if ammo <= 0:
		jammed = true
		if _dry_fire_cooldown <= 0.0:
			_dry_fire_cooldown = 0.28
			_muzzle_time = 0.18
			dry_fired.emit()
		return

	_fire_cooldown = fire_interval
	ammo -= 1
	if ammo == 0:
		jammed = true

	var aim := _aim_point(shot_range)
	var origin := (
		_fp_muzzle_point.global_position
		if first_person and _fp_muzzle_point != null
		else _muzzle_point.global_position
	)
	var direction := (aim - origin).normalized()
	var stance_mult := 0.48 if stance == Stance.PRONE else (0.72 if stance == Stance.CROUCH else 1.0)
	var horiz_speed := Vector2(velocity.x, velocity.z).length()
	var counter_strafe_mult := 0.72 if (is_on_floor() and horiz_speed < 0.6) else 1.0
	var injury := 1.0 - float(health) / float(max(1, max_health))
	var spread := (scoped_spread if _scope > 0.6 else shot_spread) * stance_mult * counter_strafe_mult + injury * 0.012
	for _p in maxi(1, _pellets):
		var pellet_dir := _spread_direction(direction, spread + _bloom)
		_launch(origin, pellet_dir)
	if first_person:
		_eject_shell()
		_play_fp_weapon_anim(["fire", "shoot"])
	_bloom = minf(max_bloom, _bloom + spread_bloom * stance_mult)
	var sup_mult := 0.85 if suppressed else 1.0
	var kick := recoil_kick * stance_mult * sup_mult * lerpf(1.0, 0.65, _scope)
	_recoil += kick
	# Realistic Bodycam recoil: actual vertical climb + slight horizontal yaw kick.
	head.rotation.x = clampf(head.rotation.x + kick * 0.42, -1.38, 1.28)
	rotate_y(randf_range(-kick * 0.34, kick * 0.34))
	_muzzle_time = 0.45 if suppressed else 1.0

	fired.emit(origin, direction)
	ammo_changed.emit(ammo, magazine_size, false)


func _launch(origin: Vector3, direction: Vector3) -> void:
	var ball: Node3D = Paintball.new()
	ball.set("is_bullet", true)
	ball.set("from_player", true)
	ball.set("base_damage", shot_damage)
	ball.set("color", BALL_COLOR)
	ball.set("falloff_start", 35.0)
	ball.set("falloff_end", 90.0)
	ball.set("gravity", 2.5)
	ball.set("max_range", shot_range)
	get_parent().add_child(ball)
	ball.global_position = origin
	ball.call("launch", direction * projectile_speed, get_rid())
	ball.connect("struck", _on_ball_struck)


func _eject_shell() -> void:
	if _fp_gun == null or get_parent() == null:
		return
	while _active_shells.size() >= MAX_SHELLS:
		var oldest: Node3D = _active_shells.pop_front()
		if is_instance_valid(oldest):
			oldest.queue_free()
	if _shell_mesh == null:
		_shell_mesh = LowPoly.cylinder(0.006, 0.032, 6)
	if _shell_mat == null:
		_shell_mat = LowPoly.paint(Color("d9b24c"))
		_shell_mat.metallic = 0.75
		_shell_mat.roughness = 0.32
	var shell := MeshInstance3D.new()
	shell.mesh = _shell_mesh
	shell.material_override = _shell_mat
	shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	get_parent().add_child(shell)
	var start_pos := _fp_gun.global_position + camera.global_transform.basis.x * 0.06 - camera.global_transform.basis.z * 0.12
	shell.global_position = start_pos
	_active_shells.append(shell)
	var right_dir := camera.global_transform.basis.x * randf_range(0.55, 0.95)
	var up_dir := Vector3.UP * randf_range(0.25, 0.45)
	var end_pos := start_pos + right_dir - Vector3.UP * 0.55
	var tw := shell.create_tween()
	tw.set_parallel(true)
	tw.tween_property(shell, "global_position", start_pos + right_dir * 0.5 + up_dir, 0.14)
	tw.tween_property(shell, "rotation", Vector3(randf() * 6.0, randf() * 6.0, randf() * 6.0), 0.42)
	tw.chain().tween_property(shell, "global_position", end_pos, 0.28)
	tw.chain().tween_callback(shell.queue_free)


func _on_ball_struck(
	_position: Vector3, _normal: Vector3, target: Object, headshot: bool
) -> void:
	if target is Node and (target as Node).is_in_group("enemy"):
		tagged.emit()
		hit_confirmed.emit(headshot)


func _start_reload() -> void:
	if reloading or ammo >= magazine_size or not alive:
		return
	reloading = true
	_reload_left = reload_time
	ammo_changed.emit(ammo, magazine_size, true)


func _tick_reload(delta: float) -> void:
	if not reloading:
		return
	_reload_left -= delta
	if _reload_left <= 0.0:
		reloading = false
		jammed = false
		ammo = magazine_size
		ammo_changed.emit(ammo, magazine_size, false)


## Spread is applied in the direction's own tangent plane, so shots pattern in a cone
## instead of skewing toward one world axis.
func _spread_direction(direction: Vector3, spread: float) -> Vector3:
	if spread <= 0.0:
		return direction
	var basis := Basis.looking_at(direction, Vector3.UP)
	return (basis * Vector3(
		randf_range(-spread, spread),
		randf_range(-spread, spread),
		-1.0
	)).normalized()


func _tick_weapon(delta: float) -> void:
	_recoil = lerpf(_recoil, 0.0, 1.0 - exp(-recoil_recovery * delta))
	_bloom = maxf(0.0, _bloom - delta * 0.075)
	_muzzle_time = maxf(0.0, _muzzle_time - delta * 15.0)
	_land_dip = maxf(0.0, _land_dip - delta * 4.5)
	_sway_time += delta
	_turn_sway = _turn_sway.lerp(Vector2.ZERO, 1.0 - exp(-10.0 * delta))

	var injury := 1.0 - float(health) / float(max(1, max_health))
	var shake_pitch := sin(_sway_time * 3.1) * (0.002 + injury * 0.016) + sin(_sway_time * 13.7) * injury * 0.009
	var shake_roll := cos(_sway_time * 2.4) * (0.003 + injury * 0.022)
	var roll_tilt := 0.0
	if _roll_time > 0.0:
		var phase := 1.0 - (_roll_time / ROLL_DURATION)
		roll_tilt = sin(phase * PI) * 0.42 * _roll_side

	# Tactical Q/E peek: lean camera + cant weapon at an angle with wall-clip check.
	var peek_target := 0.0
	if alive and _roll_time <= 0.0 and not ui_open:
		var left_p := InputMap.has_action("peek_left") and Input.is_action_pressed("peek_left")
		var right_p := InputMap.has_action("peek_right") and Input.is_action_pressed("peek_right")
		if left_p and not right_p:
			peek_target = -1.0
		elif right_p and not left_p:
			peek_target = 1.0
	if absf(peek_target) > 0.01:
		var center := global_position + Vector3.UP * head.position.y
		var side_dir := global_transform.basis.x * peek_target
		_peek_query.from = center
		_peek_query.to = center + side_dir * 0.55
		var phit := get_world_3d().direct_space_state.intersect_ray(_peek_query)
		if not phit.is_empty():
			var dist := center.distance_to(phit["position"])
			peek_target *= clampf((dist - 0.16) / 0.39, 0.0, 1.0)
	_peek = lerpf(_peek, peek_target, 1.0 - exp(-11.0 * delta))
	head.position.x = _peek * 0.42

	_camera_roll = lerpf(_camera_roll, roll_tilt + shake_roll - _peek * 0.19, 1.0 - exp(-12.0 * delta))
	camera.rotation.z = _camera_roll

	# Aim is held, not toggled: releasing RMB drops you back to the wide view.
	var want := 1.0 if alive and not reloading and Input.is_action_pressed("aim") else 0.0
	_scope = move_toward(_scope, want, delta * 7.0)

	_aim_lag = _aim_lag.lerp(Vector2.ZERO, 1.0 - exp(-9.0 * delta))
	if _scope > 0.25:
		_free_aim = _free_aim.lerp(Vector2.ZERO, 1.0 - exp(-12.0 * delta))

	if first_person:
		if _scoped:
			_scoped = false
			scoped_changed.emit(false)
		if _rig != null:
			_rig.visible = false
		if _fp_viewmodel != null:
			_fp_viewmodel.visible = alive
			var move_speed := Vector2(velocity.x, velocity.z).length()
			var bob_amp := clampf(move_speed / walk_speed, 0.0, 1.0) * (1.0 - _scope * 0.75) * 0.012
			var bob := Vector3(sin(_walk) * bob_amp, absf(cos(_walk)) * bob_amp * 0.9, 0.0)
			var ospec: Dictionary = AKVariants.OPTIC_SPECS.get(optic, AKVariants.OPTIC_SPECS[AKVariants.Optic.IRON])
			var ads_pos := Vector3(0.0, float(ospec["ads_y"]), -0.26)
			var base_pos := FP_HIP_POS.lerp(ads_pos, _scope)
			var lag_offset := Vector3(-(_aim_lag.x + _free_aim.x) * 0.14, (_aim_lag.y + _free_aim.y) * 0.12, 0.0)
			var sway_scale := lerpf(1.0, 0.25, _scope)
			var sway_offset := Vector3(_turn_sway.x * sway_scale, _turn_sway.y * sway_scale, 0.0)
			var reload_pos := Vector3.ZERO
			var reload_rot := Vector3.ZERO
			if reloading:
				var t := clampf(1.0 - (_reload_left / maxf(0.05, reload_time)), 0.0, 1.0)
				if t < 0.35:
					var u := t / 0.35
					reload_pos = Vector3(-0.04, -0.075, 0.03) * u
					reload_rot = Vector3(-0.34, 0.18, 0.52) * u
				elif t < 0.72:
					var bump := sin(clampf((t - 0.45) / 0.22, 0.0, 1.0) * PI)
					reload_pos = Vector3(-0.04, -0.075 + bump * 0.04, 0.03)
					reload_rot = Vector3(-0.34 + bump * 0.14, 0.18, 0.52)
				else:
					var u := (t - 0.72) / 0.28
					var rack := sin(clampf((t - 0.74) / 0.16, 0.0, 1.0) * PI)
					reload_pos = Vector3(-0.04, -0.075, 0.03).lerp(Vector3.ZERO, u) + Vector3(0.015 * rack, 0.0, 0.055 * rack)
					reload_rot = Vector3(-0.34, 0.18, 0.52).lerp(Vector3.ZERO, u) + Vector3(0.10 * rack, 0.0, -0.22 * rack)
			_fp_viewmodel.position = base_pos + bob + lag_offset + sway_offset + reload_pos + Vector3(_peek * 0.035, -_land_dip * 0.02, _muzzle_time * 0.045)
			_fp_viewmodel.rotation.x = _muzzle_time * 0.075 + (_aim_lag.y + _free_aim.y) * 0.85 + reload_rot.x
			_fp_viewmodel.rotation.y = (_aim_lag.x + _free_aim.x) * 0.95 + reload_rot.y
			_fp_viewmodel.rotation.z = -_peek * 0.32 + reload_rot.z
		var ospec_fov: Dictionary = AKVariants.OPTIC_SPECS.get(optic, AKVariants.OPTIC_SPECS[AKVariants.Optic.IRON])
		camera.fov = lerpf(CAMERA_FOV, float(ospec_fov["ads_fov"]), _scope)
		var show_reticle := alive and _scope > 0.72 and optic != AKVariants.Optic.IRON
		if show_reticle != _ads_reticle_shown:
			_ads_reticle_shown = show_reticle
			ads_optic_changed.emit(_ads_reticle_shown, optic)
		spring.spring_length = 0.0
		spring.position = Vector3(0.0, 0.08 - _land_dip * 0.05, 0.0)
		spring.rotation.x = _recoil + shake_pitch
		if _fp_muzzle_flash != null:
			_fp_muzzle_flash.visible = _muzzle_time > 0.0
			_fp_muzzle_flash.scale = Vector3.ONE * (0.45 + _muzzle_time * 0.85)
		if _muzzle_flash != null:
			_muzzle_flash.visible = false
		return

	if _fp_viewmodel != null:
		_fp_viewmodel.visible = false
	if _scope > 0.55 and not _scoped:
		_scoped = true
		scoped_changed.emit(true)
	elif _scope <= 0.55 and _scoped:
		_scoped = false
		scoped_changed.emit(false)

	# Deep in the scope the shoulder sits in the frame edge and reads as clutter.
	if _rig != null:
		_rig.visible = _scope < 0.65

	camera.fov = lerpf(CAMERA_FOV, SCOPE_FOV, _scope)
	spring.spring_length = lerpf(SPRING_LENGTH, SPRING_SCOPE_LENGTH, _scope)
	# The landing dip rides the arm, not the camera: SpringArm3D owns the camera's
	# position, and assigning it here would teleport the camera back to the shoulder.
	spring.position = (
		SPRING_OFFSET.lerp(SPRING_SCOPE_OFFSET, _scope) + Vector3(0.0, -_land_dip * 0.05, 0.0)
	)
	# Recoil rotates the arm, and the camera rides the arm, so the view climbs.
	spring.rotation.x = _recoil + shake_pitch

	if _gun != null:
		_gun.position.z = _gun_rest_z + _muzzle_time * 0.05
		_gun.rotation.x = -ARM_REST_R + _muzzle_time * 0.1
	if _muzzle_flash != null:
		_muzzle_flash.visible = _muzzle_time > 0.0
		_muzzle_flash.scale = Vector3.ONE * (0.5 + _muzzle_time * 0.9)


# --- damage ----------------------------------------------------------------

func take_damage(amount: int, _at: Vector3 = Vector3.ZERO) -> void:
	if not alive:
		return
	health = maxi(0, health - amount)
	_hit_flash = 1.0
	health_changed.emit(health, max_health)
	hurt.emit()
	if health == 0:
		alive = false
		velocity = Vector3.ZERO
		died.emit()


## Bullets ask for this to work out whether the hit was a head hit.
func hit_multiplier_at(at: Vector3) -> float:
	return 2.0 if at.y - global_position.y > head.position.y - 0.1 else 1.0


func heal(amount: int) -> void:
	if not alive:
		return
	health = mini(max_health, health + amount)
	health_changed.emit(health, max_health)


# --- figure ----------------------------------------------------------------

## No skeleton: the limbs are pivots on a rig, same trick as the runner.
func _build_figure() -> void:
	_rig = Node3D.new()
	_rig.name = "Rig"
	add_child(_rig)

	var cloth := _material(Color("455059"))
	var vest := _material(Color("343c36"))
	var pouch := _material(Color("282e29"))
	var dark := _material(Color("24292e"))
	var boot := _material(Color("1c2024"))
	var glove := _material(Color("2e3338"))
	var helmet := _material(Color("434a42"))
	var accent := _material(Color("687066"))
	var steel := _material(Color("494f54"))
	var wood := _material(Color("6e472b"))
	var visor := _visor_material()

	# Legs pivot at the hip. Boots reach the ground at y = 0.
	_leg_l = _pivot(_rig, Vector3(-0.18, 0.86, 0.0))
	_leg_r = _pivot(_rig, Vector3(0.18, 0.86, 0.0))
	for leg in [_leg_l, _leg_r]:
		_part(leg, Vector3(0.26, 0.68, 0.3), cloth, Vector3(0.0, -0.36, 0.0))
		_part(leg, Vector3(0.2, 0.16, 0.06), dark, Vector3(0.0, -0.38, -0.17))
		_part(leg, Vector3(0.3, 0.16, 0.42), boot, Vector3(0.0, -0.78, -0.04))

	_part(_rig, Vector3(0.6, 0.2, 0.36), cloth, Vector3(0.0, 0.9, 0.0))
	_part(_rig, Vector3(0.66, 0.08, 0.4), dark, Vector3(0.0, 1.0, 0.0))

	# Torso: body, vest, pouches, small pack. -Z is the figure's front.
	_torso = _pivot(_rig, Vector3(0.0, 1.02, 0.0))
	_part(_torso, Vector3(0.64, 0.52, 0.38), cloth, Vector3(0.0, 0.22, 0.0))
	_part(_torso, Vector3(0.7, 0.4, 0.44), vest, Vector3(0.0, 0.22, 0.0))
	for x in [-0.2, 0.0, 0.2]:
		_part(_torso, Vector3(0.14, 0.16, 0.07), pouch, Vector3(x, 0.12, -0.235))
	_part(_torso, Vector3(0.42, 0.42, 0.2), cloth, Vector3(0.0, 0.26, 0.28))
	_part(_torso, Vector3(0.08, 0.3, 0.02), accent, Vector3(-0.28, 0.24, -0.225))
	_part(_torso, Vector3(0.08, 0.3, 0.02), accent, Vector3(0.28, 0.24, -0.225))

	_sphere(_torso, 0.15, vest, Vector3(-0.42, 0.4, 0.0), Vector3(1.0, 0.85, 1.0))
	_sphere(_torso, 0.15, vest, Vector3(0.42, 0.4, 0.0), Vector3(1.0, 0.85, 1.0))

	_arm_l = _pivot(_torso, Vector3(-0.42, 0.38, 0.0))
	_arm_r = _pivot(_torso, Vector3(0.42, 0.38, 0.0))
	_arm_l.rotation.z = 0.3
	_arm_r.rotation.z = -0.34
	_arm_l.rotation.x = ARM_REST_L
	_arm_r.rotation.x = ARM_REST_R
	for arm in [_arm_l, _arm_r]:
		_part(arm, Vector3(0.17, 0.4, 0.19), cloth, Vector3(0.0, -0.2, 0.0))
		_part(arm, Vector3(0.16, 0.08, 0.18), dark, Vector3(0.0, -0.4, 0.0))
		_part(arm, Vector3(0.15, 0.3, 0.17), cloth, Vector3(0.0, -0.55, 0.0))
		_part(arm, Vector3(0.17, 0.15, 0.19), glove, Vector3(0.0, -0.74, 0.0))

	# Head: helmet, goggles, breather. No face, no insignia.
	_head_rig = _pivot(_torso, Vector3(0.0, 0.48, 0.0))
	_part(_head_rig, Vector3(0.2, 0.1, 0.2), dark, Vector3.ZERO)
	_part(_head_rig, Vector3(0.3, 0.24, 0.28), dark, Vector3(0.0, 0.11, 0.0))
	_sphere(_head_rig, 0.24, helmet, Vector3(0.0, 0.18, 0.0), Vector3(1.12, 0.96, 1.12))
	_part(_head_rig, Vector3(0.3, 0.1, 0.05), visor, Vector3(0.0, 0.14, -0.165))
	_part(_head_rig, Vector3(0.12, 0.07, 0.07), dark, Vector3(0.0, 0.03, -0.17))

	# AK rifle in the right hand (3P rig), built from AKVariants.
	_gun = _pivot(_arm_r, Vector3(0.0, -0.7, 0.0))
	_gun.rotation.x = -ARM_REST_R
	_gun.rotation.z = 0.34
	_gun.position += Vector3(-0.1, 0.05, 0.0)
	_gun.scale = Vector3.ONE * 1.12
	_gun_rest_z = _gun.position.z

	var res: Dictionary = AKVariants.build_mesh(_gun, weapon_variant)
	_muzzle_point = res["muzzle"]
	_muzzle_flash = res["flash"]
	_tp_suppressor = res.get("suppressor", null)


## First-person viewmodel: gloved forearm + active AK variant in the bottom-right corner.
func _build_fp_viewmodel() -> void:
	_fp_viewmodel = Node3D.new()
	_fp_viewmodel.name = "FPViewmodel"
	_fp_viewmodel.position = FP_HIP_POS
	camera.add_child(_fp_viewmodel)

	_fp_gun = Node3D.new()
	_fp_gun.scale = Vector3.ONE * 0.82
	_fp_viewmodel.add_child(_fp_gun)
	var fp_res: Dictionary = AKVariants.build_mesh(_fp_gun, weapon_variant)
	_fp_muzzle_point = fp_res["muzzle"]
	_fp_muzzle_flash = fp_res["flash"]
	_fp_suppressor = fp_res.get("suppressor", null)
	_fp_anim_player = fp_res.get("anim_player", null)
	if not bool(fp_res.get("has_baked_arms", false)):
		_attach_fp_hands(_fp_gun)


func _attach_fp_hands(parent: Node3D) -> void:
	var skin := LowPoly.paint(Color("c99872"))
	var glove := LowPoly.paint(Color("34393e"))
	# Right gloved hand + forearm gripping the pistol grip.
	_part(parent, Vector3(0.085, 0.095, 0.11), glove, Vector3(0.02, -0.07, 0.01), Vector3(0.22, 0.0, 0.0))
	_part(parent, Vector3(0.095, 0.10, 0.34), skin, Vector3(0.07, -0.14, 0.22), Vector3(0.35, -0.22, 0.0))
	# Left support hand under the handguard.
	_part(parent, Vector3(0.088, 0.08, 0.11), glove, Vector3(-0.025, 0.005, -0.39))


func _tick_rig(delta: float) -> void:
	if _rig == null:
		return

	if _hit_flash > 0.0:
		_hit_flash = maxf(0.0, _hit_flash - delta * 8.0)
	for material in _materials:
		material.emission_enabled = _hit_flash > 0.0
		# A short white-hot flick, not a full-body repaint: an emission strong enough to
		# read at all will otherwise wash the whole colour scheme out.
		material.emission = Color(1.0, 0.86, 0.72) * _hit_flash
		material.emission_energy_multiplier = 1.1 * _hit_flash

	if not alive:
		_fall = minf(1.0, _fall + delta * 2.4)
		_rig.rotation.x = _fall * 1.45
		_rig.position.y = _fall * 0.22
		var limp := 1.0 - exp(-5.0 * delta)
		_arm_l.rotation.x = lerpf(_arm_l.rotation.x, -0.2, limp)
		_arm_r.rotation.x = lerpf(_arm_r.rotation.x, -0.15, limp)
		_leg_l.rotation.x = lerpf(_leg_l.rotation.x, 0.1, limp)
		_leg_r.rotation.x = lerpf(_leg_r.rotation.x, 0.1, limp)
		return

	var speed := Vector2(velocity.x, velocity.z).length()
	var settle := 1.0 - exp(-10.0 * delta)

	if not is_on_floor():
		# Tuck the legs in the air: it reads as a jump without a skeleton.
		_leg_l.rotation.x = lerpf(_leg_l.rotation.x, 0.55, settle)
		_leg_r.rotation.x = lerpf(_leg_r.rotation.x, -0.35, settle)
		_rig.position.y = lerpf(_rig.position.y, 0.04, settle)
	elif speed > 0.3:
		_walk += delta * speed * 3.0
		var swing := sin(_walk) * 0.62 * clampf(speed / walk_speed, 0.5, 1.4)
		_leg_l.rotation.x = swing
		_leg_r.rotation.x = -swing
		_arm_l.rotation.x = ARM_REST_L - swing * 0.16
		_arm_r.rotation.x = ARM_REST_R + swing * 0.08
		_rig.position.y = absf(cos(_walk)) * 0.04
	else:
		_leg_l.rotation.x = lerpf(_leg_l.rotation.x, 0.0, settle)
		_leg_r.rotation.x = lerpf(_leg_r.rotation.x, 0.0, settle)
		_arm_l.rotation.x = lerpf(_arm_l.rotation.x, ARM_REST_L, settle)
		_arm_r.rotation.x = lerpf(_arm_r.rotation.x, ARM_REST_R, settle)
		_rig.position.y = lerpf(_rig.position.y, 0.0, settle)

	# Lean into a sprint, straighten when aiming, lower/tuck for crouch, prone, or combat roll.
	var stance_drop := -0.68 if stance == Stance.PRONE else (-0.32 if stance == Stance.CROUCH else 0.0)
	var stance_pitch := -1.35 if stance == Stance.PRONE else (0.18 if stance == Stance.CROUCH else 0.0)
	if _roll_time > 0.0:
		var phase := 1.0 - (_roll_time / ROLL_DURATION)
		_rig.rotation.x = phase * TAU * 0.5
		_rig.position.y = 0.25
	else:
		_rig.rotation.x = lerpf(_rig.rotation.x, stance_pitch, settle)
		_rig.position.y = lerpf(_rig.position.y, stance_drop + (absf(cos(_walk)) * 0.04 if speed > 0.3 and is_on_floor() else 0.0), settle)
	var lean := clampf(speed / sprint_speed, 0.0, 1.0) * 0.12 * (1.0 - _scope)
	_torso.rotation.x = lerpf(_torso.rotation.x, lean, settle)
	_torso.rotation.y = lerpf(_torso.rotation.y, -_scope * 0.28, settle)
	_head_rig.rotation.y = lerpf(_head_rig.rotation.y, _scope * 0.24, settle)


# --- figure helpers --------------------------------------------------------

func _material(color: Color) -> StandardMaterial3D:
	var material: StandardMaterial3D = LowPoly.paint(color).duplicate()
	material.emission_enabled = false
	_materials.append(material)
	return material


func _visor_material() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("123238")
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
	material.emission_energy_multiplier = 2.0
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
