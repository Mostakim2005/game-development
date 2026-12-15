extends Node3D
## Brick-built arena: every wall, crate and pillar is a rounded ABS brick.
##
## All static geometry merges into a single vertex-coloured mesh (one draw call) and every
## stud in the level lives in one MultiMesh (a second draw call), so the detail is free.
## Collision stays as plain boxes and cylinders, which is what the AI and hitscan trace
## against; the bricks themselves are decoration.

const Brick := preload("res://scripts/brick.gd")

const LOT := Vector2(44.0, 34.0)
const LOT_TOP := 0.0
const WALL_HEIGHT := 4.5
const COURSE := 0.5
const SEAM := 0.02
const BEVEL := 0.045

# Warm tan baseplate under light grey walls: the warm/cool split is what stops the lot
# reading as one flat grey sheet, and it is the classic construction-set pairing.
const COLOR_BASE := Color("b09b73")
const COLOR_PAINT := Color("f3eee0")
const COLOR_TILE := Color("8a7a5f")
const COLOR_GRAY := Color("bcc1c3")
const COLOR_DARK := Color("3d434a")
const COLOR_TABLE := Color("454e55")
const COLOR_YELLOW := Color("f0c024")
const COLOR_RED := Color("b8322a")
const COLOR_BLUE := Color("2a4f9e")
const COLOR_GREEN := Color("2f7d4a")
const COLOR_TEAL := Color("2f6f6a")
const COLOR_ORANGE := Color("e8832a")
const COLOR_WHITE := Color("e9eae4")

var _parts: Array = []
var _studs: Array = []
var _drums: Array = []


func _ready() -> void:
	build()


func build() -> void:
	_ground()
	_perimeter()
	_cover()
	_props()
	_flush()


# --- level -----------------------------------------------------------------

func _ground() -> void:
	# A big table under the lot, so the model never floats in a void.
	_brick(Vector3(0.0, -1.5, 0.0), Vector3(180.0, 1.0, 180.0), COLOR_TABLE, 0.0)
	_collider(Vector3(0.0, -0.5, 0.0), Vector3(LOT.x, 1.0, LOT.y))
	_brick(Vector3(0.0, -0.5, 0.0), Vector3(LOT.x, 1.0, LOT.y), COLOR_BASE, 0.0)
	# Baseplate studs, every other pitch: full-density studs shimmer at 1.5 m eye height.
	_stud_grid(Vector3.ZERO, LOT, LOT_TOP, COLOR_BASE.darkened(0.03), 2)

	# Parking bays, as smooth tiles flush with the stud tops.
	for index in 5:
		var x := -13.0 + index * 3.4
		_brick(Vector3(x, 0.035, 9.0), Vector3(0.34, 0.07, 5.4), COLOR_PAINT)
	_brick(Vector3(0.0, 0.035, 9.0), Vector3(15.2, 0.07, 0.34), COLOR_PAINT)

	# Service lane down the middle, darker tiles.
	_brick(Vector3(0.0, 0.03, -1.0), Vector3(LOT.x - 1.0, 0.06, 4.0), COLOR_TILE)


func _perimeter() -> void:
	var half_x := LOT.x * 0.5
	var half_z := LOT.y * 0.5
	_wall(Vector3(0.0, WALL_HEIGHT * 0.5, -half_z), Vector3(LOT.x, WALL_HEIGHT, 0.6), COLOR_GRAY, COLOR_BLUE)
	_wall(Vector3(0.0, WALL_HEIGHT * 0.5, half_z), Vector3(LOT.x, WALL_HEIGHT, 0.6), COLOR_GRAY, COLOR_RED)
	_wall(Vector3(-half_x, WALL_HEIGHT * 0.5, 0.0), Vector3(0.6, WALL_HEIGHT, LOT.y), COLOR_GRAY, COLOR_YELLOW)
	_wall(Vector3(half_x, WALL_HEIGHT * 0.5, 0.0), Vector3(0.6, WALL_HEIGHT, LOT.y), COLOR_GRAY, COLOR_GREEN)


