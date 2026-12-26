extends Node
## Merges touch, keyboard and gamepad into the car's inputs once per physics tick, before the car steps.

signal shifted
signal camera_pressed
signal reset_pressed
signal pause_pressed
signal look_back_changed(on: bool)

const KEYS := {
	"dr_throttle": [KEY_W, KEY_UP], "dr_brake": [KEY_S, KEY_DOWN], "dr_left": [KEY_A, KEY_LEFT], "dr_right": [KEY_D, KEY_RIGHT],
	"dr_handbrake": [KEY_SPACE], "dr_up": [KEY_E], "dr_down": [KEY_Q], "dr_camera": [KEY_C], "dr_reset": [KEY_R], "dr_pause": [KEY_ESCAPE, KEY_P], "dr_look": [KEY_B], "dr_nitro": [KEY_SHIFT, KEY_N],
}
const PADS := {
	"dr_handbrake": JOY_BUTTON_B, "dr_up": JOY_BUTTON_RIGHT_SHOULDER, "dr_down": JOY_BUTTON_LEFT_SHOULDER,
	"dr_camera": JOY_BUTTON_Y, "dr_reset": JOY_BUTTON_BACK, "dr_pause": JOY_BUTTON_START, "dr_look": JOY_BUTTON_RIGHT_STICK, "dr_nitro": JOY_BUTTON_A,
}
const AXES := {"dr_throttle": [JOY_AXIS_TRIGGER_RIGHT, 1.0], "dr_brake": [JOY_AXIS_TRIGGER_LEFT, 1.0]}

var car: RigidBody3D
var touch: Node
var active := false
var _steer := 0.0
var _throttle := 0.0
var _brake := 0.0

static func register_actions() -> void:
	for a: String in KEYS:
		if InputMap.has_action(a):
			continue
		InputMap.add_action(a, 0.05)
		for k: Key in KEYS[a]:
			var e := InputEventKey.new()
			e.physical_keycode = k
			InputMap.action_add_event(a, e)
		if PADS.has(a):
			var b := InputEventJoypadButton.new()
			b.button_index = PADS[a]
			b.device = -1
			InputMap.action_add_event(a, b)
		if AXES.has(a):
			var m := InputEventJoypadMotion.new()
			m.axis = AXES[a][0]
			m.axis_value = AXES[a][1]
			m.device = -1
			InputMap.action_add_event(a, m)

func _ready() -> void:
	register_actions()
	process_physics_priority = -100

func clear() -> void:
	_steer = 0.0
	_throttle = 0.0
	_brake = 0.0
	if car:
		car.throttle = 0.0
		car.brake = 0.0
		car.steer = 0.0
		car.handbrake = 0.0
		car.nitro = false

func _unhandled_input(event: InputEvent) -> void:
	if not active or event.is_echo():
		return
	if event.is_action_pressed("dr_camera"):
		camera_pressed.emit()
	elif event.is_action_pressed("dr_reset"):
		reset_pressed.emit()
	elif event.is_action_pressed("dr_up"):
		shift(1)
	elif event.is_action_pressed("dr_down"):
		shift(-1)
	elif event.is_action("dr_look"):
		look_back_changed.emit(event.is_action_pressed("dr_look"))

func shift(dir: int) -> void:
	if not active or car == null:
		return
	if dir > 0:
		car.shift_up()
	else:
		car.shift_down()
	shifted.emit()

func _physics_process(dt: float) -> void:
	if car == null or not active:
		return
	var kt := Input.get_action_strength("dr_throttle")
	var kb := Input.get_action_strength("dr_brake")
	_throttle = _pedal(_throttle, kt, dt)
	_brake = _pedal(_brake, kb, dt)
	var sens: float = Settings.values["steer_sens"]
	var digital := Input.get_axis("dr_left", "dr_right")
	var stick := 0.0
	for id in Input.get_connected_joypads():
		var x := Input.get_joy_axis(id, JOY_AXIS_LEFT_X)
		if absf(x) > absf(stick):
			stick = x
	stick = signf(stick) * pow(clampf((absf(stick) - 0.10) / 0.88, 0.0, 1.0), 1.5)
	var analog := 0.0
	var ex_throttle := 0.0
	var ex_brake := 0.0
	var ex_hand := 0.0
	var nitro := Input.is_action_pressed("dr_nitro")
	if touch and touch.visible:
		ex_throttle = touch.throttle
		ex_brake = touch.brake
		ex_hand = touch.handbrake
		nitro = nitro or touch.nitro
		touch.nitro_level = car.nitro_level
		touch.nitro_burning = car.nitro_active
		if touch.steer_is_digital():
			digital = clampf(digital + touch.steer, -1.0, 1.0)
		else:
			analog = touch.steer
	# The car rate- and speed-limits steering itself; this only takes the edge off an on/off key.
	_steer = move_toward(_steer, digital, dt * 9.0 * sens)
	var out := _steer
	if absf(analog) > absf(out):
		out = analog
	if absf(stick) > absf(out):
		out = stick
	car.steer = clampf(out, -1.0, 1.0)
	car.throttle = maxf(_throttle, ex_throttle)
	car.brake = maxf(_brake, ex_brake)
	car.handbrake = maxf(Input.get_action_strength("dr_handbrake"), ex_hand)
	car.nitro = nitro and car.nitro_enabled
	if car.nitro and car.brake < 0.05:
		# The thumb that presses the button has just left the pedal, so nitro is full throttle too.
		car.throttle = 1.0

## Keys ramp in; analogue triggers follow almost at once.
func _pedal(now: float, want: float, dt: float) -> float:
	return move_toward(now, want, dt * (4.5 if want > now else 9.0))
