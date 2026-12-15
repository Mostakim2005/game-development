extends Node3D
## Low-poly suburban Community Center parking lot modeled after chudshot.com:
## tan arched Community Center facade on the north, left side wing, asphalt lot with
## faded yellow parking lines, parked low-poly sedans/van with baked contact shadows,
## brick retaining wall with hedges, yellow bollards, dumpsters, crates, and trees.
##
## Static geometry merges into one vertex-coloured ArrayMesh (~1 draw call) for Vega 7
## performance; colliders stay as plain boxes and cylinders on layer 1.

const LowPoly := preload("res://scripts/lowpoly.gd")
const DestructibleCar := preload("res://scripts/destructible_car.gd")
const DestructibleProp := preload("res://scripts/destructible_prop.gd")

const LOT := Vector2(46.0, 38.0)
const FENCE_HEIGHT := 1.8

const COLOR_GRASS := Color("62784a")
const COLOR_ASPHALT := Color("585f66")
const COLOR_ASPHALT_DARK := Color("495057")
const COLOR_STREET := Color("4e555c")
const COLOR_CONCRETE := Color("b4b0a4")
const COLOR_CONCRETE_DARK := Color("969287")
const COLOR_LINE_YELLOW := Color("cbb35c")
const COLOR_LINE_WHITE := Color("d9d6cc")
const COLOR_SHADOW := Color("2b3036")

const COLOR_BUILDING := Color("c8bfa8")
const COLOR_BUILDING_TRIM := Color("a89f8a")
const COLOR_BUILDING_DARK := Color("7d7666")
const COLOR_ROOF_TRIM := Color("59564e")
const COLOR_GLASS := Color("2a3b44")
const COLOR_GLASS_LIGHT := Color("3b525e")
const COLOR_SIGN_TEXT := Color("2b3034")

const COLOR_BRICK := Color("8e6d5b")
const COLOR_BRICK_CAP := Color("aba395")
const COLOR_HEDGE := Color("4f6b3c")
const COLOR_HEDGE_DARK := Color("3d562e")
const COLOR_LEAF_A := Color("536e40")
const COLOR_LEAF_B := Color("3f5732")
const COLOR_TRUNK := Color("6b533e")

const COLOR_CAR_NAVY := Color("27394c")
const COLOR_CAR_TEAL := Color("355e5c")
const COLOR_CAR_WHITE := Color("d6d8d4")
const COLOR_CAR_CHARCOAL := Color("363c42")
const COLOR_CAR_BURGUNDY := Color("5e2c2e")
const COLOR_CAR_SILVER := Color("9fa6ac")
const COLOR_CAR_GREEN := Color("334c3a")
const COLOR_CAR_BEIGE := Color("a89c86")
const COLOR_CAR_TIRE := Color("222529")
const COLOR_CAR_RIM := Color("aeb4ba")
const COLOR_CAR_BUMPER := Color("2b3036")
const COLOR_HEADLIGHT := Color("e6e4d2")
const COLOR_TAILLIGHT := Color("a8322c")

const COLOR_BOLLARD := Color("d8b038")
const COLOR_CONE := Color("d86b2c")
const COLOR_DUMPSTER := Color("3b5944")
const COLOR_CRATE := Color("9e7d52")
const COLOR_CRATE_DARK := Color("7d603c")
const COLOR_FENCE_POST := Color("4a5056")
const COLOR_HOUSE_A := Color("b8aa96")
const COLOR_HOUSE_B := Color("9fa8ad")
const COLOR_HOUSE_ROOF := Color("5e524a")

var _surface: SurfaceTool
var _pbr_cache: Dictionary = {}


func _ready() -> void:
	build()


func _pbr_material(prefix: String, fallback_color: Color, uv_scale: float) -> StandardMaterial3D:
	if _pbr_cache.has(prefix):
		return _pbr_cache[prefix]
	var diff_path := "res://assets/local/textures/%s_diff.jpg" % prefix
	if not ResourceLoader.exists(diff_path):
		var fallback := LowPoly.paint(fallback_color)
		_pbr_cache[prefix] = fallback
		return fallback
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = load(diff_path) as Texture2D
	var nor_path := "res://assets/local/textures/%s_nor.jpg" % prefix
	if ResourceLoader.exists(nor_path):
		mat.normal_enabled = true
		mat.normal_texture = load(nor_path) as Texture2D
		mat.normal_scale = 1.0
	var rough_path := "res://assets/local/textures/%s_rough.jpg" % prefix
	if ResourceLoader.exists(rough_path):
		mat.roughness = 1.0
		mat.roughness_texture = load(rough_path) as Texture2D
	else:
		mat.roughness = 0.72
	mat.uv1_triplanar = true
	mat.uv1_world_triplanar = true
	mat.uv1_scale = Vector3.ONE * uv_scale
	_pbr_cache[prefix] = mat
	return mat


