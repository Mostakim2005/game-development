extends SceneTree
## Renders the real game to PNGs so a human or agent can eyeball it.
##
## Two views: the player's own view, then a wide spectator shot that shows the arena and
## the runner. Run with:  godot --path . --script res://tests/render_probe.gd

var _main: Node
var _frames := 0


func _initialize() -> void:
	for action in ["move_forward", "move_back", "move_left", "move_right", "jump", "fire", "restart"]:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(_main)


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames == 38:
		# Deterministic framing: ignore any window-focus mouse deltas.
		_main.player.rotation = Vector3.ZERO
		_main.player.head.rotation = Vector3(-0.05, 0.0, 0.0)
		_main.hud.show_message("")
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		# Stand the runner in the open so the wide shot can judge the figure.
		_main.enemy.global_position = Vector3(-1.0, 0.0, 4.0)
	if _frames == 46:
		_save("render_probe.png")
		_main.player._viewmodel.visible = false
		var camera := Camera3D.new()
		camera.fov = 62.0
		camera.far = 320.0
		_main.add_child(camera)
		camera.look_at_from_position(Vector3(13.0, 9.0, 20.0), Vector3(-4.0, 1.0, 2.0))
		camera.make_current()
	if _frames == 52:
		_save("render_probe_wide.png")
		# Close-up: hold the runner still and face it at the camera.
		_main.enemy.target = null
		_main.enemy.velocity = Vector3.ZERO
		_main.enemy.global_position = Vector3(-1.0, 0.0, 4.0)
		_main.enemy.rotation.y = PI
		var camera := Camera3D.new()
		camera.fov = 50.0
		camera.far = 320.0
		_main.add_child(camera)
		camera.look_at_from_position(Vector3(-1.0, 1.35, 7.0), Vector3(-1.0, 0.95, 4.0))
		camera.make_current()
	if _frames == 60:
		_save("render_probe_close.png")
		quit(0)
	return false


func _save(name: String) -> void:
	var image := root.get_texture().get_image()
	var path := "res://.ci-logs/" + name
	image.save_png(path)
	print("wrote ", ProjectSettings.globalize_path(path))
