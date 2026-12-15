extends Node3D
## Low-poly paintball field: an asphalt lot fenced in plywood, with a shop at the north
## end, an arcade deck along the east side, inflatable bunkers to play around, and a tree
## line outside the fence so the diorama has depth.
##
## Every static surface merges into one vertex-coloured mesh (a single draw call), and all
## of it is generated from flat-shaded boxes, drums and spheres. Collision stays as plain
## boxes and cylinders, which is what the AI and hitscan trace against.

const LowPoly := preload("res://scripts/lowpoly.gd")

const LOT := Vector2(44.0, 34.0)
const FENCE_HEIGHT := 1.5

const COLOR_GRASS := Color("5f7d46")
const COLOR_ASPHALT := Color("565e66")
const COLOR_ASPHALT_LIGHT := Color("646d76")
const COLOR_PAINT := Color("efece2")
const COLOR_PLY := Color("c3a06a")
const COLOR_PLY_DARK := Color("a4834f")
const COLOR_DARK := Color("343a41")
const COLOR_SHOP := Color("d8cdb8")
const COLOR_SHOP_DARK := Color("b6a88d")
const COLOR_ROOF := Color("8c4436")
const COLOR_GLASS := Color("2e5f6b")
const COLOR_YELLOW := Color("f2c230")
const COLOR_RED := Color("c8473c")
const COLOR_BLUE := Color("3f7bd0")
const COLOR_ORANGE := Color("e8832a")
const COLOR_TEAL := Color("2f8f88")
const COLOR_LEAF_A := Color("4f8a3f")
const COLOR_LEAF_B := Color("3a6b33")
const COLOR_TRUNK := Color("7a5a3c")
const COLOR_CAB := Color("2a2f36")
const COLOR_SCREEN := Color("4fe3d2")

var _surface: SurfaceTool


func _ready() -> void:
	build()


func build() -> void:
	_surface = SurfaceTool.new()
	_surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	_ground()
	_perimeter()
	_shop()
	_deck()
	_bunkers()
	_drone_paint()
	_props()
	_treeline()
	_flush()


# --- level -----------------------------------------------------------------

func _ground() -> void:
	# Grass field runs past the fog distance, so the world never ends on a hard edge.
	_slab(Vector3(0.0, -0.65, 0.0), Vector3(2600.0, 1.0, 2600.0), COLOR_GRASS)
	_collider(Vector3(0.0, -0.5, 0.0), Vector3(LOT.x, 1.0, LOT.y))
	_slab(Vector3(0.0, -0.5, 0.0), Vector3(LOT.x, 1.0, LOT.y), COLOR_ASPHALT)

	# Painted boundary, inset from the fence the way a real field is striped.
	var hx := LOT.x * 0.5 - 1.9
	var hz := LOT.y * 0.5 - 1.9
	_slab(Vector3(0.0, 0.03, -hz), Vector3(hx * 2.0, 0.04, 0.22), COLOR_PAINT)
	_slab(Vector3(0.0, 0.03, hz), Vector3(hx * 2.0, 0.04, 0.22), COLOR_PAINT)
	_slab(Vector3(-hx, 0.03, 0.0), Vector3(0.22, 0.04, hz * 2.0), COLOR_PAINT)
	_slab(Vector3(hx, 0.03, 0.0), Vector3(0.22, 0.04, hz * 2.0), COLOR_PAINT)

	# Centre circle, painted as a white disc with an asphalt disc on top of it.
	_drum(Vector3(0.0, 0.03, 0.0), 4.7, 0.03, COLOR_PAINT, 28)
	_drum(Vector3(0.0, 0.05, 0.0), 4.35, 0.03, COLOR_ASPHALT_LIGHT, 28)

	# Halfway line and two spawn boxes.
	_slab(Vector3(0.0, 0.03, 0.0), Vector3(0.22, 0.04, 8.0), COLOR_PAINT)
	_slab(Vector3(0.0, 0.03, 9.6), Vector3(9.0, 0.04, 0.22), COLOR_PAINT)
	_slab(Vector3(0.0, 0.03, -9.6), Vector3(9.0, 0.04, 0.22), COLOR_PAINT)