func _pbr_box(center: Vector3, size: Vector3, mat: StandardMaterial3D, cast_shadows := true) -> void:
	var inst := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	inst.mesh = box
	inst.material_override = mat
	inst.position = center
	if not cast_shadows:
		inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(inst)


func build() -> void:
	_surface = SurfaceTool.new()
	_surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	_ground()
	_community_center()
	_parked_cars()
	_perimeter_and_props()
	_realistic_props()
	_suburban_backdrop()
	_flush()
	_setup_navigation()


func _gltf_prop(model_id: String, pos: Vector3, rot_y := 0.0, scale_f := 1.0, cast_shadows := true, vis_end := 0.0) -> void:
	var path := "res://assets/local/models/%s/%s.gltf" % [model_id, model_id]
	if not ResourceLoader.exists(path):
		return
	var packed := load(path) as PackedScene
	if packed == null:
		return
	var inst := packed.instantiate() as Node3D
	if inst == null:
		return
	inst.position = pos
	inst.rotation.y = rot_y
	inst.scale = Vector3.ONE * scale_f
	if not cast_shadows or vis_end > 0.0:
		_apply_prop_render_hints(inst, cast_shadows, vis_end)
	add_child(inst)


func _apply_prop_render_hints(node: Node, cast_shadows: bool, vis_end: float) -> void:
	if node is GeometryInstance3D:
		var geo := node as GeometryInstance3D
		if not cast_shadows:
			geo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if vis_end > 0.0:
			geo.visibility_range_end = vis_end
	for child in node.get_children():
		_apply_prop_render_hints(child, cast_shadows, vis_end)


func _realistic_props() -> void:
	# Community Center interior lobby furniture (CC0 Poly Haven 1K glTF).
	_gltf_prop("WoodenTable_01", Vector3(-1.4, 0.0, -19.2), 0.0, 1.0, true, 90.0)
	_gltf_prop("SchoolChair_01", Vector3(1.5, 0.0, -19.1), -0.4, 1.0, false, 75.0)
	_gltf_prop("SchoolChair_01", Vector3(-1.5, 0.0, -16.1), 0.5, 1.0, false, 75.0)
	# Parking lot realistic industrial barrels & ammo crates.
	_gltf_prop("Barrel_01", Vector3(-18.2, 0.0, 2.8), 0.3, 1.1, true, 90.0)
	_gltf_prop("Barrel_01", Vector3(-18.0, 0.0, 3.8), 1.4, 1.1, true, 90.0)
	_gltf_prop("Barrel_01", Vector3(16.2, 0.0, 0.4), 0.8, 1.1, true, 90.0)
	_gltf_prop("ammo_box", Vector3(0.4, 0.0, 12.2), 0.35, 1.35, false, 75.0)
	_gltf_prop("ammo_box", Vector3(-12.6, 0.0, 9.2), -0.5, 1.35, false, 75.0)


# --- ground & parking lot --------------------------------------------------

