extends RefCounted
## Faceted low-poly kit: flat-shaded primitives, vertex colours, cartoon materials.
##
## Every primitive is emitted with per-face normals and no vertex sharing, so the silhouette
## reads as flat facets instead of a smooth surface. The world still merges into one
## vertex-coloured ArrayMesh, so the whole lot stays a handful of draw calls.
##
## Style rules that matter: chunky proportions, saturated flat colour, a soft rim so edges
## catch light, and no textures at all.

const SIDES := 8

static var _mesh_cache: Dictionary = {}
static var _material_cache: Dictionary = {}


# --- materials -------------------------------------------------------------

static func paint(color: Color) -> StandardMaterial3D:
	var key := "paint|" + color.to_html()
	if not _material_cache.has(key):
		var material := StandardMaterial3D.new()
		material.albedo_color = color
		material.roughness = 0.62
		material.metallic = 0.0
		material.metallic_specular = 0.22
		material.rim_enabled = true
		material.rim = 0.22
		material.rim_tint = 0.5
		_material_cache[key] = material
	return _material_cache[key]


## Paint driven by per-vertex colour, for merged static geometry.
static func vertex_paint() -> StandardMaterial3D:
	if not _material_cache.has("vertex"):
		var material := StandardMaterial3D.new()
		material.vertex_color_use_as_albedo = true
		material.vertex_color_is_srgb = true
		material.roughness = 0.62
		material.metallic = 0.0
		material.metallic_specular = 0.22
		material.rim_enabled = true
		material.rim = 0.22
		material.rim_tint = 0.5
		_material_cache["vertex"] = material
	return _material_cache["vertex"]


## Additive light column used by loot markers and tracers.
static func beam(color: Color, alpha := 0.4) -> StandardMaterial3D:
	var key := "beam|%s|%.2f" % [color.to_html(), alpha]
	if not _material_cache.has(key):
		var material := StandardMaterial3D.new()
		material.albedo_color = Color(color.r, color.g, color.b, alpha)
		material.emission_enabled = true
		material.emission = color
		material.emission_energy_multiplier = 1.4
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		material.no_depth_test = false
		_material_cache[key] = material
	return _material_cache[key]


# --- primitives ------------------------------------------------------------

## Faceted box. `jitter` pushes each corner off-axis, which is what makes rocks and
## rubble look hand-cut instead of extruded.
static func box(size: Vector3, jitter := 0.0, seed := 0) -> ArrayMesh:
	var key := "box|%.3f|%.3f|%.3f|%.3f|%d" % [size.x, size.y, size.z, jitter, seed]
	if _mesh_cache.has(key):
		return _mesh_cache[key]
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	append_box(surface, Vector3.ZERO, size, Color.WHITE, jitter, seed)
	var mesh := surface.commit()
	_mesh_cache[key] = mesh
	return mesh


static func cylinder(radius: float, height: float, sides := SIDES) -> ArrayMesh:
	var key := "cyl|%.4f|%.4f|%d" % [radius, height, sides]
	if _mesh_cache.has(key):
		return _mesh_cache[key]
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	append_cylinder(surface, Vector3.ZERO, radius, height, Color.WHITE, sides)
	var mesh := surface.commit()
	_mesh_cache[key] = mesh
	return mesh


static func tapered_cylinder(
	r_top: float, r_bottom: float, height: float, sides := SIDES
) -> ArrayMesh:
	var key := "tcyl|%.4f|%.4f|%.4f|%d" % [r_top, r_bottom, height, sides]
	if _mesh_cache.has(key):
		return _mesh_cache[key]
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	append_tapered_cylinder(surface, Vector3.ZERO, r_top, r_bottom, height, Color.WHITE, sides)
	var mesh := surface.commit()
	_mesh_cache[key] = mesh
	return mesh


static func smooth_cylinder(
	r_top: float, r_bottom: float, height: float, sides := 18
) -> ArrayMesh:
	var key := "scyl|%.4f|%.4f|%.4f|%d" % [r_top, r_bottom, height, sides]
	if _mesh_cache.has(key):
		return _mesh_cache[key]
	var prim := CylinderMesh.new()
	prim.top_radius = r_top
	prim.bottom_radius = r_bottom
	prim.height = height
	prim.radial_segments = sides
	prim.rings = 2
	var surface := SurfaceTool.new()
	surface.create_from(prim, 0)
	surface.generate_normals()
	var mesh := surface.commit()
	_mesh_cache[key] = mesh
	return mesh


