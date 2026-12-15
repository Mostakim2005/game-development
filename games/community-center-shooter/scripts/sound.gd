extends Node
## Fixed voice pool for short sound effects plus a looping suburban street ambience track.
##
## Two sources per cue, resolved once at startup:
##   1. res://audio/local/<name>.<ogg|wav|mp3>  — your own files, never committed
##   2. res://audio/<name>.wav                  — the original synthesised ones
##
## Cue names are the contract; nothing in gameplay code knows where a sound came from.

const LOCAL_DIR := "res://audio/local/"
const FALLBACK_DIR := "res://audio/"

const LOCAL_NAMES := {
	"shot": ["shot", "tag_shot", "gunshot"],
	"hit": ["hit", "enemy_hit", "enemy-hit", "tag_hit"],
	"marker": ["marker", "hitmarker", "hit_marker"],
	"down": ["down", "enemy_down", "enemy-ow", "enemy-down"],
	"step": ["step", "footstep"],
	"hurt": ["hurt", "player_hurt"],
	"ambient": ["ambient", "street", "ambient_street"],
	"dry_fire": ["dry_fire", "click", "jam"],
	"glass": ["glass", "glass_break"],
	"tire": ["tire", "tire_pop"],
	"metal": ["metal", "metal_hit"],
	"announce_start": ["announce_start", "kirk_him", "start"],
	"announce_win": ["announce_win", "you_kirked_him", "win"],
	"ui_click": ["ui_click", "click"],
}

const FALLBACK_FILES := {
	"shot": "tag_shot",
	"hit": "tag_hit",
	"marker": "hit_marker",
	"down": "enemy_down",
	"step": "footstep",
	"hurt": "player_hurt",
	"ambient": "ambient_street",
	"dry_fire": "dry_fire",
	"glass": "glass_break",
	"tire": "tire_pop",
	"metal": "metal_hit",
	"announce_start": "announce_start",
	"announce_win": "announce_win",
	"ui_click": "dry_fire",
}

const EXTENSIONS := ["ogg", "wav", "mp3"]
const VOICES := 8
const THROTTLED_CUES := {"shot": 45, "step": 60, "metal": 45, "glass": 45, "tire": 45}

var sfx_enabled := true
var ambient_enabled := true

var _streams: Dictionary = {}
var _paths: Dictionary = {}
var _voices: Array[AudioStreamPlayer] = []
var _ambient_player: AudioStreamPlayer
var _next := 0
var _silent := false
var _cue_last_ms: Dictionary = {}


func _ready() -> void:
	# Headless runs have no mixer worth feeding and leave playbacks alive at exit (T-006).
	_silent = DisplayServer.get_name() == "headless"
	add_to_group("sfx")
	for cue in FALLBACK_FILES:
		_streams[cue] = _load_cue(cue)
	for index in VOICES:
		var voice := AudioStreamPlayer.new()
		add_child(voice)
		_voices.append(voice)

	_ambient_player = AudioStreamPlayer.new()
	_ambient_player.volume_db = -14.0
	_ambient_player.finished.connect(_on_ambient_finished)
	add_child(_ambient_player)
	_start_ambient()


func play(cue: String, volume_db := 0.0, pitch := 1.0) -> void:
	if _silent or not sfx_enabled or not _streams.has(cue) or _voices.is_empty():
		return
	if THROTTLED_CUES.has(cue):
		var now_ms := Time.get_ticks_msec()
		var last_ms: int = int(_cue_last_ms.get(cue, -9999))
		if now_ms - last_ms < int(THROTTLED_CUES[cue]):
			return
		_cue_last_ms[cue] = now_ms
	var stream: AudioStream = _streams[cue]
	if stream == null:
		return
	var voice := _voices[_next]
	_next = (_next + 1) % _voices.size()
	voice.stream = stream
	voice.volume_db = volume_db
	voice.pitch_scale = pitch
	voice.play()


func toggle_sfx() -> bool:
	sfx_enabled = not sfx_enabled
	return sfx_enabled


func toggle_ambient() -> bool:
	ambient_enabled = not ambient_enabled
	if ambient_enabled:
		_start_ambient()
	elif _ambient_player != null:
		_ambient_player.stop()
	return ambient_enabled


func _start_ambient() -> void:
	if _silent or not ambient_enabled or _ambient_player == null:
		return
	var stream: AudioStream = _streams.get("ambient", null)
	if stream == null:
		return
	_ambient_player.stream = stream
	if not _ambient_player.playing:
		_ambient_player.play()


func _on_ambient_finished() -> void:
	if not _silent and ambient_enabled and _ambient_player != null:
		_ambient_player.play()


func cue_count() -> int:
	var loaded := 0
	for cue in _streams:
		if _streams[cue] != null:
			loaded += 1
	return loaded


func sources() -> Dictionary:
	return _paths.duplicate()


func cue_length(cue: String) -> float:
	var stream: AudioStream = _streams.get(cue, null)
	return stream.get_length() if stream != null else 0.0


func stop_all() -> void:
	for voice in _voices:
		voice.stop()
		voice.stream = null
	if _ambient_player != null:
		_ambient_player.stop()
		_ambient_player.stream = null


func _load_cue(cue: String) -> AudioStream:
	for name in LOCAL_NAMES.get(cue, [cue]):
		for extension in EXTENSIONS:
			var candidate := "%s%s.%s" % [LOCAL_DIR, name, extension]
			if not ResourceLoader.exists(candidate):
				continue
			var local := load(candidate) as AudioStream
			if local != null:
				_paths[cue] = candidate
				return local

	var fallback := "%s%s.wav" % [FALLBACK_DIR, FALLBACK_FILES.get(cue, cue)]
	var stream := load(fallback) as AudioStream
	if stream != null:
		_paths[cue] = fallback
	return stream