func _ground() -> void:
	# Suburban grass extends past fog distance so the horizon never shows a hard cut.
	_slab(Vector3(0.0, -0.68, 0.0), Vector3(2600.0, 1.0, 2600.0), COLOR_GRASS)
	# Adjacent suburban street running along the east and south-east outside the lot.
	_slab(Vector3(31.0, -0.56, 0.0), Vector3(12.0, 1.0, 180.0), COLOR_STREET)
	_slab(Vector3(31.0, -0.04, 0.0), Vector3(0.24, 0.02, 160.0), COLOR_LINE_YELLOW)

	# Main parking lot asphalt + physics floor (real PBR asphalt when downloaded locally).
	_collider(Vector3(0.0, -0.5, 0.0), Vector3(LOT.x, 1.0, LOT.y))
	_pbr_box(Vector3(0.0, -0.5, 0.0), Vector3(LOT.x, 1.0, LOT.y), _pbr_material("asphalt", COLOR_ASPHALT, 0.22), false)

	# Concrete sidewalk apron in front of the Community Center.
	_pbr_box(Vector3(0.0, 0.04, -12.6), Vector3(36.0, 0.08, 2.8), _pbr_material("concrete", COLOR_CONCRETE, 0.28), false)
	_slab(Vector3(0.0, 0.02, -11.15), Vector3(36.0, 0.04, 0.25), COLOR_CONCRETE_DARK)

	# Parking stall lines (north row and south/east bays).
	for i in range(-4, 5):
		var x := float(i) * 3.8
		_slab(Vector3(x, 0.012, -8.2), Vector3(0.14, 0.02, 5.2), COLOR_LINE_YELLOW)
	_slab(Vector3(0.0, 0.012, -10.8), Vector3(30.6, 0.02, 0.14), COLOR_LINE_YELLOW)

	for i in range(-3, 4):
		var x := float(i) * 4.2
		_slab(Vector3(x, 0.012, 7.2), Vector3(0.14, 0.02, 4.8), COLOR_LINE_YELLOW)

	# Center drive lane dashed guide + storm drain grates.
	for i in range(-4, 5):
		_slab(Vector3(float(i) * 4.4, 0.012, 0.5), Vector3(2.0, 0.02, 0.14), COLOR_LINE_WHITE)

	for drain in [Vector3(12.0, 0.014, 2.5), Vector3(-9.0, 0.014, 3.0)]:
		_slab(drain, Vector3(1.1, 0.02, 0.7), COLOR_ASPHALT_DARK)
		_slab(drain + Vector3(0.0, 0.012, 0.0), Vector3(0.95, 0.01, 0.55), COLOR_SHADOW)


# --- Community Center building ---------------------------------------------

