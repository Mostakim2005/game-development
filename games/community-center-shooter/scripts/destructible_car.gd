extends Node3D
## Destructible low-poly parked vehicle:
## - Shootable translucent glass windows (shatter + remove collider so bullets & vision pass through)
## - 4 shootable tires (pop + deflate + drop/tilt that corner of the car)
## - Shootable car body (metal sparks, progressive scorch/dent, hood/bumper scrap pop-off, light smoke)
##
## Uses duck-typed `take_damage(amount, position)` on each part's StaticBody3D (D-004).

const LowPoly := preload("res://scripts/lowpoly.gd")

const COLOR_TIRE := Color("222529")
const COLOR_RIM := Color("aeb4ba")
const COLOR_BUMPER := Color("2b3036")
const COLOR_HEADLIGHT := Color("e6e4d2")
const COLOR_TAILLIGHT := Color("a8322c")
const COLOR_SHADOW := Color("2b3036")
const KENNEY_CAR_MODELS: Array[String] = [
	"sedan", "suv", "sedan-sports", "suv-luxury", "hatchback-sports", "police", "taxi"
]
const KENNEY_VAN_MODELS: Array[String] = ["delivery", "ambulance", "suv"]
const MAX_SMOKE_PUFFS := 12

static var _car_spawn_idx := 0
static var _active_smoke := 0
static var _smoke_mesh: Mesh
static var _smoke_mat: StandardMaterial3D

var _body_pivot: Node3D
var _body_mat: StandardMaterial3D
var _base_color: Color
var _body_hp := 90
var _body_max_hp := 90
var _hood_mesh: MeshInstance3D
var _glb_model: Node3D
var _popped_tires := 0
var _smoking := false
var _smoke_timer := 0.0
var _glass_parts: Array[StaticBody3D] = []
var _tire_parts: Array[StaticBody3D] = []


class PartHitbox extends StaticBody3D:
	var car: Node
	var kind: String
	var hp: int
	var visual: Node3D
	var extra: Dictionary = {}

	func take_damage(amount: int, at: Vector3 = Vector3.ZERO) -> void:
		if car != null and car.has_method("_on_part_hit"):
			car.call("_on_part_hit", self, amount, at)