func _cover() -> void:
	# Low barrier splitting the lot, with a gap to run through.
	_wall(Vector3(-9.0, 0.7, 3.0), Vector3(12.0, 1.4, 0.72), COLOR_GRAY, COLOR_YELLOW)
	_wall(Vector3(9.5, 0.7, 3.0), Vector3(7.0, 1.4, 0.72), COLOR_GRAY, COLOR_YELLOW)

	_container(Vector3(-13.0, 1.6, -9.5), Vector3(9.0, 3.2, 3.4))

	for spot in [Vector2(8.0, -6.0), Vector2(-2.0, -6.0), Vector2(8.0, -13.0), Vector2(-2.0, -13.0)]:
		_round_stack(Vector3(spot.x, 0.0, spot.y), 0.5, WALL_HEIGHT, COLOR_GRAY, COLOR_YELLOW)

	# Crate stacks.
	_crate(Vector3(14.0, 0.72, 4.0), Vector2(1.6, 1.6), 1.44, COLOR_YELLOW)
	_crate(Vector3(14.0, 2.16, 4.0), Vector2(1.6, 1.6), 1.44, COLOR_RED)
	_crate(Vector3(16.2, 0.5, 4.4), Vector2(1.6, 1.6), 1.0, COLOR_BLUE)
	_crate(Vector3(-17.0, 0.72, 7.0), Vector2(1.6, 1.6), 1.44, COLOR_RED)
	_crate(Vector3(4.0, 0.72, 11.0), Vector2(1.6, 1.6), 1.44, COLOR_GREEN)

	# Brick barrier by the south wall.
	_wall(Vector3(6.0, 0.5, 14.0), Vector3(6.0, 1.0, 0.8), COLOR_ORANGE, COLOR_WHITE)


func _props() -> void:
	# Loose bricks. The lot is a construction site, not a showroom.
	var loose := [
		[Vector3(10.4, 0.24, 11.4), Vector3(0.8, 0.48, 0.4), COLOR_BLUE],
		[Vector3(11.3, 0.24, 11.9), Vector3(0.4, 0.48, 0.4), COLOR_YELLOW],
		[Vector3(-6.4, 0.24, 6.2), Vector3(0.8, 0.48, 0.4), COLOR_RED],
		[Vector3(-4.0, 0.24, -3.6), Vector3(1.2, 0.48, 0.4), COLOR_WHITE],
		[Vector3(18.6, 0.24, -2.0), Vector3(0.4, 0.48, 0.8), COLOR_ORANGE],
		[Vector3(-18.0, 0.24, 1.0), Vector3(0.8, 0.48, 0.8), COLOR_GREEN],
	]
	for item in loose:
		var spot: Vector3 = item[0]
		var size: Vector3 = item[1]
		_brick(spot, size, item[2])


func _container(center: Vector3, size: Vector3) -> void:
	_collider(center, size)
	var courses := 7
	var course_h := size.y / float(courses)
	for course in courses:
		var y := center.y - size.y * 0.5 + course_h * (float(course) + 0.5)
		var tint := COLOR_TEAL.lightened(0.04) if course % 2 == 1 else COLOR_TEAL
		_brick(Vector3(center.x, y, center.z), Vector3(size.x - SEAM, course_h - SEAM, size.z - SEAM), tint)
	# Corner posts and door trim.
	for offset in [Vector2(-1.0, -1.0), Vector2(1.0, -1.0), Vector2(-1.0, 1.0), Vector2(1.0, 1.0)]:
		_brick(
			Vector3(center.x + offset.x * (size.x * 0.5 - 0.08), center.y, center.z + offset.y * (size.z * 0.5 - 0.08)),
			Vector3(0.16, size.y - 0.06, 0.16),
			COLOR_DARK,
			0.02
		)
	# Door seam and handle on the south face.
	_brick(Vector3(center.x, center.y, center.z + size.z * 0.5 + 0.01), Vector3(0.12, size.y - 0.2, 0.04), COLOR_DARK, 0.01)
	_brick(Vector3(center.x - 0.6, center.y - 0.4, center.z + size.z * 0.5 + 0.03), Vector3(0.5, 0.1, 0.06), COLOR_YELLOW, 0.01)
	_stud_grid(center, Vector2(size.x, size.z), center.y + size.y * 0.5, COLOR_TEAL, 1)


# --- builders --------------------------------------------------------------

## Running-bond brick wall, merged geometry plus a single box collider.
func _wall(center: Vector3, size: Vector3, base: Color, accent: Color) -> void:
	_collider(center, size)
	var horizontal := size.x >= size.z
	var run := size.x if horizontal else size.z
	var thickness := size.z if horizontal else size.x
	var courses := maxi(1, int(round(size.y / COURSE)))
	var course_h := size.y / float(courses)
	var brick_len := 2.4
	for course in courses:
		var y := center.y - size.y * 0.5 + course_h * (float(course) + 0.5)
		var color := base
		if course == courses - 2:
			color = accent
		elif course % 3 == 1:
			color = base.darkened(0.05)
		var limit := brick_len if course % 2 == 0 else brick_len * 0.5
		var travelled := 0.0
		while travelled < run - 0.05:
			var length := minf(limit, run - travelled)
			var along := travelled + length * 0.5 - run * 0.5
			var pos := Vector3(center.x + along, y, center.z) if horizontal else Vector3(center.x, y, center.z + along)
			var brick := Vector3(length - SEAM, course_h - SEAM, thickness - SEAM) if horizontal else Vector3(thickness - SEAM, course_h - SEAM, length - SEAM)
			_parts.append([pos, brick, color, BEVEL])
			travelled += length
			limit = brick_len
	var top := center.y + size.y * 0.5
	if horizontal:
		_stud_grid(Vector3(center.x, 0.0, center.z), Vector2(run, 0.0), top, base, 1)
	else:
		_stud_grid(Vector3(center.x, 0.0, center.z), Vector2(0.0, run), top, base, 1)


