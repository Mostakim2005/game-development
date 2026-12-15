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

## Layers: 1 world, 2 player, 4 enemy.
const HIT_MASK := 7

var is_bullet := true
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


## Call after adding to the tree: `_ready` builds the mesh first.
func launch(initial_velocity: Vector3, shooter: RID) -> void:
	velocity = initial_velocity
	_shooter_rid = shooter
	_life = lifetime
	_orient_to_velocity()


func _ready() -> void:
	add_to_group("paintball")
	_life = lifetime

	var visual := MeshInstance3D.new()
	if is_bullet:
		visual.mesh = LowPoly.box(Vector3(0.018, 0.018, 0.55))
		var tracer := StandardMaterial3D.new()
		tracer.albedo_color = color
		tracer.emission_enabled = true
		tracer.emission = color
		tracer.emission_energy_multiplier = 2.2
		tracer.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		visual.material_override = tracer
	else:
		visual.mesh = LowPoly.sphere(0.055, 6, 3)
		var paint := (LowPoly.paint(color) as StandardMaterial3D).duplicate() as StandardMaterial3D
		paint.emission_enabled = true
		paint.emission = color
		paint.emission_energy_multiplier = 0.8
		visual.material_override = paint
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

	var query := PhysicsRayQueryParameters3D.create(from, to, HIT_MASK)
	if _shooter_rid.is_valid():
		query.exclude = [_shooter_rid]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)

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

	if target != null and target.has_method("take_damage"):
		var amount := base_damage * _falloff()
		if headshot:
			amount *= headshot_multiplier
		target.call("take_damage", int(round(amount)), point)

	if is_bullet:
		_bullet_impact(point, normal, target)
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

	var hit_actor := target != null and (target.is_in_group("enemy") or target.is_in_group("player"))
	var fx := Node3D.new()
	host.add_child(fx)
	fx.global_position = at + normal * 0.012
	fx.global_transform.basis = _tangent_basis(normal)

	if not hit_actor:
		var hole := MeshInstance3D.new()
		hole.mesh = LowPoly.box(Vector3(0.065, 0.012, 0.065))
		hole.material_override = LowPoly.paint(Color("1c1f22"))
		hole.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		fx.add_child(hole)

		var tween := fx.create_tween()
		tween.tween_interval(7.5)
		tween.tween_property(fx, "scale", Vector3.ONE * 0.01, 0.35)
		tween.tween_callback(fx.queue_free)
	else:
		var tween := fx.create_tween()
		tween.tween_interval(0.2)
		tween.tween_callback(fx.queue_free)

	# Brief spark burst (3 tiny unshaded cubes) that scatter outward.
	var spark_mat := StandardMaterial3D.new()
	spark_mat.albedo_color = Color("ffcf6e")
	spark_mat.emission_enabled = true
	spark_mat.emission = Color("ff9f32")
	spark_mat.emission_energy_multiplier = 2.4
	spark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	var rng := RandomNumberGenerator.new()
	rng.randomize()
	for _i in 3:
		var spark := MeshInstance3D.new()
		spark.mesh = LowPoly.box(Vector3(0.025, 0.025, 0.025))
		spark.material_override = spark_mat
		spark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		fx.add_child(spark)
		var out_dir := Vector3(
			rng.randf_range(-0.35, 0.35),
			rng.randf_range(0.18, 0.45),
			rng.randf_range(-0.35, 0.35)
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

	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var paint := LowPoly.paint(PAINT_COLORS[rng.randi() % PAINT_COLORS.size()])

	for _index in 4:
		var blob := MeshInstance3D.new()
		blob.mesh = LowPoly.sphere(rng.randf_range(0.055, 0.12), 6, 3)
		blob.material_override = paint
		blob.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var radius := rng.randf_range(0.0, 0.15)
		var angle := rng.randf() * TAU
		blob.position = Vector3(cos(angle) * radius, 0.0, sin(angle) * radius)
		blob.scale = Vector3(1.0, rng.randf_range(0.2, 0.34), 1.0)
		splat.add_child(blob)

	var tween := splat.create_tween()
	tween.tween_interval(rng.randf_range(6.0, 9.0))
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
