extends Node3D
## Travelling projectile for both the player's AK-74 and the runner.
##
## Sweeps a ray along its path every physics tick so high-velocity 5.45mm bullets
## (450 m/s) never tunnel through thin cover, while preserving drop, lead, and falloff.
## Keeps `is_bullet = false` fallback for paintball mode if ever needed.

signal struck(position: Vector3, normal: Vector3, target: Object, headshot: bool)

const LowPoly := preload("res://scripts/lowpoly.gd")

const PAINT_COLORS := [
	Color("f2912b"), Color("e8473f"), Color("3fb6e8"), Color("6fe08a"), Color("f2c230")
]

## Layers: 1 world, 2 player, 4 enemy, 8 ally.
const HIT_MASK := 15
const MAX_ACTIVE_HOLES := 32

static var _tracer_mesh: Mesh
static var _tracer_mats: Dictionary = {}
static var _splat_mesh: Mesh
static var _hole_mesh: Mesh
static var _hole_mat: StandardMaterial3D
static var _spark_mesh: Mesh
static var _spark_mat: StandardMaterial3D
static var _active_holes: Array[Node3D] = []

var is_bullet := true
var from_player := false
var velocity := Vector3.ZERO
var base_damage := 18
var headshot_multiplier := 2.0
var falloff_start := 35.0
var falloff_end := 90.0
var minimum_damage_scale := 0.55
var gravity := 2.5
var max_range := 180.0
var lifetime := 3.0
var color := Color("ffd87a")

var _shooter_rid := RID()
var _travelled := 0.0
var _life := 0.0
var _ray_query: PhysicsRayQueryParameters3D
var _penetrations := 0


static func _get_tracer_mesh() -> Mesh:
	if _tracer_mesh == null:
		_tracer_mesh = LowPoly.box(Vector3(0.018, 0.018, 0.55))
	return _tracer_mesh


static func _get_tracer_mat(col: Color) -> StandardMaterial3D:
	var key := col.to_rgba32()
	if _tracer_mats.has(key):
		return _tracer_mats[key]
	var tracer := StandardMaterial3D.new()
	tracer.albedo_color = col
	tracer.emission_enabled = true
	tracer.emission = col
	tracer.emission_energy_multiplier = 2.2
	tracer.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_tracer_mats[key] = tracer
	return tracer


static func _get_splat_mesh() -> Mesh:
	if _splat_mesh == null:
		_splat_mesh = LowPoly.sphere(0.055, 6, 3)
	return _splat_mesh


static func _get_hole_mesh() -> Mesh:
	if _hole_mesh == null:
		_hole_mesh = LowPoly.box(Vector3(0.065, 0.012, 0.065))
	return _hole_mesh


static func _get_hole_mat() -> StandardMaterial3D:
	if _hole_mat == null:
		_hole_mat = LowPoly.paint(Color("1c1f22"))
	return _hole_mat


static func _get_spark_mesh() -> Mesh:
	if _spark_mesh == null:
		_spark_mesh = LowPoly.box(Vector3(0.025, 0.025, 0.025))
	return _spark_mesh


static func _get_spark_mat() -> StandardMaterial3D:
	if _spark_mat == null:
		_spark_mat = StandardMaterial3D.new()
		_spark_mat.albedo_color = Color("ffcf6e")
		_spark_mat.emission_enabled = true
		_spark_mat.emission = Color("ff9f32")
		_spark_mat.emission_energy_multiplier = 2.4
		_spark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return _spark_mat


## Call after adding to the tree: `_ready` builds the mesh first.
func launch(initial_velocity: Vector3, shooter: RID) -> void:
	velocity = initial_velocity
	_shooter_rid = shooter
	_life = lifetime
	if _ray_query != null:
		_ray_query.exclude = [_shooter_rid] if _shooter_rid.is_valid() else []
	_orient_to_velocity()


func _ready() -> void:
	add_to_group("paintball")
	_life = lifetime
	_ray_query = PhysicsRayQueryParameters3D.create(Vector3.ZERO, Vector3.ZERO, HIT_MASK)
	if _shooter_rid.is_valid():
		_ray_query.exclude = [_shooter_rid]

	var visual := MeshInstance3D.new()
	if is_bullet:
		visual.mesh = _get_tracer_mesh()
		visual.material_override = _get_tracer_mat(color)
	else:
		visual.mesh = _get_splat_mesh()
		visual.material_override = _get_tracer_mat(color)
	visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(visual)
	_orient_to_velocity()


func _physics_process(delta: float) -> void:
	_life -= delta
	if _life <= 0.0:
		queue_free()
		return

	velocity.y -= gravity * delta
	var from := global_position
	var to := from + velocity * delta

	_ray_query.from = from
	_ray_query.to = to
	var hit := get_world_3d().direct_space_state.intersect_ray(_ray_query)

	if hit.is_empty():
		global_position = to
		_orient_to_velocity()
		_travelled += from.distance_to(to)
		if _travelled >= max_range:
			queue_free()
		return

	_strike(hit["position"], hit["normal"], hit["collider"])


func _orient_to_velocity() -> void:
	if velocity.length_squared() > 0.01:
		var dir := velocity.normalized()
		var up := Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.98 else Vector3.RIGHT
		global_transform.basis = Basis.looking_at(dir, up)


