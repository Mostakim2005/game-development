extends Node
## Registers the input map at runtime.
##
## Actions live in code instead of the brittle `[input]` block of project.godot, so an
## agent can diff them and the bindings stay readable. Called by the "Controls" autoload.

const KEY_BINDINGS := {
	"move_forward": [KEY_W, KEY_UP],
	"move_back": [KEY_S, KEY_DOWN],
	"move_left": [KEY_A, KEY_LEFT],
	"move_right": [KEY_D, KEY_RIGHT],
	"jump": [KEY_SPACE],
	"crouch": [KEY_C],
	"prone": [KEY_Z],
	"reload": [KEY_R],
	"restart": [KEY_ENTER],
	"toggle_view": [KEY_V],
	"toggle_sfx": [KEY_M],
	"toggle_ambient": [KEY_B],
	"toggle_bodycam": [KEY_F],
	"toggle_settings": [KEY_TAB],
	"peek_left": [KEY_Q],
	"peek_right": [KEY_E],
	"cycle_optic": [KEY_O],
	"weapon_1": [KEY_1],
	"weapon_2": [KEY_2],
	"weapon_3": [KEY_3],
	"weapon_4": [KEY_4],
	"weapon_5": [KEY_5],
	"toggle_suppressor": [KEY_X],
}


func _ready() -> void:
	for action: String in KEY_BINDINGS:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		for keycode: Key in KEY_BINDINGS[action]:
			var event := InputEventKey.new()
			event.physical_keycode = keycode
			InputMap.action_add_event(action, event)

	_add_mouse_action("fire", MOUSE_BUTTON_LEFT)
	_add_mouse_action("aim", MOUSE_BUTTON_RIGHT)


func _add_mouse_action(action: StringName, button: MouseButton) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	var event := InputEventMouseButton.new()
	event.button_index = button
	InputMap.action_add_event(action, event)
