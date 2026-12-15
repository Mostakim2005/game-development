extends SceneTree
## Performance probe for Kirked (game-optimize Step 0 / Before-After verification).
## Run headless: godot --headless --path games/community-center-shooter --script res://tests/perf_probe.gd
## Run GPU:      godot --path games/community-center-shooter --script res://tests/perf_probe.gd

const MAIN_SCENE := "res://scenes/main.tscn"

var _main: Node
var _frames := 0
var _shots_fired := 0
var _process_ms_sum := 0.0
var _physics_ms_sum := 0.0
var _sample_count := 0


func _initialize() -> void:
	for action in [
		"move_forward", "move_back", "move_left", "move_right",
		"jump", "crouch", "prone", "fire", "aim", "reload", "restart",
		"toggle_view", "toggle_sfx", "toggle_ambient", "toggle_bodycam",
		"weapon_1", "weapon_2", "weapon_3", "weapon_4", "weapon_5", "toggle_suppressor", "peek_left", "peek_right",
		"toggle_settings"
	]:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
	_main = (load(MAIN_SCENE) as PackedScene).instantiate()
	root.add_child(_main)


func _process(_delta: float) -> bool:
	_frames += 1

	# Fire a 10-round burst between frames 20 and 50 to stress bullets, impacts, and audio.
	if _frames >= 20 and _frames <= 50 and (_frames % 3) == 0 and _shots_fired < 10:
		_main.player._fire_cooldown = 0.0
		_main.player._shoot()
		_shots_fired += 1

	if _frames >= 30 and _frames <= 85:
		_process_ms_sum += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		_physics_ms_sum += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
		_sample_count += 1

	if _frames == 90:
		var avg_proc := _process_ms_sum / maxf(1.0, float(_sample_count))
		var avg_phys := _physics_ms_sum / maxf(1.0, float(_sample_count))
		var objs := int(Performance.get_monitor(Performance.OBJECT_COUNT))
		var nodes := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
		var orphans := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
		var draws := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		var prims := int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
		var vram_mb := Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / (1024.0 * 1024.0)
		var line := (
			"PERF mode=%s objects=%d nodes=%d orphans=%d physics_ms=%.3f process_ms=%.3f draw_calls=%d primitives=%d vram_mb=%.1f" % [
				DisplayServer.get_name(), objs, nodes, orphans, avg_phys, avg_proc, draws, prims, vram_mb
			]
		)
		print(line)
		var f := FileAccess.open("res://.ci-logs/perf_probe.txt", FileAccess.WRITE)
		if f != null:
			f.store_line(line)
			f.close()
		if _main.sfx != null:
			_main.sfx.stop_all()
		_main.free()
		quit(0)
	return false
