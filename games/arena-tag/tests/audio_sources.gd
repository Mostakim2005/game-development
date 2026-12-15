extends SceneTree
## Prints which file each sound cue resolved to, so a local override can be confirmed.
##
## Run with:  godot --headless --path . --script res://tests/audio_sources.gd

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
	if _frames < 3:
		return false

	var sources: Dictionary = _main.sfx.sources()
	for cue in sources:
		var path: String = sources[cue]
		var tag := "LOCAL" if path.contains("/local/") else "synth"
		print("  %-6s %-6s %s" % [cue, tag, path])
	_main.free()
	quit(0)
	return false