func setup(along_x: bool, body_color: Color, is_van: bool) -> void:
	add_to_group("destructible_car")
	_base_color = body_color
	_body_mat = LowPoly.paint(body_color).duplicate() as StandardMaterial3D

	var length := 4.7 if is_van else 4.35
	var width := 2.05 if is_van else 1.92
	var body_h := 0.85 if is_van else 0.68
	var cab_len := 3.4 if is_van else 2.25
	var cab_h := 1.05 if is_van else 0.66
	var cab_offset := -0.35 if is_van else -0.15

	var sx := length if along_x else width
	var sz := width if along_x else length

	# Baked ground contact-shadow slab (zero GPU AO cost).
	var shadow := MeshInstance3D.new()
	shadow.mesh = LowPoly.box(Vector3(sx + 0.35, 0.02, sz + 0.35))
	shadow.material_override = LowPoly.paint(COLOR_SHADOW)
	shadow.position = Vector3(0.0, 0.015, 0.0)
	shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(shadow)

	_body_pivot = Node3D.new()
	add_child(_body_pivot)

	var body_y := 0.34 + body_h * 0.5
	var cab_sx := cab_len if along_x else width * 0.88
	var cab_sz := width * 0.88 if along_x else cab_len
	var cab_base_y := 0.34 + body_h
	var cab_cx := cab_offset if along_x else 0.0
	var cab_cz := 0.0 if along_x else cab_offset

	var glb_loaded := _try_attach_kenney_car(along_x, is_van, length, width, body_h + cab_h)
	if glb_loaded:
		# Lightweight hitboxes only (cuts ~30 draw calls/car down to 1-2 for Vega 7).
		_make_hitbox(_body_pivot, "body", 90, Vector3(0.0, body_y, 0.0), Vector3(sx, body_h, sz), null)
		_make_hitbox(_body_pivot, "body", 90, Vector3(cab_cx, cab_base_y + cab_h - 0.06, cab_cz), Vector3(cab_sx, 0.12, cab_sz), null)
		var win_h := cab_h - 0.16
		var win_y := cab_base_y + win_h * 0.5 + 0.02
		for side in [-1.0, 1.0]:
			var gpos := Vector3(cab_cx + side * (cab_sx * 0.5 - 0.03), win_y, cab_cz)
			var gsize := Vector3(0.06, win_h, cab_sz - 0.24)
			_glass_parts.append(_make_hitbox(_body_pivot, "glass", 15, gpos, gsize, null))
			var spos := Vector3(cab_cx, win_y, cab_cz + side * (cab_sz * 0.5 - 0.03))
			var ssize := Vector3(cab_sx - 0.24, win_h, 0.06)
			_glass_parts.append(_make_hitbox(_body_pivot, "glass", 15, spos, ssize, null))
		var wheel_long := length * 0.32
		var wheel_lat := width * 0.48
		for lx in [-1.0, 1.0]:
			for lz in [-1.0, 1.0]:
				var w_pos := (
					Vector3(lx * wheel_long, 0.35, lz * wheel_lat)
					if along_x
					else Vector3(lz * wheel_lat, 0.35, lx * wheel_long)
				)
				var wheel_node := Node3D.new()
				wheel_node.position = w_pos
				add_child(wheel_node)
				var tsize := Vector3(0.7, 0.7, 0.28) if along_x else Vector3(0.28, 0.7, 0.7)
				var thb := _make_hitbox(wheel_node, "tire", 18, Vector3.ZERO, tsize, null)
				thb.extra = {"lx": lx, "lz": lz, "along_x": along_x}
				_tire_parts.append(thb)
		return

	# Lower chassis body + hitbox (procedural fallback when local Kenney cars are absent).
	var chassis := _add_mesh(_body_pivot, LowPoly.box(Vector3(sx, body_h, sz)), _body_mat, Vector3(0.0, body_y, 0.0))
	_make_hitbox(_body_pivot, "body", 90, Vector3(0.0, body_y, 0.0), Vector3(sx, body_h, sz), chassis)

	# Removable hood/front panel (pops off when car body takes heavy damage).
	var hood_size := Vector3(length * 0.28, 0.14, width * 0.92) if along_x else Vector3(width * 0.92, 0.14, length * 0.28)
	var hood_pos := Vector3(length * 0.34, 0.34 + body_h + 0.04, 0.0) if along_x else Vector3(0.0, 0.34 + body_h + 0.04, length * 0.34)
	_hood_mesh = _add_mesh(_body_pivot, LowPoly.box(hood_size), _body_mat, hood_pos)

	# Bumpers, grille, side mirrors, headlights, taillights.
	var b_sx := length + 0.14 if along_x else width * 0.96
	var b_sz := width * 0.96 if along_x else length + 0.14
	_add_mesh(_body_pivot, LowPoly.box(Vector3(b_sx, 0.24, b_sz)), LowPoly.paint(COLOR_BUMPER), Vector3(0.0, 0.38, 0.0))

	var end_off := length * 0.5 + 0.02
	var side_off := width * 0.32
	# Front grille & side mirrors for physical realism.
	var grille_pos := Vector3(end_off, 0.56, 0.0) if along_x else Vector3(0.0, 0.56, end_off)
	var grille_size := Vector3(0.06, 0.22, width * 0.42) if along_x else Vector3(width * 0.42, 0.22, 0.06)
	_add_mesh(_body_pivot, LowPoly.box(grille_size), LowPoly.paint(COLOR_BUMPER), grille_pos)
	for s in [-1.0, 1.0]:
		var hl := Vector3(end_off, 0.68, s * side_off) if along_x else Vector3(s * side_off, 0.68, end_off)
		var tl := Vector3(-end_off, 0.68, s * side_off) if along_x else Vector3(s * side_off, 0.68, -end_off)
		var lsize := Vector3(0.08, 0.18, 0.32) if along_x else Vector3(0.32, 0.18, 0.08)
		_add_mesh(_body_pivot, LowPoly.box(lsize), LowPoly.paint(COLOR_HEADLIGHT), hl)
		_add_mesh(_body_pivot, LowPoly.box(lsize), LowPoly.paint(COLOR_TAILLIGHT), tl)
		var mpos := (
			Vector3(cab_offset + cab_len * 0.34, 0.34 + body_h + 0.12, s * (width * 0.54))
			if along_x
			else Vector3(s * (width * 0.54), 0.34 + body_h + 0.12, cab_offset + cab_len * 0.34)
		)
		_add_mesh(_body_pivot, LowPoly.box(Vector3(0.14, 0.10, 0.14)), _body_mat, mpos)

	# Roof + corner pillars (hollow cabin so shattering windows opens real sightlines!).
	var roof := _add_mesh(
		_body_pivot,
		LowPoly.box(Vector3(cab_sx, 0.12, cab_sz)),
		_body_mat,
		Vector3(cab_cx, cab_base_y + cab_h - 0.06, cab_cz)
	)
	_make_hitbox(_body_pivot, "body", 90, Vector3(cab_cx, cab_base_y + cab_h - 0.06, cab_cz), Vector3(cab_sx, 0.12, cab_sz), roof)

	for px in [-1.0, 1.0]:
		for pz in [-1.0, 1.0]:
			var ppos := Vector3(
				cab_cx + px * (cab_sx * 0.5 - 0.07),
				cab_base_y + cab_h * 0.5,
				cab_cz + pz * (cab_sz * 0.5 - 0.07)
			)
			_add_mesh(_body_pivot, LowPoly.box(Vector3(0.14, cab_h, 0.14)), _body_mat, ppos)

	# 4 independent destructible glass window panes around the cabin.
	var win_h := cab_h - 0.16
	var win_y := cab_base_y + win_h * 0.5 + 0.02
	var glass_mat := _glass_material()
	# Front & rear windows (+X/-X if along_x, else +Z/-Z).
	for side in [-1.0, 1.0]:
		var gpos := Vector3(cab_cx + side * (cab_sx * 0.5 - 0.03), win_y, cab_cz)
		var gsize := Vector3(0.06, win_h, cab_sz - 0.24)
		var gmesh := _add_mesh(_body_pivot, LowPoly.box(gsize), glass_mat, gpos)
		gmesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var ghb := _make_hitbox(_body_pivot, "glass", 15, gpos, gsize, gmesh)
		_glass_parts.append(ghb)

		var spos := Vector3(cab_cx, win_y, cab_cz + side * (cab_sz * 0.5 - 0.03))
		var ssize := Vector3(cab_sx - 0.24, win_h, 0.06)
		var smesh := _add_mesh(_body_pivot, LowPoly.box(ssize), glass_mat, spos)
		smesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var shb := _make_hitbox(_body_pivot, "glass", 15, spos, ssize, smesh)
		_glass_parts.append(shb)

	# 4 independent shootable tires.
	var wheel_long := length * 0.32
	var wheel_lat := width * 0.48
	for lx in [-1.0, 1.0]:
		for lz in [-1.0, 1.0]:
			var w_pos := (
				Vector3(lx * wheel_long, 0.35, lz * wheel_lat)
				if along_x
				else Vector3(lz * wheel_lat, 0.35, lx * wheel_long)
			)
			var w_rot := Vector3(PI * 0.5, 0.0, 0.0) if along_x else Vector3(0.0, 0.0, PI * 0.5)
			var wheel_node := Node3D.new()
			wheel_node.position = w_pos
			add_child(wheel_node)

			var tire := _add_mesh(wheel_node, LowPoly.cylinder(0.35, 0.24, 10), LowPoly.paint(COLOR_TIRE), Vector3.ZERO, w_rot)
			_add_mesh(wheel_node, LowPoly.cylinder(0.20, 0.27, 8), LowPoly.paint(COLOR_RIM), Vector3.ZERO, w_rot)

			var tsize := Vector3(0.7, 0.7, 0.28) if along_x else Vector3(0.28, 0.7, 0.7)
			var thb := _make_hitbox(wheel_node, "tire", 18, Vector3.ZERO, tsize, tire)
			thb.extra = {"lx": lx, "lz": lz, "along_x": along_x}
			_tire_parts.append(thb)