func _community_center() -> void:
	# Main building block at the north edge (z = -17.6), split around a walkable center lobby
	# (x = -2.2..2.2, z = -14.6..-20.2) so allies can shelter inside behind the open doorway.
	var wall_mat := _pbr_material("concrete", COLOR_BUILDING, 0.22)
	_collider(Vector3(-8.1, 3.2, -17.6), Vector3(11.8, 6.4, 6.0))
	_pbr_box(Vector3(-8.1, 3.2, -17.6), Vector3(11.8, 6.4, 6.0), wall_mat)
	_collider(Vector3(8.1, 3.2, -17.6), Vector3(11.8, 6.4, 6.0))
	_pbr_box(Vector3(8.1, 3.2, -17.6), Vector3(11.8, 6.4, 6.0), wall_mat)
	# Lobby back wall, upper header/roof above doorway, and interior floor.
	_collider(Vector3(0.0, 3.2, -20.3), Vector3(4.8, 6.4, 0.6))
	_pbr_box(Vector3(0.0, 3.2, -20.3), Vector3(4.8, 6.4, 0.6), wall_mat)
	_collider(Vector3(0.0, 4.8, -17.6), Vector3(4.8, 3.2, 6.0))
	_pbr_box(Vector3(0.0, 4.8, -17.6), Vector3(4.8, 3.2, 6.0), wall_mat)
	_collider(Vector3(0.0, -0.5, -17.6), Vector3(5.0, 1.0, 6.2))
	_pbr_box(Vector3(0.0, -0.48, -17.6), Vector3(5.0, 1.0, 6.2), _pbr_material("concrete", COLOR_CONCRETE, 0.3), false)
	# Upper cornice / parapet trim.
	_slab(Vector3(0.0, 6.5, -17.6), Vector3(28.6, 0.36, 6.4), COLOR_ROOF_TRIM)
	_slab(Vector3(0.0, 6.1, -14.55), Vector3(28.2, 0.18, 0.18), COLOR_BUILDING_TRIM)

	# Subtle horizontal siding bands on upper facade.
	for row in 4:
		var y := 4.45 + float(row) * 0.42
		_slab(Vector3(0.0, y, -14.58), Vector3(27.8, 0.05, 0.06), COLOR_BUILDING_TRIM)

	# Recessed portico with 5 arched openings (6 columns + stone arch headers).
	var col_xs: Array[float] = [-12.5, -7.5, -2.5, 2.5, 7.5, 12.5]
	for x in col_xs:
		_collider(Vector3(x, 1.9, -13.9), Vector3(1.0, 3.8, 1.1))
		_slab(Vector3(x, 1.9, -13.9), Vector3(1.0, 3.8, 1.1), COLOR_BUILDING_TRIM)
		_slab(Vector3(x, 0.35, -13.9), Vector3(1.14, 0.7, 1.24), COLOR_BUILDING_DARK)
	# Arch headers & stepped corbels between columns.
	_slab(Vector3(0.0, 3.85, -13.9), Vector3(26.2, 0.55, 1.15), COLOR_BUILDING_TRIM)
	for i in range(col_xs.size() - 1):
		var mid_x: float = (col_xs[i] + col_xs[i + 1]) * 0.5
		_slab(Vector3(mid_x - 1.65, 3.35, -13.9), Vector3(0.75, 0.5, 1.05), COLOR_BUILDING_TRIM)
		_slab(Vector3(mid_x + 1.65, 3.35, -13.9), Vector3(0.75, 0.5, 1.05), COLOR_BUILDING_TRIM)

	# Open center doorway frame (so allies inside the lit lobby are visible) & side windows.
	_slab(Vector3(-2.05, 1.55, -14.52), Vector3(0.24, 3.1, 0.24), COLOR_BUILDING_DARK)
	_slab(Vector3(2.05, 1.55, -14.52), Vector3(0.24, 3.1, 0.24), COLOR_BUILDING_DARK)
	_slab(Vector3(0.0, 3.1, -14.52), Vector3(4.3, 0.22, 0.24), COLOR_BUILDING_DARK)
	for wx in [-10.0, -5.0, 5.0, 10.0]:
		_slab(Vector3(wx, 1.75, -14.52), Vector3(3.4, 2.3, 0.18), COLOR_GLASS)
		_slab(Vector3(wx, 2.45, -14.42), Vector3(3.4, 0.1, 0.08), COLOR_BUILDING_DARK)
		_slab(Vector3(wx, 0.4, -14.52), Vector3(3.6, 0.75, 0.24), COLOR_BUILDING_DARK)

	# Left side wing (west of the main portico, matching chudshot.com).
	_collider(Vector3(-19.0, 2.3, -12.0), Vector3(7.6, 4.6, 12.0))
	_slab(Vector3(-19.0, 2.3, -12.0), Vector3(7.6, 4.6, 12.0), COLOR_BUILDING)
	_slab(Vector3(-19.0, 4.7, -12.0), Vector3(8.0, 0.3, 12.4), COLOR_ROOF_TRIM)
	_slab(Vector3(-15.15, 2.0, -10.5), Vector3(0.18, 2.2, 6.2), COLOR_GLASS)

	# Warm interior lobby lamp (no shadows, Vega 7 friendly).
	var lamp := OmniLight3D.new()
	lamp.position = Vector3(0.0, 2.8, -17.2)
	lamp.light_color = Color("ffe0b2")
	lamp.light_energy = 1.15
	lamp.omni_range = 10.0
	lamp.shadow_enabled = false
	add_child(lamp)

	# Crisp dark charcoal signage across the upper facade.
	var sign_board := Label3D.new()
	sign_board.text = "COMMUNITY CENTER"
	sign_board.font_size = 136
	sign_board.outline_size = 6
	sign_board.modulate = COLOR_SIGN_TEXT
	sign_board.outline_modulate = Color(0.14, 0.15, 0.16, 0.65)
	sign_board.position = Vector3(0.0, 5.15, -14.48)
	sign_board.pixel_size = 0.0085
	add_child(sign_board)


# --- Parked low-poly vehicles (cover) --------------------------------------

func _parked_cars() -> void:
	# Note: corridor from PLAYER_SPAWN (2, 13.5) to (2, 6.0) is kept clear for smoke_test.gd,
	# and multi-side Community Center spawns (-15,-11.5), (15,-11.5), (-16.5,6.5), (16.5,7.5) are clear.
	# Dense north row right in front of the Community Center:
	_car(Vector3(-12.6, 0.0, -7.8), false, COLOR_CAR_WHITE, true)
	_car(Vector3(-7.6, 0.0, -6.2), false, COLOR_CAR_BURGUNDY, false)
	_car(Vector3(-2.6, 0.0, -6.0), false, COLOR_CAR_TEAL, false)
	_car(Vector3(2.4, 0.0, -6.2), false, COLOR_CAR_SILVER, true)
	_car(Vector3(7.8, 0.0, -5.8), false, COLOR_CAR_NAVY, false)
	_car(Vector3(13.2, 0.0, -6.2), false, COLOR_CAR_WHITE, false)
	# Mid-lot & flank cover vehicles:
	_car(Vector3(-5.2, 0.0, 6.8), true, COLOR_CAR_NAVY, false)
	_car(Vector3(-11.8, 0.0, 1.2), false, COLOR_CAR_GREEN, false)
	_car(Vector3(8.8, 0.0, 1.4), false, COLOR_CAR_BEIGE, false)
	_car(Vector3(11.6, 0.0, 8.8), true, COLOR_CAR_CHARCOAL, false)
	_car(Vector3(-8.8, 0.0, 12.2), true, COLOR_CAR_GREEN, false)
	_car(Vector3(14.8, 0.0, 3.6), false, COLOR_CAR_SILVER, false)


