extends CharacterBody3D
## Friendly civilian ally near the Community Center entrance.
## Visually distinct (bright jacket, no weapon, subtle green overhead marker).
## Harming an ally (friendly fire or enemy fire) fails the defense objective.

signal injured(by_player: bool)
signal died(by_player: bool)

const LowPoly := preload("res://scripts/lowpoly.gd")

@export var max_health := 40

var health := 40
var alive := true
var detail_level := 0

var _jacket_color := Color("2d6ca8")
var _rig: Node3D
var _head: Node3D
var _anim_player: AnimationPlayer
var _materials: Array[StandardMaterial3D] = []
var _idle_time := 0.0
var _hit_flash := 0.0
var _fall := 0.0
var _body_shape: CollisionShape3D


func _ready() -> void:
	health = max_health
	collision_layer = 8
	collision_mask = 1
	add_to_group("ally")

	_body_shape = CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.34
	cap.height = 1.75
	_body_shape.shape = cap
	_body_shape.position = Vector3(0.0, 0.875, 0.0)
	add_child(_body_shape)

	_build_figure()


func setup(jacket_color: Color) -> void:
	_jacket_color = jacket_color
	if _rig != null:
		set_detail_level(detail_level)


func set_detail_level(level: int) -> void:
	var clamped := clampi(level, 0, 2)
	detail_level = clamped
	if _rig != null and is_instance_valid(_rig):
		remove_child(_rig)
		_rig.free()
		_rig = null
	_materials.clear()
	_build_figure()


func take_damage(amount: int, _at: Vector3 = Vector3.ZERO) -> void:
	take_damage_from(amount, _at, false)


func take_damage_from(amount: int, _at: Vector3, by_player: bool) -> void:
	if not alive:
		return
	health = maxi(0, health - amount)
	_hit_flash = 1.0
	injured.emit(by_player)
	if health == 0:
		alive = false
		if _body_shape != null:
			_body_shape.set_deferred("disabled", true)
		died.emit(by_player)


func _physics_process(delta: float) -> void:
	if _hit_flash > 0.0:
		_hit_flash = maxf(0.0, _hit_flash - delta * 5.0)
		for mat in _materials:
			mat.emission_enabled = _hit_flash > 0.0
			mat.emission = Color(1.0, 0.3, 0.25) * _hit_flash
			mat.emission_energy_multiplier = 2.0 * _hit_flash

	if _rig == null:
		return
	if not alive:
		if _anim_player != null and _anim_player.is_playing():
			_anim_player.pause()
		_fall = minf(1.0, _fall + delta * 2.8)
		_rig.rotation.x = _fall * 1.48
		_rig.position.y = _fall * 0.22
		return

	_idle_time += delta
	_rig.position.y = sin(_idle_time * 2.2) * 0.015
	if _head != null:
		_head.rotation.y = sin(_idle_time * 0.9) * 0.25


