extends RefCounted
## Persists and applies display, FPS cap, and graphics quality settings.
## No autoload dependency (T-003), so headless tests can instantiate it directly.

const SETTINGS_PATH := "user://kirked_settings.cfg"

const RESOLUTIONS := {
	"720p": Vector2i(1280, 720),
	"900p": Vector2i(1600, 900),
	"1080p": Vector2i(1920, 1080),
}
const FULLSCREEN_SCALES := {
	"720p": 0.67,
	"900p": 0.83,
	"1080p": 1.0,
}
const FPS_CAPS := [30, 60, 90, 120]
const GRAPHICS_LEVELS := ["low", "medium", "high"]
const FSR_MODES := ["off", "quality", "balanced", "performance"]
const FSR_SCALES := {"off": 1.0, "quality": 0.77, "balanced": 0.67, "performance": 0.59}
const MODES := ["kirk_once", "kirk_many"]
const DIFFICULTIES := ["easy", "normal", "hard"]
const HDRI_PATH := "res://assets/local/hdri/overcast_sky.hdr"

var resolution := "900p"
var fps_cap := 60
var fullscreen := false
var graphics := "low"
var fsr := "off"
var mode := "kirk_once"
var difficulty := "normal"
var volume := 15
var _procedural_sky: Material
var _hdri_sky: PanoramaSkyMaterial
var _applied := false
var _last_fps := -1
var _last_display_key := ""
var _last_fsr := ""
var _last_gfx := ""


func load_settings() -> void:
	var config := ConfigFile.new()
	if config.load(SETTINGS_PATH) != OK:
		return
	var res := str(config.get_value("display", "resolution", "900p"))
	if RESOLUTIONS.has(res):
		resolution = res
	var fps := int(config.get_value("display", "fps_cap", 60))
	if FPS_CAPS.has(fps):
		fps_cap = fps
	fullscreen = bool(config.get_value("display", "fullscreen", false))
	var gfx := str(config.get_value("graphics", "quality", "low")).to_lower()
	if GRAPHICS_LEVELS.has(gfx):
		graphics = gfx
	var saved_fsr := str(config.get_value("graphics", "fsr", "off")).to_lower()
	if FSR_MODES.has(saved_fsr):
		fsr = saved_fsr
	var saved_mode := str(config.get_value("game", "mode", "kirk_once")).to_lower()
	if MODES.has(saved_mode):
		mode = saved_mode
	var saved_diff := str(config.get_value("game", "difficulty", "normal")).to_lower()
	if DIFFICULTIES.has(saved_diff):
		difficulty = saved_diff
	volume = clampi(int(config.get_value("audio", "volume", 15)), 0, 100)


func save_settings() -> void:
	var config := ConfigFile.new()
	config.set_value("display", "resolution", resolution)
	config.set_value("display", "fps_cap", fps_cap)
	config.set_value("display", "fullscreen", fullscreen)
	config.set_value("graphics", "quality", graphics)
	config.set_value("graphics", "fsr", fsr)
	config.set_value("game", "mode", mode)
	config.set_value("game", "difficulty", difficulty)
	config.set_value("audio", "volume", volume)
	config.save(SETTINGS_PATH)


func detail_level() -> int:
	match graphics:
		"high":
			return 2
		"medium":
			return 1
		_:
			return 0


func apply(tree: SceneTree, env: Environment, sun: DirectionalLight3D) -> void:
	var viewport: Viewport = tree.root if tree != null else null
	var headless := DisplayServer.get_name() == "headless"

	if AudioServer.bus_count > 0:
		AudioServer.set_bus_mute(0, volume <= 0)
		AudioServer.set_bus_volume_db(0, linear_to_db(maxf(0.001, float(volume) / 100.0)))

	var display_key := "%s|%s" % [resolution, str(fullscreen)]
	var display_changed := (not _applied) or (display_key != _last_display_key)
	var fps_changed := (not _applied) or (fps_cap != _last_fps)
	var fsr_changed := (not _applied) or (fsr != _last_fsr) or display_changed
	var gfx_changed := (not _applied) or (graphics != _last_gfx)

	if not headless:
		if fps_changed:
			Engine.max_fps = fps_cap
			if fps_cap > 60:
				DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
			else:
				DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED)

		if display_changed:
			if fullscreen:
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
				if viewport != null:
					viewport.scaling_3d_scale = float(FULLSCREEN_SCALES.get(resolution, 1.0))
			else:
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
				if viewport != null:
					viewport.scaling_3d_scale = 1.0
				var target_size: Vector2i = RESOLUTIONS.get(resolution, Vector2i(1600, 900))
				var window := tree.root as Window
				if window != null:
					window.size = target_size
					var usable := DisplayServer.screen_get_usable_rect()
					var pos := usable.position + (usable.size - target_size) / 2
					window.position = Vector2i(maxi(usable.position.x, pos.x), maxi(usable.position.y, pos.y))

		if fsr_changed and viewport != null:
			if fsr != "off":
				viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR2
				viewport.scaling_3d_scale = float(FSR_SCALES.get(fsr, 0.77))
			else:
				viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
				viewport.scaling_3d_scale = float(FULLSCREEN_SCALES.get(resolution, 1.0)) if fullscreen else 1.0

	if gfx_changed:
		if viewport != null:
			match graphics:
				"high":
					viewport.msaa_3d = Viewport.MSAA_2X
					viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
				"medium":
					viewport.msaa_3d = Viewport.MSAA_DISABLED
					viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
				_:
					viewport.msaa_3d = Viewport.MSAA_DISABLED
					viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA

		if env != null:
			if env.sky != null:
				if _procedural_sky == null:
					_procedural_sky = env.sky.sky_material
				if graphics != "low" and ResourceLoader.exists(HDRI_PATH):
					if _hdri_sky == null:
						_hdri_sky = PanoramaSkyMaterial.new()
						_hdri_sky.panorama = load(HDRI_PATH) as Texture2D
					env.sky.sky_material = _hdri_sky
				elif _procedural_sky != null:
					env.sky.sky_material = _procedural_sky
			match graphics:
				"high":
					env.ssao_enabled = true
					env.ssao_radius = 1.2
					env.ssao_intensity = 1.6
					env.glow_enabled = true
					env.glow_intensity = 0.45
					env.glow_bloom = 0.18
				"medium":
					env.ssao_enabled = false
					env.glow_enabled = true
					env.glow_intensity = 0.35
					env.glow_bloom = 0.12
				_:
					env.ssao_enabled = false
					env.glow_enabled = false

		if sun != null:
			match graphics:
				"high":
					sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
					sun.directional_shadow_max_distance = 85.0
					sun.shadow_blur = 2.4
				"medium":
					sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
					sun.directional_shadow_max_distance = 60.0
					sun.shadow_blur = 1.8
				_:
					sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
					sun.directional_shadow_max_distance = 40.0
					sun.shadow_blur = 1.0

	_applied = true
	_last_fps = fps_cap
	_last_display_key = display_key
	_last_fsr = fsr
	_last_gfx = graphics
