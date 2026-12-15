extends RefCounted
## Physically distinct, anatomically accurate low-poly AK variants:
##   0 (Key 1): Classic AK-74 (5.45x39mm) — 90 deg gas block, long 2-chamber slotted muzzle brake,
##              palm-swell wood handguard, gentler-curve bakelite mag, stock lightening cuts.
##   1 (Key 2): Historical AK-47 / AKM (7.62x39mm) — 45 deg angled gas block, short slant brake,
##              deeply curved steel banana mag, classic dark wood furniture, heavier damage/recoil.
##   2 (Key 3): Modern Tactical AK-74M / AK-105 — matte black polymer, picatinny railed handguard,
##              angled foregrip, black polymer mag, top rail + glowing red-dot reflex optic.
##
## Supports optional drop-in `.glb` overrides at `res://assets/models/weapons/<slug>.glb`.

const LowPoly := preload("res://scripts/lowpoly.gd")

enum Variant { AK74, AK47, AK74M }

const SPECS := {
	Variant.AK74: {
		"slug": "ak74",
		"name": "AK-74 (5.45mm)",
		"damage": 18,
		"fire_interval": 0.10,
		"speed": 450.0,
		"recoil": 0.042,
		"spread": 0.008,
		"scoped_spread": 0.0018,
		"mag": 30,
	},
	Variant.AK47: {
		"slug": "ak47",
		"name": "AK-47 / AKM (7.62mm)",
		"damage": 25,
		"fire_interval": 0.112,
		"speed": 390.0,
		"recoil": 0.056,
		"spread": 0.010,
		"scoped_spread": 0.0022,
		"mag": 30,
	},
	Variant.AK74M: {
		"slug": "ak74m",
		"name": "AK-74M Tactical",
		"damage": 18,
		"fire_interval": 0.092,
		"speed": 465.0,
		"recoil": 0.036,
		"spread": 0.0065,
		"scoped_spread": 0.0012,
		"mag": 30,
	},
}