func _perimeter() -> void:
	var hx := LOT.x * 0.5
	var hz := LOT.y * 0.5
	_fence_run(Vector3(0.0, 0.0, -hz), LOT.x, true)
	_fence_run(Vector3(0.0, 0.0, hz), LOT.x, true)
	_fence_run(Vector3(-hx, 0.0, 0.0), LOT.y, false)
	_fence_run(Vector3(hx, 0.0, 0.0), LOT.y, false)


## Plywood panel with posts and a capped rail. Low enough that the tree line shows over it.
func _fence_run(origin: Vector3, length: float, horizontal: bool) -> void:
	var panel := Vector3(length, FENCE_HEIGHT, 0.16) if horizontal else Vector3(0.16, FENCE_HEIGHT, length)
	_collider(origin + Vector3(0.0, FENCE_HEIGHT * 0.5, 0.0), panel)
	_slab(origin + Vector3(0.0, FENCE_HEIGHT * 0.5, 0.0), panel, COLOR_PLY)

	var cap := Vector3(length + 0.1, 0.12, 0.32) if horizontal else Vector3(0.32, 0.12, length + 0.1)
	_slab(origin + Vector3(0.0, FENCE_HEIGHT + 0.06, 0.0), cap, COLOR_PLY_DARK)

	var count := maxi(2, int(round(length / 4.0)))
	for index in count + 1:
		var along := (float(index) / float(count) - 0.5) * length
		var at := origin + (Vector3(along, 0.0, 0.0) if horizontal else Vector3(0.0, 0.0, along))
		_slab(at + Vector3(0.0, FENCE_HEIGHT * 0.5, 0.0), Vector3(0.22, FENCE_HEIGHT + 0.16, 0.22), COLOR_PLY_DARK)


## Open-fronted shop at the north end: counter, shelves, roof and a warm interior light.
func _shop() -> void:
	_slab(Vector3(-9.0, 0.06, -13.7), Vector3(11.6, 0.12, 5.6), COLOR_SHOP_DARK)
	_collider(Vector3(-9.0, 1.7, -16.6), Vector3(12.0, 3.4, 0.3))
	_collider(Vector3(-15.0, 1.7, -13.7), Vector3(0.3, 3.4, 5.9))
	_collider(Vector3(-3.0, 1.7, -13.7), Vector3(0.3, 3.4, 5.9))
	_slab(Vector3(-9.0, 1.7, -16.6), Vector3(12.0, 3.4, 0.3), COLOR_SHOP)
	_slab(Vector3(-15.0, 1.7, -13.7), Vector3(0.3, 3.4, 5.9), COLOR_SHOP)
	_slab(Vector3(-3.0, 1.7, -13.7), Vector3(0.3, 3.4, 5.9), COLOR_SHOP)
	_slab(Vector3(-9.0, 3.5, -13.7), Vector3(12.6, 0.3, 6.5), COLOR_ROOF)
	_slab(Vector3(-9.0, 3.9, -13.7), Vector3(12.9, 0.12, 6.8), COLOR_ROOF.lightened(0.12))

	# Front beam and pillars, so the open side still reads as a building.
	_slab(Vector3(-9.0, 3.05, -11.0), Vector3(12.0, 0.6, 0.3), COLOR_SHOP_DARK)
	_slab(Vector3(-15.0, 1.5, -11.0), Vector3(0.36, 3.0, 0.36), COLOR_SHOP)
	_slab(Vector3(-3.0, 1.5, -11.0), Vector3(0.36, 3.0, 0.36), COLOR_SHOP)

	# Counter with a register, and shelves of paint on the back wall.
	_collider(Vector3(-9.5, 0.62, -12.3), Vector3(6.0, 1.12, 0.7))
	_slab(Vector3(-9.5, 0.62, -12.3), Vector3(6.0, 1.12, 0.7), COLOR_SHOP_DARK)
	_slab(Vector3(-9.5, 1.24, -12.3), Vector3(6.3, 0.12, 0.9), COLOR_PAINT.darkened(0.06))
	_slab(Vector3(-7.2, 1.5, -12.3), Vector3(0.6, 0.4, 0.5), COLOR_DARK)
	_slab(Vector3(-7.2, 1.7, -12.3), Vector3(0.5, 0.06, 0.4), COLOR_SCREEN)

	for shelf in 3:
		var y := 0.9 + float(shelf) * 0.5
		_slab(Vector3(-9.5, y, -16.3), Vector3(6.4, 0.1, 0.45), COLOR_SHOP_DARK)
		for column in 6:
			var x := -12.2 + float(column) * 1.1
			var tint: Color = [COLOR_RED, COLOR_YELLOW, COLOR_BLUE, COLOR_TEAL, COLOR_ORANGE][column % 5]
			_slab(Vector3(x, y + 0.18, -16.3), Vector3(0.5, 0.26, 0.34), tint)

	# Back-of-shop light: no shadows, so it only warms the interior.
	var lamp := OmniLight3D.new()
	lamp.position = Vector3(-9.0, 2.7, -14.2)
	lamp.light_color = Color("ffd9a0")
	lamp.light_energy = 0.9
	lamp.omni_range = 6.5
	lamp.shadow_enabled = false
	add_child(lamp)

	_slab(Vector3(-9.0, 2.5, -10.8), Vector3(5.8, 1.1, 0.1), COLOR_DARK)

	var sign_board := Label3D.new()
	sign_board.text = "PAINT SHACK"
	sign_board.font_size = 128
	sign_board.outline_size = 26
	sign_board.modulate = Color("f2c230")
	sign_board.outline_modulate = Color(0.12, 0.1, 0.08, 0.95)
	sign_board.position = Vector3(-9.0, 2.5, -10.73)
	sign_board.pixel_size = 0.005
	add_child(sign_board)


