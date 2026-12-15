extends SceneTree
## Renders the real game to PNGs so a human or agent can eyeball it.
##
## Four views: scoped aim, the normal third-person view, a wide spectator shot of the
## arena, and a close-up of the operative. Run with:
## godot --path . --script res://tests/render_probe.gd

var _main: Node
var _frames := 0


func _initialize() -> void:
	for action in [
		"move_forward", "move_back", "move_left", "move_right",
		"jump", "crouch", "prone", "fire", "aim", "reload", "restart",
		"toggle_view", "toggle_sfx", "toggle_ambient", "toggle_bodycam",
		"weapon_1", "weapon_2", "weapon_3"
	]:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(_main)


func _process(_delta: float) -> bool:
	_frames += 1

	if _frames == 38:
		# Deterministic framing: ignore any window-focus mouse deltas.
		_main.player.rotation = Vector3.ZERO
		_main.player.head.rotation = Vector3(-0.04, 0.0, 0.0)
		_main.hud.show_message("")
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		# Stand the runner in the open so the wide shot can judge the figure.
		_main.enemy.global_position = Vector3(-1.0, 0.0, 4.0)
		_main.enemy.set_physics_process(false)
		_main.player._hit_flash = 0.0
		# First capture First-Person AK-74 view (default).
		_main.player.set_first_person(true)

	if _frames == 46:
		_save("render_probe_fp.png")
		_main.player.set_first_person(false)
		Input.action_press("aim")

	if _frames == 56:
		_save("render_probe_scope.png")
		Input.action_release("aim")

	if _frames == 66:
		_save("render_probe.png")
		var camera := Camera3D.new()
		camera.fov = 62.0
		camera.far = 320.0
		_main.add_child(camera)
		camera.look_at_from_position(Vector3(14.0, 10.0, 21.0), Vector3(-2.0, 1.5, -2.0))
		camera.make_current()

	if _frames == 74:
		_save("render_probe_wide.png")

		# Close-up of the human larper enemy figure.
		var camera := Camera3D.new()
		camera.fov = 46.0
		camera.far = 320.0
		_main.add_child(camera)
		camera.look_at_from_position(
			_main.enemy.global_position + Vector3(1.6, 1.55, 2.2),
			_main.enemy.global_position + Vector3(0.0, 1.05, 0.0)
		)
		camera.make_current()

	if _frames == 82:
		_save("render_probe_close.png")
		quit(0)
	return false


func _save(name: String) -> void:
	var image := root.get_texture().get_image()
	var path := "res://.ci-logs/" + name
	image.save_png(path)
	print("wrote ", ProjectSettings.globalize_path(path))