func _process(delta: float) -> void:
	if not _smoking:
		return
	_smoke_timer -= delta
	if _smoke_timer <= 0.0:
		_smoke_timer = 0.45
		_spawn_smoke_puff()


func _on_part_hit(part: PartHitbox, amount: int, at: Vector3) -> void:
	var sfx := get_tree().get_first_node_in_group("sfx")
	if part.kind == "glass":
		part.hp -= amount
		if part.hp <= 0:
			if sfx != null:
				sfx.call("play", "glass", -4.0, randf_range(0.92, 1.08))
			_spawn_shards(at if at != Vector3.ZERO else part.global_position, Color("9ec4d4"), 6, 0.08, 0.45)
			if is_instance_valid(part.visual):
				part.visual.queue_free()
			_glass_parts.erase(part)
			part.queue_free()
	elif part.kind == "tire":
		part.hp -= amount
		if part.hp <= 0:
			if sfx != null:
				sfx.call("play", "tire", -3.0, randf_range(0.92, 1.08))
			_spawn_shards(at if at != Vector3.ZERO else part.global_position, COLOR_TIRE, 4, 0.07, 0.4)
			if is_instance_valid(part.visual):
				part.visual.scale = Vector3(0.58, 1.0, 0.58)
			_popped_tires += 1
			_body_pivot.position.y = maxf(-0.22, -0.055 * float(_popped_tires))
			var lx: float = part.extra.get("lx", 1.0)
			var lz: float = part.extra.get("lz", 1.0)
			_body_pivot.rotation.z = clampf(_body_pivot.rotation.z + lz * 0.025, -0.07, 0.07)
			_body_pivot.rotation.x = clampf(_body_pivot.rotation.x + lx * 0.02, -0.06, 0.06)
			_tire_parts.erase(part)
			part.queue_free()
	else:
		if sfx != null:
			sfx.call("play", "metal", -7.0, randf_range(0.88, 1.14))
		_body_hp = maxi(0, _body_hp - amount)
		var dmg := 1.0 - float(_body_hp) / float(_body_max_hp)
		_body_mat.albedo_color = _base_color.lerp(Color("222426"), dmg * 0.72)
		if _body_hp <= 45 and _hood_mesh != null and is_instance_valid(_hood_mesh):
			_spawn_shards(_hood_mesh.global_position, _base_color, 4, 0.16, 0.55)
			_hood_mesh.queue_free()
			_hood_mesh = null
		if _body_hp == 0 and not _smoking:
			_smoking = true


