extends StaticBody3D
## 3-state destructible tactical cover (wooden crates) and explosive hazard barrels.
## Uses shared static LowPoly meshes & materials (zero per-hit mesh/material allocations)
## and fake-volumetric sphere smoke/fireballs for Vega 7 / Tier 0-1 performance.

const LowPoly := preload("res://scripts/lowpoly.gd")

const BLAST_RADIUS := 5.5
const BLAST_MAX_DAMAGE := 75

static var _chip_mesh: Mesh
static var _fire_mesh: Mesh
static var _fire_mat: StandardMaterial3D
static var _smoke_mat: StandardMaterial3D

var kind := "crate"  # "crate" or "barrel"
var max_health := 45
var health := 45
var state := 0  # 0 = Intact, 1 = Damaged, 2 = Destroyed

var _collider: CollisionShape3D
var _intact_node: Node3D
var _damaged_node: Node3D
var _rubble_node: Node3D


func _ready() -> void:
	add_to_group("destructible_prop")
	collision_layer = 1
	collision_mask = 0
	if kind == "barrel":
		max_health = 35
		set_meta("surface", "thin_metal")
	else:
		max_health = 45
		set_meta("surface", "wood")
	health = max_health
	_build_visuals()


func _build_visuals() -> void:
	_collider = CollisionShape3D.new()
	if kind == "barrel":
		var cyl := CylinderShape3D.new()
		cyl.radius = 0.34
		cyl.height = 1.05
		_collider.shape = cyl
		_collider.position = Vector3(0.0, 0.525, 0.0)
	else:
		var box := BoxShape3D.new()
		box.size = Vector3(1.02, 1.02, 1.02)
		_collider.shape = box
		_collider.position = Vector3(0.0, 0.51, 0.0)
	add_child(_collider)

	_intact_node = Node3D.new()
	_damaged_node = Node3D.new()
	_rubble_node = Node3D.new()
	_damaged_node.visible = false
	_rubble_node.visible = false
	add_child(_intact_node)
	add_child(_damaged_node)
	add_child(_rubble_node)

	if kind == "barrel":
		var red := LowPoly.paint(Color("b83227"))
		var stripe := LowPoly.paint(Color("e6b83a"))
		var dark := LowPoly.paint(Color("26292e"))
		# Intact barrel
		_add_mesh(_intact_node, LowPoly.cylinder(0.33, 1.02, 10), red, Vector3(0.0, 0.51, 0.0))
		_add_mesh(_intact_node, LowPoly.cylinder(0.345, 0.14, 10), stripe, Vector3(0.0, 0.52, 0.0))
		# Damaged / dented barrel
		_add_mesh(_damaged_node, LowPoly.cylinder(0.31, 0.96, 8), red, Vector3(0.0, 0.48, 0.0), Vector3(0.06, 0.0, -0.05))
		_add_mesh(_damaged_node, LowPoly.cylinder(0.33, 0.12, 8), stripe, Vector3(0.0, 0.48, 0.0), Vector3(0.06, 0.0, -0.05))
		# Destroyed scorch crater
		_add_mesh(_rubble_node, LowPoly.cylinder(0.95, 0.025, 10), dark, Vector3(0.0, 0.015, 0.0), Vector3.ZERO, false)
	else:
		var wood := LowPoly.paint(Color("9e7d52"))
		var wood_dark := LowPoly.paint(Color("7d603c"))
		# Intact crate
		_add_mesh(_intact_node, LowPoly.box(Vector3(1.02, 1.02, 1.02)), wood, Vector3(0.0, 0.51, 0.0))
		_add_mesh(_intact_node, LowPoly.box(Vector3(1.06, 0.12, 1.06)), wood_dark, Vector3(0.0, 0.12, 0.0))
		_add_mesh(_intact_node, LowPoly.box(Vector3(1.06, 0.12, 1.06)), wood_dark, Vector3(0.0, 0.90, 0.0))
		# Damaged crate (chipped & leaning)
		_add_mesh(_damaged_node, LowPoly.box(Vector3(0.96, 0.88, 0.96), 0.06, 3), wood, Vector3(0.0, 0.44, 0.0), Vector3(0.04, 0.08, -0.05))
		_add_mesh(_damaged_node, LowPoly.box(Vector3(0.55, 0.14, 0.92)), wood_dark, Vector3(0.28, 0.08, 0.18), Vector3(0.0, 0.4, 0.12))
		# Rubble planks
		_add_mesh(_rubble_node, LowPoly.box(Vector3(0.95, 0.09, 0.36)), wood_dark, Vector3(-0.22, 0.05, 0.12), Vector3(0.0, 0.35, 0.06), false)
		_add_mesh(_rubble_node, LowPoly.box(Vector3(0.82, 0.08, 0.32)), wood, Vector3(0.26, 0.05, -0.18), Vector3(0.0, -0.52, -0.05), false)
		_add_mesh(_rubble_node, LowPoly.box(Vector3(0.65, 0.08, 0.28)), wood_dark, Vector3(0.05, 0.08, 0.05), Vector3(0.08, 1.1, 0.0), false)