## Raised arcade deck on the east side, with steps, a rail and three cabinets.
func _deck() -> void:
	_collider(Vector3(18.0, 0.22, 2.0), Vector3(6.0, 0.45, 12.0))
	_slab(Vector3(18.0, 0.22, 2.0), Vector3(6.0, 0.45, 12.0), COLOR_ASPHALT_LIGHT)
	_slab(Vector3(18.0, 0.47, 2.0), Vector3(6.0, 0.06, 12.0), COLOR_PLY)

	# Two steps down to the lot on the west side.
	_collider(Vector3(14.75, 0.15, 2.0), Vector3(0.6, 0.3, 12.0))
	_slab(Vector3(14.75, 0.15, 2.0), Vector3(0.6, 0.3, 12.0), COLOR_PLY_DARK)
	_collider(Vector3(14.2, 0.07, 2.0), Vector3(0.5, 0.14, 12.0))
	_slab(Vector3(14.2, 0.07, 2.0), Vector3(0.5, 0.14, 12.0), COLOR_PLY)

	# Rail along the deck edge, with a gap for the steps at z 8..12 is not needed:
	# the whole west edge is the approach, so the rail runs on the north and south ends.
	for z in [-3.9, 7.9]:
		_slab(Vector3(18.0, 0.95, z), Vector3(6.0, 0.1, 0.12), COLOR_PLY_DARK)
		for x in [15.1, 18.0, 20.9]:
			_slab(Vector3(x, 0.72, z), Vector3(0.14, 0.5, 0.14), COLOR_PLY_DARK)

	for index in 3:
		var z := -1.6 + float(index) * 3.2
		_slab(Vector3(20.2, 1.3, z), Vector3(0.95, 1.7, 0.8), COLOR_CAB)
		_slab(Vector3(20.2, 1.95, z), Vector3(1.0, 0.12, 0.85), COLOR_DARK)
		_slab(Vector3(19.68, 1.42, z), Vector3(0.06, 0.5, 0.62), COLOR_SCREEN)
		_slab(Vector3(20.2, 0.9, z - 0.3), Vector3(0.7, 0.12, 0.3), COLOR_ORANGE)

	# A stool or two, and a chalk board sign by the steps.
	_barrel(Vector3(16.2, 0.72, 6.4), 0.3, 0.5, COLOR_RED)
	_slab(Vector3(15.4, 1.0, 9.2), Vector3(0.9, 1.0, 0.12), COLOR_DARK)
	_slab(Vector3(15.4, 1.0, 9.26), Vector3(0.7, 0.7, 0.02), COLOR_SCREEN.darkened(0.2))


