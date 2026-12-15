extends RefCounted
## Procedural ABS brick kit: rounded box meshes, studs, and glossy plastic materials.
##
## The whole look is generated here, so the project still has no imported meshes and no
## textures. A "brick" is a box with a rounded edge (the bevel is what catches the specular
## highlight that reads as moulded plastic); a "stud" is the cylinder on top.
##
## Every static brick in the arena merges into one ArrayMesh with vertex colours, so the
## whole lot costs a handful of draw calls. Actor parts stay separate because they need
## per-instance materials for hit flashes.

const STUD_PITCH := 0.4        # one LEGO stud pitch, sized against a 1.8 m minifig
const STUD_RADIUS := 0.115
const STUD_HEIGHT := 0.075
const BEVEL := 0.045

static var _mesh_cache: Dictionary = {}
static var _material_cache: Dictionary = {}


# --- materials -------------------------------------------------------------

static func plastic(color: Color) -> StandardMaterial3D:
	var key := "plastic|" + color.to_html()
	if not _material_cache.has(key):
		var material := StandardMaterial3D.new()
		material.albedo_color = color
		material.roughness = 0.46
		material.metallic = 0.0
		material.metallic_specular = 0.38
		material.clearcoat_enabled = true
		material.clearcoat = 0.12
		material.clearcoat_roughness = 0.5
		_material_cache[key] = material
	return _material_cache[key]


## Plastic driven by per-vertex colour, for merged static geometry.
static func vertex_plastic() -> StandardMaterial3D:
	if not _material_cache.has("vertex"):
		var material := StandardMaterial3D.new()
		material.vertex_color_use_as_albedo = true
		material.vertex_color_is_srgb = true
		material.roughness = 0.46
		material.metallic = 0.0
		material.metallic_specular = 0.38
		material.clearcoat_enabled = true
		material.clearcoat = 0.12
		material.clearcoat_roughness = 0.5
		_material_cache["vertex"] = material
	return _material_cache["vertex"]


# --- primitives ------------------------------------------------------------

static func stud_mesh() -> CylinderMesh:
	if not _mesh_cache.has("stud"):
		var mesh := CylinderMesh.new()
		mesh.top_radius = STUD_RADIUS
		mesh.bottom_radius = STUD_RADIUS
		mesh.height = STUD_HEIGHT
		mesh.radial_segments = 10
		mesh.rings = 1
		_mesh_cache["stud"] = mesh
	return _mesh_cache["stud"]


static func drum_mesh(radius: float, height: float) -> CylinderMesh:
	var key := "drum|%.4f|%.4f" % [radius, height]
	if not _mesh_cache.has(key):
		var mesh := CylinderMesh.new()
		mesh.top_radius = radius
		mesh.bottom_radius = radius
		mesh.height = maxf(0.001, height)
		mesh.radial_segments = 18
		mesh.rings = 1
		_mesh_cache[key] = mesh
	return _mesh_cache[key]


## Chamfered box, centred on the origin. Cached by dimensions.
static func box(size: Vector3, radius := BEVEL, samples := 1) -> ArrayMesh:
	var key := "box|%.4f|%.4f|%.4f|%.4f|%d" % [size.x, size.y, size.z, radius, samples]
	if _mesh_cache.has(key):
		return _mesh_cache[key]
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	append_box(surface, Vector3.ZERO, size, Color.WHITE, radius, samples)
	var mesh := surface.commit()
	_mesh_cache[key] = mesh
	return mesh


## Merge a list of [center, size, color, radius] into one vertex-coloured mesh.
static func merged(parts: Array) -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for part in parts:
		append_box(
			surface,
			part[0] as Vector3,
			part[1] as Vector3,
			part[2] as Color,
			part[3] as float if part.size() > 3 else BEVEL
		)
	return surface.commit()


static func append_box(
	surface: SurfaceTool,
	center: Vector3,
	size: Vector3,
	color: Color,
	radius := BEVEL,
	samples := 1
) -> void:
	var half := size * 0.5
	var r := clampf(radius, 0.0, minf(half.x, minf(half.y, half.z)))
	var inner := half - Vector3(r, r, r)
	for axis in 3:
		for side in [1.0, -1.0]:
			_append_face(surface, center, half, inner, r, axis, side, color, maxi(samples, 1))


static func _append_face(
	surface: SurfaceTool,
	center: Vector3,
	half: Vector3,
	inner: Vector3,
	r: float,
	axis: int,
	side: float,
	color: Color,
	samples: int
) -> void:
	var u_axis := (axis + 1) % 3
	var v_axis := (axis + 2) % 3
	if side < 0.0:
		var swap := u_axis
		u_axis = v_axis
		v_axis = swap
	var face_normal := Vector3.ZERO
	face_normal[axis] = side

	var u_coords := _axis_coords(inner[u_axis], r, samples)
	var v_coords := _axis_coords(inner[v_axis], r, samples)

	for i in u_coords.size() - 1:
		for j in v_coords.size() - 1:
			var a := _surface_point(half, inner, r, axis, side, face_normal, u_axis, u_coords[i], v_axis, v_coords[j])
			var b := _surface_point(half, inner, r, axis, side, face_normal, u_axis, u_coords[i + 1], v_axis, v_coords[j])
			var c := _surface_point(half, inner, r, axis, side, face_normal, u_axis, u_coords[i + 1], v_axis, v_coords[j + 1])
			var d := _surface_point(half, inner, r, axis, side, face_normal, u_axis, u_coords[i], v_axis, v_coords[j + 1])
			# Godot's front faces are clockwise, so emit each quad a-c-b / a-d-c.
			_vertex(surface, a, color, center)
			_vertex(surface, c, color, center)
			_vertex(surface, b, color, center)
			_vertex(surface, a, color, center)
			_vertex(surface, d, color, center)
			_vertex(surface, c, color, center)


## Samples along one axis: dense across the bevel, one span across the flat middle.
static func _axis_coords(inner: float, r: float, samples: int) -> Array:
	var out: Array = []
	for index in range(samples, -1, -1):
		out.append(-inner - r * float(index) / float(samples))
	out.append(inner)
	for index in range(1, samples + 1):
		out.append(inner + r * float(index) / float(samples))
	return out


## Project a point on the box surface onto the rounded box. Returns [position, normal].
static func _surface_point(
	half: Vector3,
	inner: Vector3,
	r: float,
	axis: int,
	side: float,
	face_normal: Vector3,
	u_axis: int,
	u: float,
	v_axis: int,
	v: float
) -> Array:
	var point := Vector3.ZERO
	point[axis] = half[axis] * side
	point[u_axis] = u
	point[v_axis] = v
	var clamped := point.clamp(-inner, inner)
	var offset := point - clamped
	if offset.length_squared() < 0.0000000001:
		return [point, face_normal]
	var normal := offset.normalized()
	return [clamped + normal * r, normal]


static func _vertex(surface: SurfaceTool, data: Array, color: Color, center: Vector3) -> void:
	surface.set_color(color)
	surface.set_normal(data[1])
	surface.add_vertex(data[0] + center)