func _crate(center: Vector3, footprint: Vector2, height: float, color: Color) -> void:
	_collider(center, Vector3(footprint.x, height, footprint.y))
	var courses := maxi(1, int(round(height / 0.48)))
	var course_h := height / float(courses)
	for course in courses:
		var y := center.y - height * 0.5 + course_h * (float(course) + 0.5)
		var tint := color if course % 2 == 0 else color.darkened(0.04)
		# Two bricks per course; alternate which axis is split so the seams stagger.
		var split_x := course % 2 == 0
		for piece in 2:
			var along := (float(piece) - 0.5) * 0.5
			var pos := Vector3(center.x + along * footprint.x, y, center.z) if split_x else Vector3(center.x, y, center.z + along * footprint.y)
			var brick := Vector3(footprint.x * 0.5 - SEAM, course_h - SEAM, footprint.y - SEAM) if split_x else Vector3(footprint.x - SEAM, course_h - SEAM, footprint.y * 0.5 - SEAM)
			_parts.append([pos, brick, tint, BEVEL])
	_stud_grid(center, footprint, center.y + height * 0.5, color, 1)


func _round_stack(base: Vector3, radius: float, height: float, base_color: Color, accent: Color) -> void:
	_collider_cylinder(base + Vector3(0.0, height * 0.5, 0.0), radius, height)
	var courses := maxi(1, int(round(height / COURSE)))
	var course_h := height / float(courses)
	for course in courses:
		var color := accent if course == courses - 1 else base_color
		_drums.append([
			base + Vector3(0.0, course_h * (float(course) + 0.5), 0.0),
			radius,
			course_h - SEAM,
			color,
		])
	_studs.append([base + Vector3(0.0, height, 0.0), accent])


func _brick(center: Vector3, size: Vector3, color: Color, radius := BEVEL) -> void:
	_parts.append([center, size, color, radius])


func _stud_grid(center: Vector3, footprint: Vector2, top: float, color: Color, step := 1) -> void:
	var pitch := Brick.STUD_PITCH * float(step)
	# A zero-sized axis means a single row, which is how wall caps get their studs.
	var count_x := maxi(1, int(round(footprint.x / pitch))) if footprint.x > 0.01 else 1
	var count_z := maxi(1, int(round(footprint.y / pitch))) if footprint.y > 0.01 else 1
	var offset_x := 0.0 if count_x == 1 else (count_x - 1) * pitch * 0.5
	var offset_z := 0.0 if count_z == 1 else (count_z - 1) * pitch * 0.5
	for x in count_x:
		for z in count_z:
			_studs.append([
				Vector3(center.x - offset_x + float(x) * pitch, top, center.z - offset_z + float(z) * pitch),
				color,
			])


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
	visual.name = "Bricks"
	visual.mesh = Brick.merged(_parts)
	visual.material_override = Brick.vertex_plastic()
	add_child(visual)

	_commit_studs()
	_commit_drums()


func _commit_studs() -> void:
	if _studs.is_empty():
		return
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = Brick.stud_mesh()
	multimesh.instance_count = _studs.size()
	for index in _studs.size():
		var entry: Array = _studs[index]
		var position: Vector3 = entry[0] + Vector3(0.0, Brick.STUD_HEIGHT * 0.5 - 0.004, 0.0)
		multimesh.set_instance_transform(index, Transform3D(Basis(), position))
		multimesh.set_instance_color(index, entry[1])
	var instance := MultiMeshInstance3D.new()
	instance.name = "Studs"
	instance.multimesh = multimesh
	instance.material_override = Brick.vertex_plastic()
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)


func _commit_drums() -> void:
	if _drums.is_empty():
		return
	var groups: Dictionary = {}
	for entry in _drums:
		var radius: float = entry[1]
		var height: float = entry[2]
		var key := "%.3f|%.3f" % [radius, height]
		if not groups.has(key):
			groups[key] = []
		groups[key].append(entry)
	for key in groups:
		var entries: Array = groups[key]
		var first: Array = entries[0]
		var multimesh := MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.use_colors = true
		multimesh.mesh = Brick.drum_mesh(first[1] as float, first[2] as float)
		multimesh.instance_count = entries.size()
		for index in entries.size():
			var entry: Array = entries[index]
			multimesh.set_instance_transform(index, Transform3D(Basis(), entry[0] as Vector3))
			multimesh.set_instance_color(index, entry[3] as Color)
		var instance := MultiMeshInstance3D.new()
		instance.name = "Drums"
		instance.multimesh = multimesh
		instance.material_override = Brick.vertex_plastic()
		add_child(instance)