func _bunkers() -> void:
	# Inflatable-style paintball bunkers, in team colours. Kept off the centre lane
	# (x ~2, z 8) and off the enemy's opening path.
	var spots := [
		[Vector3(7.0, 0.0, -5.0), 1.35, 1.55, COLOR_BLUE],
		[Vector3(-4.0, 0.0, -6.0), 1.15, 1.4, COLOR_RED],
		[Vector3(11.5, 0.0, 5.5), 1.25, 1.5, COLOR_ORANGE],
		[Vector3(-15.5, 0.0, 6.0), 1.1, 1.35, COLOR_BLUE],
		[Vector3(-9.0, 0.0, 2.0), 1.15, 1.4, COLOR_TEAL],
		[Vector3(15.0, 0.0, 12.5), 1.0, 1.25, COLOR_YELLOW],
		[Vector3(-20.0, 0.0, -3.0), 1.0, 1.3, COLOR_ORANGE],
	]
	for spot in spots:
		_bunker(spot[0], spot[1], spot[2], spot[3])


## Scattered paint splats. Cheap, and they sell the field as somewhere people play.
func _drone_paint() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1234
	var tints := [COLOR_RED, COLOR_BLUE, COLOR_YELLOW, COLOR_TEAL, COLOR_ORANGE]
	for index in 30:
		var at := Vector3(rng.randf_range(-20.5, 20.5), 0.055, rng.randf_range(-15.5, 15.5))
		_drum(at, rng.randf_range(0.16, 0.5), 0.02, tints[index % tints.size()], 7)


func _props() -> void:
	var rubble := [
		[Vector3(10.4, 0.16, 11.4), Vector3(0.7, 0.32, 0.5), COLOR_ASPHALT_LIGHT, 11],
		[Vector3(-6.4, 0.14, 6.2), Vector3(0.5, 0.28, 0.6), COLOR_ASPHALT_LIGHT, 23],
		[Vector3(18.6, 0.16, -2.0), Vector3(0.6, 0.32, 0.7), COLOR_ASPHALT_LIGHT, 51],
	]
	for item in rubble:
		_rock(item[0], item[1], item[2], item[3])

	_barrel(Vector3(-6.4, 0.45, -10.6), 0.38, 0.9, COLOR_TEAL)
	_barrel(Vector3(-5.4, 0.45, -10.6), 0.38, 0.9, COLOR_YELLOW)
	_barrel(Vector3(19.0, 0.45, 9.4), 0.38, 0.9, COLOR_BLUE)

	# A couple of paint crates waiting by the shop.
	_crate(Vector3(-14.4, 0.36, -10.4), Vector2(1.4, 1.1), 0.72, COLOR_PLY)
	_crate(Vector3(-14.4, 1.08, -10.4), Vector2(1.4, 1.1), 0.72, COLOR_ORANGE)


## A tree line just outside the fence, plus a few inside the corners for cover and depth.
func _treeline() -> void:
	var outside := [
		[Vector3(-26.0, -0.15, -6.0), 7.0, 3],
		[Vector3(-24.0, -0.15, 10.0), 6.2, 5],
		[Vector3(-14.0, -0.15, -23.0), 7.6, 7],
		[Vector3(2.0, -0.15, -25.0), 6.8, 11],
		[Vector3(16.0, -0.15, -22.0), 7.2, 13],
		[Vector3(27.0, -0.15, -8.0), 6.4, 17],
		[Vector3(26.0, -0.15, 9.0), 7.4, 19],
		[Vector3(14.0, -0.15, 23.0), 6.6, 23],
		[Vector3(-2.0, -0.15, 25.0), 7.0, 29],
		[Vector3(-18.0, -0.15, 22.0), 6.2, 31],
	]
	for tree in outside:
		_tree(tree[0], tree[1], tree[2])

	# Two inside the fence, out of the sight lanes.
	_tree(Vector3(-20.0, 0.0, 13.0), 5.4, 37)
	_tree(Vector3(19.6, 0.0, -14.4), 5.0, 41)