## Spawns a destructible low-poly vehicle (shootable glass windows, tires, and body panels).
func _car(pos: Vector3, along_x: bool, body_color: Color, is_van: bool) -> void:
	var car := DestructibleCar.new()
	car.position = pos
	add_child(car)
	car.setup(along_x, body_color, is_van)


# --- Perimeter, retaining wall, bollards, props ----------------------------

func _perimeter_and_props() -> void:
	var hx := LOT.x * 0.5
	var hz := LOT.y * 0.5

	# East side: low brick retaining wall + hedges (matching chudshot.com's right edge).
	_collider(Vector3(hx, 0.8, 0.0), Vector3(0.7, 1.6, LOT.y))
	_pbr_box(Vector3(hx, 0.55, 0.0), Vector3(0.65, 1.1, LOT.y), _pbr_material("brick", COLOR_BRICK, 0.35))
	_slab(Vector3(hx, 1.14, 0.0), Vector3(0.78, 0.12, LOT.y + 0.1), COLOR_BRICK_CAP)
	for i in range(-5, 6):
		var z := float(i) * 3.4
		_slab(Vector3(hx + 0.15, 1.55, z), Vector3(1.1, 0.85, 2.7), COLOR_HEDGE, 0.08, i + 10)

	# South and West low perimeter curb + fence posts (thin metal wallbangable).
	_collider(Vector3(0.0, FENCE_HEIGHT * 0.5, hz), Vector3(LOT.x, FENCE_HEIGHT, 0.24), "thin_metal")
	_collider(Vector3(-hx, FENCE_HEIGHT * 0.5, 0.0), Vector3(0.24, FENCE_HEIGHT, LOT.y), "thin_metal")
	_slab(Vector3(0.0, 0.25, hz), Vector3(LOT.x, 0.5, 0.35), COLOR_CONCRETE_DARK)
	_slab(Vector3(-hx, 0.25, 0.0), Vector3(0.35, 0.5, LOT.y), COLOR_CONCRETE_DARK)
	for i in range(-5, 6):
		_slab(Vector3(float(i) * 4.4, 1.0, hz), Vector3(0.14, 2.0, 0.14), COLOR_FENCE_POST)
	for i in range(-4, 5):
		_slab(Vector3(-hx, 1.0, float(i) * 4.4), Vector3(0.14, 2.0, 0.14), COLOR_FENCE_POST)
	_slab(Vector3(0.0, 1.95, hz), Vector3(LOT.x, 0.08, 0.08), COLOR_FENCE_POST)
	_slab(Vector3(-hx, 1.95, 0.0), Vector3(0.08, 0.08, LOT.y), COLOR_FENCE_POST)

	# Yellow safety bollards along the Community Center walkway (batched via MultiMeshInstance3D).
	var bollard_xs: Array[float] = [-8.0, -4.0, 4.0, 8.0]
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = LowPoly.cylinder(0.12, 1.0, 12)
	mm.instance_count = bollard_xs.size()
	for i in bollard_xs.size():
		var bx: float = bollard_xs[i]
		_collider_cylinder(Vector3(bx, 0.5, -11.3), 0.14, 1.0)
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(bx, 0.5, -11.3)))
		_drum(Vector3(bx, 1.02, -11.3), 0.12, 0.08, COLOR_SHADOW, 8)
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = LowPoly.paint(COLOR_BOLLARD)
	add_child(mmi)

	# Orange traffic cones near entrance and lot edges.
	for cpos in [Vector3(1.8, 0.0, -11.5), Vector3(-1.8, 0.0, -11.5), Vector3(-15.5, 0.0, 2.0)]:
		_slab(cpos + Vector3(0.0, 0.05, 0.0), Vector3(0.42, 0.1, 0.42), COLOR_CONE)
		_drum(cpos + Vector3(0.0, 0.34, 0.0), 0.14, 0.55, COLOR_CONE, 6)

	# Green dumpsters + folding table along the west edge.
	for dz in [1.5, 4.8]:
		_collider(Vector3(-19.8, 0.85, dz), Vector3(2.1, 1.7, 2.3), "thin_metal")
		_slab(Vector3(-19.8, 0.015, dz), Vector3(2.4, 0.02, 2.6), COLOR_SHADOW)
		_slab(Vector3(-19.8, 0.8, dz), Vector3(2.0, 1.6, 2.2), COLOR_DUMPSTER)
		_slab(Vector3(-19.8, 1.66, dz), Vector3(2.1, 0.14, 2.3), COLOR_SHADOW)

	# 3-state destructible wooden supply crates + explosive hazard barrels.
	_crate_stack(Vector3(-14.0, 0.0, 9.5))
	_crate_stack(Vector3(16.8, 0.0, 1.8))
	_explosive_barrel(Vector3(-11.8, 0.0, 1.8))
	_explosive_barrel(Vector3(11.6, 0.0, -3.5))