func _spawn_shards(origin: Vector3, color: Color, count: int, size: float, life: float) -> void:
	var host := get_tree().current_scene
	if host == null:
		return
	var mat := LowPoly.paint(color)
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	for _i in count:
		var shard := MeshInstance3D.new()
		shard.mesh = LowPoly.box(Vector3(size, size * 0.5, size))
		shard.material_override = mat
		shard.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		host.add_child(shard)
		shard.global_position = origin
		var offset := Vector3(rng.randf_range(-0.9, 0.9), rng.randf_range(0.1, 0.8), rng.randf_range(-0.9, 0.9))
		var tw := shard.create_tween()
		tw.set_parallel(true)
		tw.tween_property(shard, "global_position", origin + offset, life)
		tw.tween_property(shard, "scale", Vector3.ONE * 0.05, life)
		tw.chain().tween_callback(shard.queue_free)


func _spawn_smoke_puff() -> void:
	if _active_smoke >= MAX_SMOKE_PUFFS:
		return
	var host := get_tree().current_scene
	if host == null:
		return
	if _smoke_mesh == null:
		_smoke_mesh = LowPoly.box(Vector3(0.32, 0.32, 0.32))
		_smoke_mat = LowPoly.paint(Color("3b3e42"))
	_active_smoke += 1
	var puff := MeshInstance3D.new()
	puff.mesh = _smoke_mesh
	puff.material_override = _smoke_mat
	puff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	host.add_child(puff)
	puff.global_position = global_position + Vector3(randf_range(-0.4, 0.4), 1.15, randf_range(-0.4, 0.4))
	var tw := puff.create_tween()
	tw.set_parallel(true)
	tw.tween_property(puff, "global_position", puff.global_position + Vector3(randf_range(-0.3, 0.3), 1.8, randf_range(-0.3, 0.3)), 1.3)
	tw.tween_property(puff, "scale", Vector3.ONE * 0.05, 1.3)
	tw.chain().tween_callback(func() -> void:
		_active_smoke = maxi(0, _active_smoke - 1)
		if is_instance_valid(puff):
			puff.queue_free()
	)


