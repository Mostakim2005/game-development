extends SceneTree
## Renders the first frames of the real game to a PNG so a human or agent can eyeball it.
##
## Run with:  godot --path . --script res://tests/render_probe.gd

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
	if _frames == 45:
		var image := root.get_texture().get_image()
		image.save_png("res://.ci-logs/render_probe.png")
		print("wrote ", ProjectSettings.globalize_path("res://.ci-logs/render_probe.png"))
		quit(0)
	return false