func _crate_stack(origin: Vector3) -> void:
	_slab(origin + Vector3(0.0, 0.015, 0.0), Vector3(2.5, 0.02, 1.5), COLOR_SHADOW)
	for offset in [Vector3(-0.56, 0.0, 0.0), Vector3(0.56, 0.0, 0.05)]:
		var crate: StaticBody3D = DestructibleProp.new()
		crate.set("kind", "crate")
		crate.position = origin + offset
		add_child(crate)


func _explosive_barrel(origin: Vector3) -> void:
	_slab(origin + Vector3(0.0, 0.015, 0.0), Vector3(0.85, 0.02, 0.85), COLOR_SHADOW)
	var barrel: StaticBody3D = DestructibleProp.new()
	barrel.set("kind", "barrel")
	barrel.position = origin
	add_child(barrel)


# --- Suburban backdrop (houses & muted olive trees) ------------------------

func _suburban_backdrop() -> void:
	# Neighboring suburban houses & commercial storefronts around the perimeter for skyline depth.
	var city_placements := [
		["building-type-a", Vector3(44.0, 0.0, -14.0), -PI * 0.5, 6.2],
		["building-type-b", Vector3(45.0, 0.0, 2.0), -PI * 0.5, 5.8],
		["building-type-c", Vector3(44.0, 0.0, 16.0), -PI * 0.5, 6.4],
		["building-type-d", Vector3(-36.0, 0.0, -10.0), PI * 0.5, 6.0],
		["building-type-e", Vector3(-36.0, 0.0, 8.0), PI * 0.5, 5.6],
		["building-type-f", Vector3(-16.0, 0.0, 34.0), PI, 6.0],
		["building-type-g", Vector3(4.0, 0.0, 34.0), PI, 5.8],
		["building-type-h", Vector3(22.0, 0.0, 34.0), PI, 6.2],
		["building-a", Vector3(-22.0, 0.0, -34.0), 0.0, 7.2],
		["building-b", Vector3(22.0, 0.0, -34.0), 0.0, 7.2],
	]
	var used_city_glb := false
	for item in city_placements:
		if _city_glb_prop(item[0], item[1], item[2], item[3]):
			used_city_glb = true

	if not used_city_glb:
		var houses := [
			[Vector3(44.0, 0.0, -14.0), Vector3(11.0, 5.4, 10.0), COLOR_HOUSE_A],
			[Vector3(45.0, 0.0, 2.0), Vector3(10.0, 4.8, 9.5), COLOR_HOUSE_B],
			[Vector3(44.0, 0.0, 16.0), Vector3(11.5, 5.2, 10.0), COLOR_HOUSE_A],
		]
		for h in houses:
			var p: Vector3 = h[0]
			var s: Vector3 = h[1]
			var col: Color = h[2]
			_slab(p + Vector3(0.0, s.y * 0.5, 0.0), s, col)
			_slab(p + Vector3(0.0, s.y + 0.6, 0.0), Vector3(s.x + 0.8, 1.2, s.z + 0.8), COLOR_HOUSE_ROOF)

	# Muted olive/sage low-poly trees around the lot perimeter.
	var trees := [
		Vector3(-27.0, 0.0, -15.0),
		Vector3(-28.0, 0.0, -2.0),
		Vector3(-27.0, 0.0, 12.0),
		Vector3(-18.0, 0.0, 24.0),
		Vector3(-4.0, 0.0, 25.0),
		Vector3(12.0, 0.0, 24.0),
		Vector3(24.0, 0.0, -19.0),
		Vector3(26.0, 0.0, -10.0),
		Vector3(26.0, 0.0, 12.0),
		Vector3(17.0, 0.0, -24.0),
		Vector3(-14.0, 0.0, -25.0),
	]
	for i in trees.size():
		var at: Vector3 = trees[i]
		var height := 3.6 + float(i % 3) * 0.7
		var radius := 1.9 + float(i % 2) * 0.45
		_drum(at + Vector3(0.0, height * 0.5, 0.0), 0.34, height, COLOR_TRUNK, 6)
		_sphere(at + Vector3(0.0, height + radius * 0.55, 0.0), radius, COLOR_LEAF_A, 7, 4)
		_sphere(
			at + Vector3(0.5, height + radius * 1.1, -0.3),
			radius * 0.72,
			COLOR_LEAF_B,
			7,
			4
		)