static func build_mesh(parent: Node3D, variant: int) -> Dictionary:
	var spec: Dictionary = SPECS.get(variant, SPECS[Variant.AK74])
	var glb_path := "res://assets/models/weapons/%s.glb" % spec["slug"]
	if ResourceLoader.exists(glb_path):
		var scene := load(glb_path) as PackedScene
		if scene != null:
			parent.add_child(scene.instantiate())
			return _attach_muzzle(parent, -0.78)

	var dark := LowPoly.paint(Color("22262b"))
	var steel := LowPoly.paint(Color("3f454b"))
	var chrome := LowPoly.paint(Color("666d73"))
	var wood_ak74 := LowPoly.paint(Color("875330"))
	var wood_ak47 := LowPoly.paint(Color("5d3820"))
	var bakelite := LowPoly.paint(Color("9a4b25"))
	var polymer := LowPoly.paint(Color("1e2226"))

	var furniture := polymer if variant == Variant.AK74M else (wood_ak47 if variant == Variant.AK47 else wood_ak74)

	# Stamped receiver + dust cover + charging handle + trigger guard.
	_part(parent, Vector3(0.068, 0.092, 0.34), dark, Vector3(0.0, 0.04, -0.14))
	_part(parent, Vector3(0.062, 0.036, 0.28), steel, Vector3(0.0, 0.098, -0.14))
	_part(parent, Vector3(0.025, 0.016, 0.045), chrome, Vector3(0.042, 0.075, -0.18))
	_part(parent, Vector3(0.024, 0.04, 0.09), dark, Vector3(0.0, -0.015, -0.09))
	# Pistol grip (ergonomic angle).
	_part(parent, Vector3(0.044, 0.13, 0.058), furniture, Vector3(0.0, -0.055, -0.02), Vector3(0.30, 0.0, 0.0))

	# Buttstock (variant-specific).
	if variant == Variant.AK74M:
		# Side-folding black polymer stock.
		_part(parent, Vector3(0.048, 0.105, 0.26), polymer, Vector3(0.0, 0.018, 0.15), Vector3(-0.06, 0.0, 0.0))
		_part(parent, Vector3(0.052, 0.125, 0.028), dark, Vector3(0.0, 0.01, 0.28))
	else:
		_part(parent, Vector3(0.052, 0.11, 0.26), furniture, Vector3(0.0, 0.012, 0.15), Vector3(-0.09, 0.0, 0.0))
		if variant == Variant.AK74:
			# Iconic AK-74 oval lightening-cut recess on both sides of the buttstock.
			_part(parent, Vector3(0.058, 0.036, 0.13), dark, Vector3(0.0, 0.012, 0.16), Vector3(-0.09, 0.0, 0.0))

	# Rear tangent sight block.
	_part(parent, Vector3(0.046, 0.032, 0.065), dark, Vector3(0.0, 0.118, -0.30))

	# Handguard & upper gas tube (variant-specific).
	if variant == Variant.AK74M:
		# Picatinny railed handguard + angled foregrip.
		_part(parent, Vector3(0.072, 0.076, 0.23), polymer, Vector3(0.0, 0.052, -0.41))
		_part(parent, Vector3(0.036, 0.02, 0.22), dark, Vector3(0.0, 0.098, -0.41))
		_part(parent, Vector3(0.034, 0.065, 0.10), polymer, Vector3(0.0, -0.008, -0.43), Vector3(0.35, 0.0, 0.0))
		# Top picatinny rail + open reflex red-dot optic with glowing reticle.
		_part(parent, Vector3(0.034, 0.016, 0.20), dark, Vector3(0.0, 0.122, -0.14))
		_part(parent, Vector3(0.052, 0.022, 0.085), dark, Vector3(0.0, 0.142, -0.14))
		_part(parent, Vector3(0.008, 0.046, 0.055), dark, Vector3(-0.024, 0.172, -0.14))
		_part(parent, Vector3(0.008, 0.046, 0.055), dark, Vector3(0.024, 0.172, -0.14))
		_part(parent, Vector3(0.056, 0.008, 0.055), dark, Vector3(0.0, 0.195, -0.14))
		var dot_mat := StandardMaterial3D.new()
		dot_mat.albedo_color = Color("ff2e2e")
		dot_mat.emission_enabled = true
		dot_mat.emission = Color("ff2e2e")
		dot_mat.emission_energy_multiplier = 3.2
		dot_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		var dot := MeshInstance3D.new()
		dot.mesh = LowPoly.sphere(0.0045, 6, 3)
		dot.material_override = dot_mat
		dot.position = Vector3(0.0, 0.172, -0.14)
		parent.add_child(dot)
	elif variant == Variant.AK74:
		# AK-74 palm-swell lower handguard + vented upper wood handguard.
		_part(parent, Vector3(0.074, 0.052, 0.22), furniture, Vector3(0.0, 0.034, -0.41))
		_part(parent, Vector3(0.082, 0.038, 0.11), furniture, Vector3(0.0, 0.036, -0.39))
		_part(parent, Vector3(0.058, 0.038, 0.19), furniture, Vector3(0.0, 0.082, -0.41))
	else:
		# Slim historical AK-47/AKM wood handguard.
		_part(parent, Vector3(0.064, 0.050, 0.22), furniture, Vector3(0.0, 0.034, -0.41))
		_part(parent, Vector3(0.054, 0.038, 0.19), furniture, Vector3(0.0, 0.080, -0.41))

	# Gas tube + Gas block (90 deg vertical on AK-74/AK-74M vs 45 deg angled on AK-47/AKM).
	_cyl(parent, 0.015, 0.20, steel, Vector3(0.0, 0.088, -0.43), Vector3(PI * 0.5, 0.0, 0.0))
	if variant == Variant.AK47:
		_part(parent, Vector3(0.032, 0.058, 0.042), dark, Vector3(0.0, 0.074, -0.55), Vector3(-0.68, 0.0, 0.0))
	else:
		_part(parent, Vector3(0.032, 0.062, 0.034), dark, Vector3(0.0, 0.074, -0.55))

	# Tapered barrel + hooded front sight tower + variant-specific muzzle device.
	_tcyl(parent, 0.012, 0.016, 0.36, steel, Vector3(0.0, 0.055, -0.57), Vector3(PI * 0.5, 0.0, 0.0))
	_part(parent, Vector3(0.022, 0.068, 0.024), dark, Vector3(0.0, 0.098, -0.68))

	var muzzle_z := -0.76
	if variant == Variant.AK47:
		# Short slanted AKM muzzle brake.
		_cyl(parent, 0.017, 0.048, dark, Vector3(0.0, 0.055, -0.75), Vector3(PI * 0.5, 0.0, 0.0))
		muzzle_z = -0.78
	else:
		# Iconic long two-chamber slotted AK-74 expansion muzzle brake on thick 24mm collar.
		_cyl(parent, 0.022, 0.032, steel, Vector3(0.0, 0.055, -0.72), Vector3(PI * 0.5, 0.0, 0.0))
		_cyl(parent, 0.020, 0.095, dark, Vector3(0.0, 0.055, -0.775), Vector3(PI * 0.5, 0.0, 0.0))
		muzzle_z = -0.83

	# Magazine: deeply curved steel banana mag (AK-47) vs gentler bakelite/polymer (AK-74 / AK-74M).
	var mag_mat := polymer if variant == Variant.AK74M else (steel if variant == Variant.AK47 else bakelite)
	var curve_top := -0.24 if variant == Variant.AK47 else -0.14
	var curve_bot := -0.48 if variant == Variant.AK47 else -0.28
	_part(parent, Vector3(0.044, 0.14, 0.082), mag_mat, Vector3(0.0, -0.07, -0.22), Vector3(curve_top, 0.0, 0.0))
	_part(parent, Vector3(0.042, 0.13, 0.080), mag_mat, Vector3(0.0, -0.185, -0.265 if variant == Variant.AK47 else -0.248), Vector3(curve_bot, 0.0, 0.0))

	return _attach_muzzle(parent, muzzle_z)


