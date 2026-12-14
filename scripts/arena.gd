extends Node3D
## Builds the playable lot out of box primitives.
##
## Deliberately the same trade as the reference project: no imported meshes, no textures.
## Geometry is a handful of coloured boxes, so the whole arena is a readable text file.

const LOT := Vector2(44.0, 34.0)
const WALL_HEIGHT := 4.5

const COLOR_GROUND := Color("33383c")
const COLOR_PAINT := Color("cfc7ab")
const COLOR_WALL := Color("7d8184")
const COLOR_CONCRETE := Color("8b8d89")
const COLOR_CRATE := Color("8a4a2f")
const COLOR_METAL := Color("4a5560")
const COLOR_ACCENT := Color("d8c68f")

var _materials: Dictionary = {}


func _ready() -> void:
	build()


func build() -> void:
	_ground()
	_perimeter()
	_cover()


func _ground() -> void:
	_box(Vector3(0.0, -0.5, 0.0), Vector3(LOT.x, 1.0, LOT.y), COLOR_GROUND)
	# Parking bay paint, visual only.
	for index in 5:
		var x := -13.0 + index * 3.4
		_box(Vector3(x, 0.02, 9.0), Vector3(0.16, 0.04, 5.4), COLOR_PAINT, false)
	# Service lane down the middle.
	_box(Vector3(0.0, 0.02, -1.0), Vector3(LOT.x - 1.0, 0.04, 4.0), Color("35383b"), false)


func _perimeter() -> void:
	var half_x := LOT.x * 0.5
	var half_z := LOT.y * 0.5
	_box(Vector3(0.0, WALL_HEIGHT * 0.5, -half_z), Vector3(LOT.x, WALL_HEIGHT, 0.6), COLOR_WALL)
	_box(Vector3(0.0, WALL_HEIGHT * 0.5, half_z), Vector3(LOT.x, WALL_HEIGHT, 0.6), COLOR_WALL)
	_box(Vector3(-half_x, WALL_HEIGHT * 0.5, 0.0), Vector3(0.6, WALL_HEIGHT, LOT.y), COLOR_WALL)
	_box(Vector3(half_x, WALL_HEIGHT * 0.5, 0.0), Vector3(0.6, WALL_HEIGHT, LOT.y), COLOR_WALL)


func _cover() -> void:
	# Long low wall splitting the lot, with a gap to run through.
	_box(Vector3(-9.0, 0.7, 3.0), Vector3(12.0, 1.4, 0.7), COLOR_CONCRETE)
	_box(Vector3(9.5, 0.7, 3.0), Vector3(7.0, 1.4, 0.7), COLOR_CONCRETE)

	# Shipping container.
	_box(Vector3(-13.0, 1.6, -9.5), Vector3(9.0, 3.2, 3.4), Color("3d5a52"))
	_box(Vector3(-13.0, 3.24, -9.5), Vector3(9.2, 0.08, 3.6), COLOR_METAL, false)

	# Concrete pillars.
	for spot in [Vector2(8.0, -6.0), Vector2(-2.0, -6.0), Vector2(8.0, -13.0), Vector2(-2.0, -13.0)]:
		_box(Vector3(spot.x, WALL_HEIGHT * 0.5, spot.y), Vector3(1.1, WALL_HEIGHT, 1.1), COLOR_CONCRETE)

	# Crate stacks.
	var stacks := [Vector2(14.0, 4.0), Vector2(16.2, 4.4), Vector2(-17.0, 7.0), Vector2(4.0, 11.0)]
	for index in stacks.size():
		var base: Vector2 = stacks[index]
		var height := 1.5 if index % 2 == 0 else 1.0
		_box(Vector3(base.x, height * 0.5, base.y), Vector3(1.5, height, 1.5), COLOR_CRATE)
		if index % 2 == 0:
			_box(Vector3(base.x + 0.1, height + 0.75, base.y - 0.1), Vector3(1.5, 1.5, 1.5), COLOR_CRATE)

	# Sandbag line by the south wall.
	_box(Vector3(6.0, 0.5, 14.0), Vector3(6.0, 1.0, 1.0), COLOR_ACCENT)


func _box(center: Vector3, size: Vector3, color: Color, collide := true) -> Node3D:
	var root: Node3D
	if collide:
		var body := StaticBody3D.new()
		body.collision_layer = 1
		body.collision_mask = 0
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = size
		shape.shape = box
		body.add_child(shape)
		root = body
	else:
		root = Node3D.new()

	var visual := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = _material(color)
	visual.mesh = mesh
	root.add_child(visual)
	root.position = center
	add_child(root)
	return root


func _material(color: Color) -> StandardMaterial3D:
	var key := color.to_html()
	if not _materials.has(key):
		var material := StandardMaterial3D.new()
		material.albedo_color = color
		material.roughness = 0.9
		material.metallic = 0.0
		_materials[key] = material
	return _materials[key]