func _strike(point: Vector3, normal: Vector3, collider: Object) -> void:
	var target := collider as Node
	var headshot := false
	if target != null and target.has_method("hit_multiplier_at"):
		headshot = float(target.call("hit_multiplier_at", point)) > 1.0

	if target != null and (target.has_method("take_damage_from") or target.has_method("take_damage")):
		var amount := base_damage * _falloff()
		if headshot:
			amount *= headshot_multiplier
		if target.has_method("take_damage_from"):
			target.call("take_damage_from", int(round(amount)), point, from_player)
		else:
			target.call("take_damage", int(round(amount)), point)

	if is_bullet:
		_bullet_impact(point, normal, target)
		# Surface-tag wallbang penetration (M6): thin wood / thin metal.
		if _penetrations < 1 and target != null and target.has_meta("surface"):
			var surf := str(target.get_meta("surface"))
			if surf == "wood" or surf == "thin_metal":
				_penetrations += 1
				base_damage = maxi(4, int(round(float(base_damage) * (0.60 if surf == "wood" else 0.50))))
				var dir := velocity.normalized()
				global_position = point + dir * 0.48
				_travelled += 0.48
				return
	else:
		_splat(point, normal, target)
	struck.emit(point, normal, collider, headshot)
	queue_free()


func _falloff() -> float:
	if _travelled <= falloff_start:
		return 1.0
	var span := maxf(0.01, falloff_end - falloff_start)
	var t := clampf((_travelled - falloff_start) / span, 0.0, 1.0)
	return lerpf(1.0, minimum_damage_scale, t)


## Crisp bullet-hole chip on static surfaces + brief spark burst.
func _bullet_impact(at: Vector3, normal: Vector3, target: Node) -> void:
	var host: Node = target if target is Node3D else get_tree().current_scene
	if host == null:
		host = get_parent()
	if host == null:
		return

	var hit_actor := target != null and (target.is_in_group("enemy") or target.is_in_group("player") or target.is_in_group("ally"))
	var fx := Node3D.new()
	host.add_child(fx)
	fx.global_position = at + normal * 0.012
	fx.global_transform.basis = _tangent_basis(normal)

	if not hit_actor:
		while _active_holes.size() >= MAX_ACTIVE_HOLES:
			var oldest: Node3D = _active_holes.pop_front()
			if is_instance_valid(oldest):
				oldest.queue_free()
		var hole := MeshInstance3D.new()
		hole.mesh = _get_hole_mesh()
		hole.material_override = _get_hole_mat()
		hole.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		fx.add_child(hole)
		_active_holes.append(fx)

		var tween := fx.create_tween()
		tween.tween_interval(7.5)
		tween.tween_property(fx, "scale", Vector3.ONE * 0.01, 0.35)
		tween.tween_callback(fx.queue_free)
	else:
		var tween := fx.create_tween()
		tween.tween_interval(0.2)
		tween.tween_callback(fx.queue_free)

	# Brief spark burst (3 tiny unshaded cubes) sharing cached mesh & material.
	var spark_mesh := _get_spark_mesh()
	var spark_mat := _get_spark_mat()
	for _i in 3:
		var spark := MeshInstance3D.new()
		spark.mesh = spark_mesh
		spark.material_override = spark_mat
		spark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		fx.add_child(spark)
		var out_dir := Vector3(
			randf_range(-0.35, 0.35),
			randf_range(0.18, 0.45),
			randf_range(-0.35, 0.35)
		)
		var st := spark.create_tween()
		st.set_parallel(true)
		st.tween_property(spark, "position", out_dir, 0.14)
		st.tween_property(spark, "scale", Vector3.ONE * 0.05, 0.14)
		st.chain().tween_callback(spark.queue_free)


func _splat(at: Vector3, normal: Vector3, target: Node) -> void:
	var host: Node = target if target is Node3D else get_tree().current_scene
	if host == null:
		host = get_parent()
	if host == null:
		return

	var splat := Node3D.new()
	host.add_child(splat)
	splat.global_position = at + normal * 0.012
	splat.global_transform.basis = _tangent_basis(normal)

	var paint := LowPoly.paint(PAINT_COLORS[randi() % PAINT_COLORS.size()])
	var blob_mesh := _get_splat_mesh()

	for _index in 4:
		var blob := MeshInstance3D.new()
		blob.mesh = blob_mesh
		blob.material_override = paint
		blob.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var radius := randf_range(0.0, 0.15)
		var angle := randf() * TAU
		var s := randf_range(1.0, 2.1)
		blob.position = Vector3(cos(angle) * radius, 0.0, sin(angle) * radius)
		blob.scale = Vector3(s, s * randf_range(0.2, 0.34), s)
		splat.add_child(blob)

	var tween := splat.create_tween()
	tween.tween_interval(randf_range(6.0, 9.0))
	tween.tween_property(splat, "scale", Vector3.ONE * 0.01, 0.5)
	tween.tween_callback(splat.queue_free)


func _tangent_basis(normal: Vector3) -> Basis:
	var up := normal.normalized()
	if up.length_squared() < 0.5:
		up = Vector3.UP
	var seed := Vector3.RIGHT if absf(up.dot(Vector3.RIGHT)) < 0.9 else Vector3.FORWARD
	var x_axis := (seed - up * seed.dot(up)).normalized()
	var z_axis := x_axis.cross(up).normalized()
	var spin := randf() * TAU
	var x_spun := x_axis * cos(spin) + z_axis * sin(spin)
	var z_spun := -x_axis * sin(spin) + z_axis * cos(spin)
	return Basis(x_spun, up, z_spun)