# --- geometry & collider helpers -------------------------------------------

func _slab(center: Vector3, size: Vector3, color: Color, jitter := 0.0, seed := 0) -> void:
	LowPoly.append_box(_surface, center, size, color, jitter, seed)


func _drum(center: Vector3, radius: float, height: float, color: Color, sides := 10) -> void:
	LowPoly.append_cylinder(_surface, center, radius, height, color, sides)


func _sphere(center: Vector3, radius: float, color: Color, sides := 8, rings := 4) -> void:
	LowPoly.append_sphere(_surface, center, radius, color, sides, rings)


func _collider(center: Vector3, size: Vector3, surface := "") -> void:
	var body := StaticBody3D.new()
	body.position = center
	if not surface.is_empty():
		body.set_meta("surface", surface)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	add_child(body)


func _collider_cylinder(center: Vector3, radius: float, height: float) -> void:
	var body := StaticBody3D.new()
	body.position = center
	var shape := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = radius
	cyl.height = height
	shape.shape = cyl
	body.add_child(shape)
	add_child(body)


func _flush() -> void:
	var field := MeshInstance3D.new()
	field.name = "Field"
	field.mesh = _surface.commit()
	field.material_override = LowPoly.vertex_paint()
	add_child(field)


func _city_glb_prop(slug: String, pos: Vector3, rot_y: float, target_h: float) -> bool:
	var path := "res://assets/local/models/city/%s.glb" % slug
	if not ResourceLoader.exists(path):
		return false
	var packed := load(path) as PackedScene
	if packed == null:
		return false
	var inst := packed.instantiate() as Node3D
	if inst == null:
		return false
	var aabb := _node_aabb(inst)
	var scale_f := clampf(target_h / maxf(aabb.size.y, 0.5), 0.5, 6.0) if aabb.size.y > 0.01 else 2.2
	inst.position = pos + Vector3(0.0, -aabb.position.y * scale_f, 0.0)
	inst.rotation.y = rot_y
	inst.scale = Vector3.ONE * scale_f
	_apply_prop_render_hints(inst, false, 120.0)
	add_child(inst)
	return true


func _node_aabb(node: Node) -> AABB:
	var result := AABB()
	var has_any := false
	var stack: Array[Node] = [node]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D:
			var b := (cur as MeshInstance3D).get_aabb()
			if b.size.length_squared() > 0.0:
				result = b if not has_any else result.merge(b)
				has_any = true
		for child in cur.get_children():
			stack.append(child)
	return result


func _setup_navigation() -> void:
	# Skip runtime navmesh bake in headless mode so CI/smoke tests stay instant and leak-free.
	if DisplayServer.get_name() == "headless":
		return
	var nav_region := NavigationRegion3D.new()
	nav_region.name = "NavRegion"
	var nav_mesh := NavigationMesh.new()
	nav_mesh.agent_radius = 0.45
	nav_mesh.agent_height = 1.75
	nav_mesh.cell_size = 0.35
	nav_mesh.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nav_mesh.filter_baking_aabb = AABB(Vector3(-24.0, -1.0, -21.0), Vector3(48.0, 6.0, 41.0))
	nav_region.navigation_mesh = nav_mesh
	add_child(nav_region)
	nav_region.call_deferred("bake_navigation_mesh", false)
