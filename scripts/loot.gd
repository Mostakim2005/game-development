extends Area3D
## Warzone-style loot drop: a floating pickup with a light column, collected by walking
## into it. The enemy spawns these on death (scripts/enemy.gd :: _drop_loot).
##
## Kinds are cosmetic plus one effect: every pickup heals the player. A medkit is worth
## more than a weapon or an ammo box. Add a kind here and a branch in _build.

signal picked_up(kind: String)

const LowPoly := preload("res://scripts/lowpoly.gd")

const ITEM_HEIGHT := 0.9

@export var kind := "medkit"
@export var heal_amount := 25

var _item: Node3D
var _beam: MeshInstance3D
var _time := 0.0
var _collected := false


func _ready() -> void:
	collision_layer = 0
	collision_mask = 2  # player body only
	monitoring = true
	add_to_group("loot")
	body_entered.connect(_on_body_entered)
	_build()


func _process(delta: float) -> void:
	if _collected:
		return
	_time += delta
	if _item != null:
		_item.rotation.y += delta * 1.6
		_item.position.y = ITEM_HEIGHT + sin(_time * 2.2) * 0.07
	if _beam != null:
		var pulse := 1.0 + sin(_time * 3.0) * 0.06
		_beam.scale = Vector3(pulse, 1.0, pulse)


func _build() -> void:
	var shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 1.1
	shape.shape = sphere
	shape.position = Vector3(0.0, ITEM_HEIGHT, 0.0)
	add_child(shape)

	_item = Node3D.new()
	_item.position = Vector3(0.0, ITEM_HEIGHT, 0.0)
	add_child(_item)

	var dark := LowPoly.paint(Color("20262b"))
	var light := LowPoly.paint(Color("e8ece4"))
	var color: Color
	var accent: StandardMaterial3D

	match kind:
		"weapon":
			color = Color("f0a03a")
			accent = LowPoly.paint(color)
			_part(Vector3(0.09, 0.12, 0.44), dark, Vector3(0.0, 0.0, -0.02))
			_part(Vector3(0.06, 0.07, 0.24), accent, Vector3(0.0, 0.01, -0.3))
			_part(Vector3(0.045, 0.12, 0.06), accent, Vector3(0.0, -0.1, -0.06))
			_part(Vector3(0.05, 0.1, 0.06), dark, Vector3(0.0, -0.1, 0.1))
		"ammo":
			color = Color("f2c230")
			accent = LowPoly.paint(color)
			_part(Vector3(0.3, 0.2, 0.22), LowPoly.paint(Color("3b4433")), Vector3.ZERO)
			_part(Vector3(0.32, 0.05, 0.24), accent, Vector3(0.0, 0.04, 0.0))
			_part(Vector3(0.06, 0.06, 0.06), light, Vector3(-0.08, 0.0, -0.12))
		_:
			color = Color("6fe08a")
			accent = LowPoly.paint(color)
			_part(Vector3(0.3, 0.22, 0.2), light, Vector3.ZERO)
			_part(Vector3(0.08, 0.16, 0.02), accent, Vector3(0.0, 0.0, -0.11))
			_part(Vector3(0.16, 0.08, 0.02), accent, Vector3(0.0, 0.0, -0.11))

	# Rifles are longer than a crate: scale the weapon silhouette so it still
	# reads from a few metres away.
	_item.scale = Vector3.ONE * (1.35 if kind == "weapon" else 1.0)

	# Light column and a ground ring, so a drop is findable from across the lot.
	# Kept narrow and faint: a fat additive cylinder reads as a white pillar.
	_beam = MeshInstance3D.new()
	_beam.mesh = LowPoly.cylinder(0.085, 2.6, 10)
	_beam.material_override = LowPoly.beam(color, 0.22)
	_beam.position = Vector3(0.0, 1.4, 0.0)
	_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_beam)

	var core := MeshInstance3D.new()
	core.mesh = LowPoly.cylinder(0.022, 2.6, 8)
	core.material_override = LowPoly.beam(color, 0.7)
	core.position = Vector3(0.0, 1.4, 0.0)
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(core)

	var ring := MeshInstance3D.new()
	ring.mesh = LowPoly.cylinder(0.3, 0.02, 10)
	ring.material_override = LowPoly.beam(color, 0.4)
	ring.position = Vector3(0.0, 0.03, 0.0)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ring)


func _on_body_entered(body: Node3D) -> void:
	if _collected or not body.has_method("heal"):
		return
	_collected = true
	body.call("heal", heal_amount)
	picked_up.emit(kind)

	var sfx := get_tree().get_first_node_in_group("sfx")
	if sfx != null:
		sfx.call("play", "marker", -8.0, 1.25)

	_float_label("+%d" % heal_amount)

	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(_item, "scale", Vector3.ZERO, 0.3)
	if _beam != null:
		tween.tween_property(_beam, "scale", Vector3.ZERO, 0.3)
	tween.finished.connect(queue_free)


func _float_label(text: String) -> void:
	var label := Label3D.new()
	label.text = text
	label.font_size = 64
	label.outline_size = 12
	label.modulate = Color(0.92, 1.0, 0.86)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.position = Vector3(0.0, 1.5, 0.0)
	add_child(label)

	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(label, "position:y", 2.2, 0.6)
	tween.tween_property(label, "modulate:a", 0.0, 0.6)
	tween.finished.connect(label.queue_free)


func _part(size: Vector3, material: StandardMaterial3D, at: Vector3) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = LowPoly.box(size)
	instance.material_override = material
	instance.position = at
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_item.add_child(instance)
	return instance