func _add_mesh(
	parent: Node3D,
	mesh: Mesh,
	mat: Material,
	pos: Vector3,
	rot := Vector3.ZERO,
	cast_shadows := true
) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	if not cast_shadows:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func take_damage(amount: int, at: Vector3 = Vector3.ZERO) -> void:
	if state >= 2:
		return
	health = maxi(0, health - amount)
	var hit_pos := at if at != Vector3.ZERO else global_position + Vector3.UP * 0.5
	_spawn_chips(hit_pos, 3)

	if health <= 0:
		state = 2
		_intact_node.visible = false
		_damaged_node.visible = false
		_rubble_node.visible = true
		if _collider != null:
			_collider.set_deferred("disabled", true)
		if kind == "barrel":
			_explode()
		else:
			_play_sfx("metal", -8.0, 0.72)
			_spawn_chips(global_position + Vector3.UP * 0.45, 5)
	elif state == 0 and health <= int(max_health * 0.5):
		state = 1
		_intact_node.visible = false
		_damaged_node.visible = true
		_play_sfx("metal", -10.0, 0.9)


func _explode() -> void:
	_play_sfx("down", 2.0, 0.58)
	_play_sfx("metal", -2.0, 0.55)
	_spawn_fireball(global_position + Vector3.UP * 0.6)

	var blast_sq := BLAST_RADIUS * BLAST_RADIUS
	for group_name in ["enemy", "destructible_prop"]:
		for node in get_tree().get_nodes_in_group(group_name):
			if node == self or not (node is Node3D) or not is_instance_valid(node):
				continue
			var n3 := node as Node3D
			var dist_sq := global_position.distance_squared_to(n3.global_position)
			if dist_sq <= blast_sq and node.has_method("take_damage"):
				var t := 1.0 - sqrt(dist_sq) / BLAST_RADIUS
				var dmg := maxi(10, int(round(BLAST_MAX_DAMAGE * t)))
				node.call("take_damage", dmg, global_position + Vector3.UP * 0.5)


func _spawn_chips(origin: Vector3, count: int) -> void:
	var host := get_parent()
	if host == null:
		return
	if _chip_mesh == null:
		_chip_mesh = LowPoly.box(Vector3(0.09, 0.04, 0.14))
	var mat := LowPoly.paint(Color("7d603c") if kind == "crate" else Color("8a2820"))
	for _i in count:
		var chip := MeshInstance3D.new()
		chip.mesh = _chip_mesh
		chip.material_override = mat
		chip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		host.add_child(chip)
		chip.global_position = origin
		var target := origin + Vector3(randf_range(-1.2, 1.2), randf_range(0.25, 1.1), randf_range(-1.2, 1.2))
		var tw := chip.create_tween()
		tw.set_parallel(true)
		tw.tween_property(chip, "global_position", target, 0.35)
		tw.tween_property(chip, "rotation", Vector3(randf() * 4.0, randf() * 4.0, randf() * 4.0), 0.35)
		tw.tween_property(chip, "scale", Vector3.ONE * 0.05, 0.35)
		tw.chain().tween_callback(chip.queue_free)


func _spawn_fireball(origin: Vector3) -> void:
	var host := get_parent()
	if host == null:
		return
	if _fire_mesh == null:
		_fire_mesh = LowPoly.sphere(0.42, 7, 4)
	if _fire_mat == null:
		_fire_mat = StandardMaterial3D.new()
		_fire_mat.albedo_color = Color("ff8c2a")
		_fire_mat.emission_enabled = true
		_fire_mat.emission = Color("ff6a14")
		_fire_mat.emission_energy_multiplier = 2.8
		_fire_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if _smoke_mat == null:
		_smoke_mat = StandardMaterial3D.new()
		_smoke_mat.albedo_color = Color(0.18, 0.18, 0.20, 0.82)
		_smoke_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_smoke_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	# Fake-volumetric fireball + 5 rising smoke puffs (zero volumetric fog cost).
	var core := MeshInstance3D.new()
	core.mesh = _fire_mesh
	core.material_override = _fire_mat
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	host.add_child(core)
	core.global_position = origin
	var ctw := core.create_tween()
	ctw.set_parallel(true)
	ctw.tween_property(core, "scale", Vector3.ONE * 3.8, 0.22)
	ctw.chain().tween_property(core, "scale", Vector3.ONE * 0.05, 0.20)
	ctw.chain().tween_callback(core.queue_free)

	for _i in 5:
		var puff := MeshInstance3D.new()
		puff.mesh = _fire_mesh
		puff.material_override = _smoke_mat
		puff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		host.add_child(puff)
		puff.global_position = origin + Vector3(randf_range(-0.6, 0.6), randf_range(0.0, 0.5), randf_range(-0.6, 0.6))
		var rise := puff.global_position + Vector3(randf_range(-0.8, 0.8), randf_range(1.6, 3.0), randf_range(-0.8, 0.8))
		var ptw := puff.create_tween()
		ptw.set_parallel(true)
		ptw.tween_property(puff, "global_position", rise, 1.15)
		ptw.tween_property(puff, "scale", Vector3.ONE * randf_range(2.2, 3.4), 0.75)
		ptw.chain().tween_property(puff, "scale", Vector3.ONE * 0.05, 0.40)
		ptw.chain().tween_callback(puff.queue_free)


func _play_sfx(cue: String, vol_db: float, pitch: float) -> void:
	for node in get_tree().get_nodes_in_group("sfx"):
		if node.has_method("play"):
			node.call("play", cue, vol_db, pitch)
			return
