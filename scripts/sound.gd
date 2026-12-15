extends Node
## Fixed voice pool for short sound effects.
##
## Two sources per cue, resolved once at startup:
##   1. res://audio/local/<name>.<ogg|wav|mp3>  — your own files, never committed
##   2. res://audio/<name>.wav                  — the original synthesised ones
##
## Cue names are the contract; nothing in gameplay code knows where a sound came from.

const LOCAL_DIR := "res://audio/local/"
const FALLBACK_DIR := "res://audio/"

## Local filenames accepted per cue, in priority order. Aliases exist so a file can be
## dropped in with the name it already has instead of being renamed first.
const LOCAL_NAMES := {
	"shot": ["shot", "tag_shot", "gunshot"],
	"hit": ["hit", "enemy_hit", "enemy-hit", "tag_hit"],
	"marker": ["marker", "hitmarker", "hit_marker"],
	"down": ["down", "enemy_down", "enemy-ow", "enemy-down"],
	"step": ["step", "footstep"],
	"hurt": ["hurt", "player_hurt"],
}

const FALLBACK_FILES := {
	"shot": "tag_shot",
	"hit": "tag_hit",
	"marker": "hit_marker",
	"down": "enemy_down",
	"step": "footstep",
	"hurt": "player_hurt",
}

const EXTENSIONS := ["ogg", "wav", "mp3"]
const VOICES := 8

var _streams: Dictionary = {}
var _paths: Dictionary = {}
var _voices: Array[AudioStreamPlayer] = []
var _next := 0
var _silent := false


func _ready() -> void:
	# Headless runs have no mixer worth feeding and leave playbacks alive at exit.
	_silent = DisplayServer.get_name() == "headless"
	add_to_group("sfx")
	for cue in FALLBACK_FILES:
		_streams[cue] = _load_cue(cue)
	for index in VOICES:
		var voice := AudioStreamPlayer.new()
		add_child(voice)
		_voices.append(voice)


func play(cue: String, volume_db := 0.0, pitch := 1.0) -> void:
	if _silent or not _streams.has(cue) or _voices.is_empty():
		return
	var stream: AudioStream = _streams[cue]
	if stream == null:
		return
	var voice := _voices[_next]
	_next = (_next + 1) % _voices.size()
	voice.stream = stream
	voice.volume_db = volume_db
	voice.pitch_scale = pitch
	voice.play()


func cue_count() -> int:
	var loaded := 0
	for cue in _streams:
		if _streams[cue] != null:
			loaded += 1
	return loaded


## Which file each cue actually loaded, for debugging a missing override.
func sources() -> Dictionary:
	return _paths.duplicate()


func stop_all() -> void:
	for voice in _voices:
		voice.stop()
		voice.stream = null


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