static func smooth_sphere(radius: float, segments := 18, rings := 10) -> ArrayMesh:
	var key := "ssph|%.4f|%d|%d" % [radius, segments, rings]
	if _mesh_cache.has(key):
		return _mesh_cache[key]
	var prim := SphereMesh.new()
	prim.radius = radius
	prim.height = radius * 2.0
	prim.radial_segments = segments
	prim.rings = rings
	var surface := SurfaceTool.new()
	surface.create_from(prim, 0)
	surface.generate_normals()
	var mesh := surface.commit()
	_mesh_cache[key] = mesh
	return mesh


static func sphere(radius: float, sides := 8, rings := 5) -> ArrayMesh:
	var key := "sph|%.4f|%d|%d" % [radius, sides, rings]
	if _mesh_cache.has(key):
		return _mesh_cache[key]
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	append_sphere(surface, Vector3.ZERO, radius, Color.WHITE, sides, rings)
	var mesh := surface.commit()
	_mesh_cache[key] = mesh
	return mesh


## Merge [center, size, color, jitter, seed] entries into one vertex-coloured mesh.
static func merged(parts: Array) -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for part in parts:
		append_box(
			surface,
			part[0] as Vector3,
			part[1] as Vector3,
			part[2] as Color,
			part[3] as float if part.size() > 3 else 0.0,
			part[4] as int if part.size() > 4 else 0
		)
	return surface.commit()


# --- builders --------------------------------------------------------------

static func append_box(
	surface: SurfaceTool,
	center: Vector3,
	size: Vector3,
	color: Color,
	jitter := 0.0,
	seed := 0
) -> void:
	var half := size * 0.5
	var corners: Array[Vector3] = []
	for index in 8:
		var corner := Vector3(
			half.x if (index & 1) != 0 else -half.x,
			half.y if (index & 2) != 0 else -half.y,
			half.z if (index & 4) != 0 else -half.z
		)
		if jitter > 0.0:
			corner += Vector3(
				_noise(index, seed, 1),
				_noise(index, seed, 2),
				_noise(index, seed, 3)
			) * jitter
		corners.append(corner + center)
	var faces := [
		[0, 1, 3, 2],  # -Z
		[4, 5, 7, 6],  # +Z
		[0, 1, 5, 4],  # -Y
		[2, 3, 7, 6],  # +Y
		[0, 2, 6, 4],  # -X
		[1, 3, 7, 5],  # +X
	]
	for face in faces:
		_quad(
			surface,
			corners[face[0]],
			corners[face[1]],
			corners[face[2]],
			corners[face[3]],
			center,
			color
		)


static func append_tapered_cylinder(
	surface: SurfaceTool,
	center: Vector3,
	r_top: float,
	r_bottom: float,
	height: float,
	color: Color,
	sides := SIDES
) -> void:
	var half := height * 0.5
	var top_ring: Array[Vector3] = []
	var bot_ring: Array[Vector3] = []
	for side in sides:
		var theta := TAU * float(side) / float(sides)
		var cx := cos(theta)
		var cz := sin(theta)
		top_ring.append(Vector3(cx * r_top, half, cz * r_top))
		bot_ring.append(Vector3(cx * r_bottom, -half, cz * r_bottom))
	for side in sides:
		var next := (side + 1) % sides
		_quad(
			surface,
			top_ring[side] + center,
			top_ring[next] + center,
			bot_ring[next] + center,
			bot_ring[side] + center,
			center,
			color
		)
	var top := center + Vector3(0.0, half, 0.0)
	for side in sides:
		var next := (side + 1) % sides
		_tri(surface, top, top_ring[side] + center, top_ring[next] + center, center, color)
	var bottom := center - Vector3(0.0, half, 0.0)
	for side in sides:
		var next := (side + 1) % sides
		_tri(surface, bottom, bot_ring[next] + center, bot_ring[side] + center, center, color)