func _build_figure() -> void:
	_rig = Node3D.new()
	_rig.name = "Rig"
	add_child(_rig)
	_anim_player = null

	if ResourceLoader.exists("res://assets/local/models/ally.glb"):
		var packed := load("res://assets/local/models/ally.glb") as PackedScene
		if packed != null:
			var model := packed.instantiate() as Node3D
			if model != null:
				_rig.add_child(model)
				var aabb := _combined_aabb(model)
				if aabb.size.y > 0.05:
					var sf := clampf(1.75 / aabb.size.y, 0.2, 4.0)
					model.scale = Vector3.ONE * sf
					model.position.y = -aabb.position.y * sf
				_anim_player = _find_anim_player(model)
				if _anim_player != null:
					for anim_name in _anim_player.get_animation_list():
						if str(anim_name).to_lower().contains("idle"):
							_anim_player.play(anim_name)
							break
				_head = null
				_add_ally_label()
				return

	var jacket := _material(_jacket_color)
	var jeans := _material(Color("334458"))
	var shoe := _material(Color("222528"))
	var skin := _material(Color("d6a882"))
	var hair := _material(Color("382c24"))

	# Legs
	for lx in [-0.13, 0.13]:
		_tcylinder(_rig, 0.105, 0.075, 0.42, jeans, Vector3(lx, 0.65, 0.0))
		_tcylinder(_rig, 0.078, 0.062, 0.36, jeans, Vector3(lx, 0.26, 0.0))
		_part(_rig, Vector3(0.15, 0.10, 0.24), shoe, Vector3(lx, 0.06, -0.03))

	# Torso & bright civilian jacket
	_part(_rig, Vector3(0.42, 0.20, 0.24), jeans, Vector3(0.0, 0.92, 0.0))
	_part(_rig, Vector3(0.45, 0.50, 0.25), jacket, Vector3(0.0, 1.24, 0.0))

	# Arms hanging naturally at sides
	for ax in [-0.29, 0.29]:
		_sphere(_rig, 0.095, jacket, Vector3(ax, 1.42, 0.0))
		_tcylinder(_rig, 0.072, 0.056, 0.32, jacket, Vector3(ax, 1.24, 0.0))
		_tcylinder(_rig, 0.054, 0.044, 0.26, skin, Vector3(ax, 0.96, 0.0))

	# Head
	_head = Node3D.new()
	_head.position = Vector3(0.0, 1.49, 0.0)
	_rig.add_child(_head)
	_tcylinder(_head, 0.06, 0.06, 0.09, skin, Vector3(0.0, 0.04, 0.0))
	_sphere(_head, 0.13, skin, Vector3(0.0, 0.18, 0.0), Vector3(0.92, 1.06, 0.95))
	_sphere(_head, 0.136, hair, Vector3(0.0, 0.23, 0.02), Vector3(0.96, 0.72, 1.0))

	# Friendly green overhead label so player never mistakes ally for attacker
	_add_ally_label()


func _add_ally_label() -> void:
	var tag := Label3D.new()
	tag.text = "ALLY"
	tag.font_size = 42
	tag.outline_size = 6
	tag.modulate = Color("6fe08a")
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.position = Vector3(0.0, 2.08, 0.0)
	tag.pixel_size = 0.0045
	tag.visibility_range_end = 36.0
	_rig.add_child(tag)


func _combined_aabb(node: Node) -> AABB:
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


func _find_anim_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for child in node.get_children():
		var found := _find_anim_player(child)
		if found != null:
			return found
	return null


func _material(color: Color) -> StandardMaterial3D:
	var mat: StandardMaterial3D = LowPoly.paint(color).duplicate()
	mat.emission_enabled = false
	if detail_level >= 2:
		mat.roughness = 0.48
		mat.metallic_specular = 0.35
	elif detail_level == 1:
		mat.roughness = 0.56
	_materials.append(mat)
	return mat


func _part(parent: Node3D, size: Vector3, mat: StandardMaterial3D, at: Vector3) -> MeshInstance3D:
	var inst := MeshInstance3D.new()
	inst.mesh = LowPoly.box(size)
	inst.material_override = mat
	inst.position = at
	parent.add_child(inst)
	return inst


func _tcylinder(parent: Node3D, r_top: float, r_bot: float, h: float, mat: StandardMaterial3D, at: Vector3) -> MeshInstance3D:
	var inst := MeshInstance3D.new()
	if detail_level >= 2:
		inst.mesh = LowPoly.smooth_cylinder(r_top, r_bot, h, 20)
	elif detail_level == 1:
		inst.mesh = LowPoly.tapered_cylinder(r_top, r_bot, h, 14)
	else:
		inst.mesh = LowPoly.tapered_cylinder(r_top, r_bot, h, 8)
	inst.material_override = mat
	inst.position = at
	parent.add_child(inst)
	return inst


func _sphere(parent: Node3D, r: float, mat: StandardMaterial3D, at: Vector3, sc := Vector3.ONE) -> MeshInstance3D:
	var inst := MeshInstance3D.new()
	if detail_level >= 2:
		inst.mesh = LowPoly.smooth_sphere(r, 20, 10)
	elif detail_level == 1:
		inst.mesh = LowPoly.sphere(r, 14, 7)
	else:
		inst.mesh = LowPoly.sphere(r, 8, 4)
	inst.material_override = mat
	inst.position = at
	inst.scale = sc
	parent.add_child(inst)
	return inst