# --- builders --------------------------------------------------------------

func _bunker(base: Vector3, radius: float, height: float, color: Color) -> void:
	_collider_cylinder(base + Vector3(0.0, height * 0.5, 0.0), radius, height)
	_drum(base + Vector3(0.0, height * 0.5, 0.0), radius, height, color, 10)
	_drum(base + Vector3(0.0, height - 0.09, 0.0), radius * 1.06, 0.18, color.lightened(0.14), 10)
	_drum(base + Vector3(0.0, 0.09, 0.0), radius * 1.04, 0.18, color.darkened(0.18), 10)


func _tree(base: Vector3, height: float, seed: int) -> void:
	_collider_cylinder(base + Vector3(0.0, height * 0.25, 0.0), 0.26, height * 0.5)
	_drum(base + Vector3(0.0, height * 0.3, 0.0), 0.2, height * 0.6, COLOR_TRUNK, 6)

	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var crown := base + Vector3(0.0, height * 0.62, 0.0)
	for index in 3:
		var radius := (1.5 - float(index) * 0.32) * (height / 7.0)
		var offset := Vector3(
			rng.randf_range(-0.5, 0.5) * height * 0.12,
			float(index) * height * 0.16,
			rng.randf_range(-0.5, 0.5) * height * 0.12
		)
		var tint := COLOR_LEAF_A if index % 2 == 0 else COLOR_LEAF_B
		_sphere(crown + offset, radius, tint, 7, 4)


func _crate(center: Vector3, footprint: Vector2, height: float, color: Color) -> void:
	_collider(center, Vector3(footprint.x, height, footprint.y))
	_slab(center, Vector3(footprint.x - 0.06, height - 0.06, footprint.y - 0.06), color)
	var hx := footprint.x * 0.5 - 0.05
	var hz := footprint.y * 0.5 - 0.05
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_slab(center + Vector3(sx * hx, 0.0, sz * hz), Vector3(0.13, height, 0.13), color.darkened(0.22))
	_slab(center + Vector3(0.0, height * 0.5 + 0.02, 0.0), Vector3(footprint.x, 0.09, footprint.y), color.lightened(0.12))


func _rock(center: Vector3, size: Vector3, color: Color, seed: int) -> void:
	_slab(center, size, color, 0.11, seed)


func _barrel(center: Vector3, radius: float, height: float, color: Color) -> void:
	_collider_cylinder(center, radius, height)
	_drum(center, radius, height, color)
	_drum(center + Vector3(0.0, height * 0.5 - 0.06, 0.0), radius * 1.06, 0.1, color.darkened(0.2))
	_drum(center - Vector3(0.0, height * 0.5 - 0.06, 0.0), radius * 1.06, 0.1, color.darkened(0.2))


func _slab(center: Vector3, size: Vector3, color: Color, jitter := 0.0, seed := 0) -> void:
	LowPoly.append_box(_surface, center, size, color, jitter, seed)


func _drum(center: Vector3, radius: float, height: float, color: Color, sides := 6) -> void:
	LowPoly.append_cylinder(_surface, center, radius, height, color, sides)


func _sphere(center: Vector3, radius: float, color: Color, sides := 8, rings := 5) -> void:
	LowPoly.append_sphere(_surface, center, radius, color, sides, rings)


# --- collision -------------------------------------------------------------

func _collider(center: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	body.position = center
	add_child(body)


func _collider_cylinder(center: Vector3, radius: float, height: float) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var cylinder := CylinderShape3D.new()
	cylinder.radius = radius
	cylinder.height = height
	shape.shape = cylinder
	body.add_child(shape)
	body.position = center
	add_child(body)


# --- flush -----------------------------------------------------------------

func _flush() -> void:
	var visual := MeshInstance3D.new()
	visual.name = "Field"
	visual.mesh = _surface.commit()
	visual.material_override = LowPoly.vertex_paint()
	add_child(visual)