static func append_cylinder(
	surface: SurfaceTool,
	center: Vector3,
	radius: float,
	height: float,
	color: Color,
	sides := SIDES
) -> void:
	var half := height * 0.5
	var ring: Array[Vector3] = []
	for side in sides:
		var theta := TAU * float(side) / float(sides)
		ring.append(Vector3(cos(theta) * radius, 0.0, sin(theta) * radius))
	for side in sides:
		var next := (side + 1) % sides
		_quad(
			surface,
			ring[side] + center + Vector3(0.0, half, 0.0),
			ring[next] + center + Vector3(0.0, half, 0.0),
			ring[next] + center - Vector3(0.0, half, 0.0),
			ring[side] + center - Vector3(0.0, half, 0.0),
			center,
			color
		)
	var top := center + Vector3(0.0, half, 0.0)
	for side in sides:
		var next := (side + 1) % sides
		_tri(surface, top, ring[side] + top, ring[next] + top, center, color)
	var bottom := center - Vector3(0.0, half, 0.0)
	for side in sides:
		var next := (side + 1) % sides
		_tri(surface, bottom, ring[next] + bottom, ring[side] + bottom, center, color)


static func append_sphere(
	surface: SurfaceTool,
	center: Vector3,
	radius: float,
	color: Color,
	sides := 8,
	rings := 5
) -> void:
	var rows: Array = []
	for ring in range(rings + 1):
		var phi := PI * float(ring) / float(rings)
		var y := cos(phi) * radius
		var r := sin(phi) * radius
		var row: Array[Vector3] = []
		for side in sides:
			var theta := TAU * float(side) / float(sides)
			row.append(Vector3(cos(theta) * r, y, sin(theta) * r))
		rows.append(row)
	for ring in rings:
		var upper: Array = rows[ring]
		var lower: Array = rows[ring + 1]
		for side in sides:
			var next := (side + 1) % sides
			if ring == 0:
				_tri(surface, upper[0] + center, lower[next] + center, lower[side] + center, center, color)
			elif ring == rings - 1:
				_tri(surface, upper[side] + center, upper[next] + center, lower[0] + center, center, color)
			else:
				_quad(
					surface,
					upper[side] + center,
					upper[next] + center,
					lower[next] + center,
					lower[side] + center,
					center,
					color
				)


# --- internals -------------------------------------------------------------

## Emit a triangle facing away from `center`. Godot treats clockwise triangles as
## front-facing, so the corrected winding is a-c-b (see docs T-007).
static func _tri(
	surface: SurfaceTool,
	a: Vector3,
	b: Vector3,
	c: Vector3,
	center: Vector3,
	color: Color
) -> void:
	var normal := (b - a).cross(c - a)
	if normal.length_squared() < 0.000000001:
		return
	normal = normal.normalized()
	if normal.dot((a + b + c) / 3.0 - center) < 0.0:
		var swap := b
		b = c
		c = swap
		normal = -normal
	surface.set_color(color)
	surface.set_normal(normal)
	surface.add_vertex(a)
	surface.set_color(color)
	surface.set_normal(normal)
	surface.add_vertex(c)
	surface.set_color(color)
	surface.set_normal(normal)
	surface.add_vertex(b)


static func _quad(
	surface: SurfaceTool,
	a: Vector3,
	b: Vector3,
	c: Vector3,
	d: Vector3,
	center: Vector3,
	color: Color
) -> void:
	var normal := (b - a).cross(c - a)
	if normal.length_squared() < 0.000000001:
		return
	normal = normal.normalized()
	if normal.dot((a + b + c + d) * 0.25 - center) < 0.0:
		var swap := b
		b = d
		d = swap
		normal = -normal
	_emit(surface, a, c, b, normal, color)
	_emit(surface, a, d, c, normal, color)


static func _emit(
	surface: SurfaceTool,
	a: Vector3,
	b: Vector3,
	c: Vector3,
	normal: Vector3,
	color: Color
) -> void:
	surface.set_color(color)
	surface.set_normal(normal)
	surface.add_vertex(a)
	surface.set_color(color)
	surface.set_normal(normal)
	surface.add_vertex(b)
	surface.set_color(color)
	surface.set_normal(normal)
	surface.add_vertex(c)


static func _noise(index: int, seed: int, channel: int) -> float:
	var value := sin(float(index * 37 + seed * 91 + channel * 53) * 12.9898) * 43758.5453
	return (value - floor(value)) * 2.0 - 1.0
