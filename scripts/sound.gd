extends Node
## Fixed voice pool for short sound effects. One cue per file, no runtime loading.
##
## Cues are deliberately generic names ("shot", "hit"), not source-specific, so replacing a
## file with a licensed recording never touches gameplay code.

const CUES := {
	"shot": "res://audio/tag_shot.wav",
	"hit": "res://audio/tag_hit.wav",
	"down": "res://audio/enemy_down.wav",
	"step": "res://audio/footstep.wav",
	"hurt": "res://audio/player_hurt.wav",
}

const VOICES := 8

var _streams: Dictionary = {}
var _voices: Array[AudioStreamPlayer] = []
var _next := 0
var _silent := false


func _ready() -> void:
	# Headless runs have no mixer worth feeding and leave playbacks alive at exit.
	_silent = DisplayServer.get_name() == "headless"
	for cue in CUES:
		var stream := load(CUES[cue])
		if stream != null:
			_streams[cue] = stream
	for index in VOICES:
		var voice := AudioStreamPlayer.new()
		add_child(voice)
		_voices.append(voice)


func play(cue: String, volume_db := 0.0, pitch := 1.0) -> void:
	if _silent or not _streams.has(cue) or _voices.is_empty():
		return
	var voice := _voices[_next]
	_next = (_next + 1) % _voices.size()
	voice.stream = _streams[cue]
	voice.volume_db = volume_db
	voice.pitch_scale = pitch
	voice.play()


func cue_count() -> int:
	return _streams.size()


func stop_all() -> void:
	for voice in _voices:
		voice.stop()
		voice.stream = null