static func _attach_muzzle(parent: Node3D, muzzle_z: float) -> Dictionary:
	var muzzle := Node3D.new()
	muzzle.name = "Muzzle"
	muzzle.position = Vector3(0.0, 0.055, muzzle_z)
	parent.add_child(muzzle)

	var emit := StandardMaterial3D.new()
	emit.albedo_color = Color("ffd79a")
	emit.emission_enabled = true
	emit.emission = Color("ff9f2a")
	emit.emission_energy_multiplier = 2.0
	emit.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	var flash := MeshInstance3D.new()
	flash.mesh = LowPoly.cylinder(0.052, 0.09, 8)
	flash.material_override = emit
	flash.position = Vector3(0.0, 0.055, muzzle_z - 0.05)
	flash.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	flash.visible = false
	flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(flash)
	return {"muzzle": muzzle, "flash": flash}


static func _part(parent: Node3D, size: Vector3, mat: Material, pos: Vector3, rot := Vector3.ZERO) -> void:
	var m := MeshInstance3D.new()
	m.mesh = LowPoly.box(size)
	m.material_override = mat
	m.position = pos
	m.rotation = rot
	parent.add_child(m)


static func _cyl(parent: Node3D, r: float, h: float, mat: Material, pos: Vector3, rot := Vector3.ZERO) -> void:
	var m := MeshInstance3D.new()
	m.mesh = LowPoly.cylinder(r, h, 8)
	m.material_override = mat
	m.position = pos
	m.rotation = rot
	parent.add_child(m)


static func _tcyl(parent: Node3D, r_top: float, r_bot: float, h: float, mat: Material, pos: Vector3, rot := Vector3.ZERO) -> void:
	var m := MeshInstance3D.new()
	m.mesh = LowPoly.tapered_cylinder(r_top, r_bot, h, 8)
	m.material_override = mat
	m.position = pos
	m.rotation = rot
	parent.add_child(m)