func _try_attach_kenney_car(along_x: bool, is_van: bool, target_len: float, target_w: float, target_h: float) -> bool:
	var pool: Array[String] = KENNEY_VAN_MODELS if is_van else KENNEY_CAR_MODELS
	var idx := _car_spawn_idx
	_car_spawn_idx += 1
	var slug: String = pool[idx % pool.size()]
	var path := "res://assets/local/models/cars/%s.glb" % slug
	if not ResourceLoader.exists(path):
		return false
	var packed := load(path) as PackedScene
	if packed == null:
		return false
	var inst := packed.instantiate() as Node3D
	if inst == null:
		return false

	var aabb := _combined_aabb(inst)
	if aabb.size.length_squared() < 0.001:
		inst.free()
		return false

	var model_len := maxf(aabb.size.x, aabb.size.z)
	var scale_f := clampf(target_len / maxf(model_len, 0.1), 0.25, 3.0)
	var holder := Node3D.new()
	holder.name = "KenneyCar"
	_body_pivot.add_child(holder)
	holder.add_child(inst)
	inst.scale = Vector3.ONE * scale_f
	# Center XZ and seat bottom on y = 0.
	var center := aabb.position + aabb.size * 0.5
	inst.position = Vector3(-center.x * scale_f, -aabb.position.y * scale_f, -center.z * scale_f)
	# Align longest horizontal axis with along_x.
	var model_along_x := aabb.size.x >= aabb.size.z
	if model_along_x != along_x:
		holder.rotation.y = PI * 0.5
	_apply_car_render_hints(inst)
	_glb_model = holder
	return true


func _combined_aabb(node: Node) -> AABB:
	var result := AABB()
	var has_any := false
	var stack: Array[Node] = [node]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D:
			var mi := cur as MeshInstance3D
			var b := mi.get_aabb()
			if b.size.length_squared() > 0.0:
				if not has_any:
					result = b
					has_any = true
				else:
					result = result.merge(b)
		for child in cur.get_children():
			stack.append(child)
	return result


func _apply_car_render_hints(node: Node) -> void:
	if node is GeometryInstance3D:
		var geo := node as GeometryInstance3D
		geo.visibility_range_end = 95.0
	for child in node.get_children():
		_apply_car_render_hints(child)


func _make_hitbox(
	parent: Node3D,
	kind: String,
	hp: int,
	pos: Vector3,
	size: Vector3,
	visual: Node3D
) -> PartHitbox:
	var hb := PartHitbox.new()
	hb.car = self
	hb.kind = kind
	hb.hp = hp
	hb.visual = visual
	hb.position = pos
	hb.collision_layer = 1
	hb.collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	hb.add_child(shape)
	parent.add_child(hb)
	return hb


func _add_mesh(
	parent: Node3D,
	mesh: Mesh,
	mat: Material,
	pos: Vector3,
	rot := Vector3.ZERO
) -> MeshInstance3D:
	var inst := MeshInstance3D.new()
	inst.mesh = mesh
	inst.material_override = mat
	inst.position = pos
	inst.rotation = rot
	parent.add_child(inst)
	return inst


func _glass_material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.16, 0.24, 0.29, 0.78)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 0.2
	m.metallic_specular = 0.6
	return m
