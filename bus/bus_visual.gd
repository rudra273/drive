class_name BusVisual
extends Node3D
## The intercity bus. Same interface as CarVisual, so the game can swap one for the other.
## Parent it to the vehicle with an identity transform: origin on the ground, midway between the axles, front -Z.
## Four wheel positions in the order FL, FR, RL, RR; a rear one is a pair of tyres.

enum Tier { LOW, MEDIUM, HIGH }

## Tail pipe of bus/src/make_bus.py, body space.
const EXHAUSTS: Array[Vector3] = [Vector3(-0.78, 0.30, 5.35)]
const Flames := preload("res://game/fx/exhaust_flames.gd")
const DIMS_PATH: String = "res://bus/bus_dims.json"
const MODELS: Array[String] = ["res://bus/bus_low.glb", "res://bus/bus_medium.glb", "res://bus/bus_high.glb"]
const COCKPIT_MODEL: String = "res://bus/bus_cockpit.glb"
const STEER_RATIO: float = 9.0          # hand-wheel angle shown per road-wheel angle
const COCKPIT_RADIUS: float = 0.55      # a camera this close to cockpit_eye switches to the detailed interior
const COCKPIT_LEAVE: float = 0.75       # and back again beyond this, so it cannot flicker at the edge
const CABIN_LEVEL: float = 0.24         # exposed light level the driver's eye adapts towards inside
const BLINK_TIME: float = 0.38          # s on, then as long off

## n name, c body, a and b livery shapes, t lettering, p pattern, m metalness, s seats, h seat trim
const PAINTS: Array[Dictionary] = [
	{n = "Coast Wave", c = Color("c9ced2"), a = Color("0b4f8f"), b = Color("18a3b8"), t = Color("0b3157"), p = "wave", m = 0.05, s = Color("1d3f6b"), h = Color("1fa0b5")},
	{n = "Canyon Dunes", c = Color("cf8a3c"), a = Color("a8401a"), b = Color("571c10"), t = Color("f0dcb8"), p = "dunes", m = 0.10, s = Color("6e2c18"), h = Color("d08a34")},
	{n = "Hill Express", c = Color("0d5a3a"), a = Color("d9cfae"), b = Color("c8932a"), t = Color("d9cfae"), p = "band", m = 0.15, s = Color("1c5a40"), h = Color("c8932a")},
	{n = "Red Arrow", c = Color("a80f16"), a = Color("c9ccd0"), b = Color("15171b"), t = Color("d4d6d9"), p = "arrow", m = 0.12, s = Color("7a1418"), h = Color("b9bcc0")},
	{n = "Night Line", c = Color("11151f"), a = Color("e06a0c"), b = Color("d9dce0"), t = Color("e06a0c"), p = "slash", m = 0.35, s = Color("23262e"), h = Color("d8660f")},
	{n = "Sunshine Coach", c = Color("d9a010"), a = Color("cfd2d4"), b = Color("0f3f86"), t = Color("0f3f86"), p = "band", m = 0.05, s = Color("173f7c"), h = Color("d9a010")},
	{n = "Alpine Silver", c = Color("9aa1a8"), a = Color("2c4f7c"), b = Color("a81920"), t = Color("22354f"), p = "slash", m = 0.75, s = Color("2f3947"), h = Color("a81920")},
]
## Rows of tex_board.png: the game's own places, in the order of PLACES in bus/src/make_bus.py.
const DESTINATIONS: Array[String] = ["Drive Odyssey", "Coast Circuit", "Desert Canyon", "Red Crossroads", "Gorge Bridge", "Night City",
	"Central Avenue", "Old Town", "Snow Mountains", "Eagle Pass", "Frozen Lake", "Tropical Island", "Harbour Village", "Palm Beach",
	"Green Countryside", "Orchard Farm"]
## Row shown for a world id of worlds/registry.gd.
const WORLD_ROWS: Dictionary[String, int] = {"coast": 1, "desert": 2, "city": 5, "snow": 8, "island": 11, "country": 14}

@onready var cockpit_eye: Marker3D = $CockpitEye
@onready var hood_eye: Marker3D = $HoodEye

## Switches to the detailed interior by itself when the active camera sits at cockpit_eye.
@export var auto_cockpit: bool = true
## Flashes the indicators by itself in slow, tight turns.
@export var auto_indicators: bool = true

var dims: Dictionary = {}
var paint_index: int = 0
var tier: int = -1
var headlights: bool = false
var cockpit_view: bool = false
var destination: int = 0
## 0 clean .. 1 filthy. Set with set_dirt().
var dirt: float = 0.0

var _body: MeshInstance3D
var _interior: MeshInstance3D
var _steering: MeshInstance3D
var _cockpit: MeshInstance3D
var _contact: MeshInstance3D
var _flares: MeshInstance3D
var _axles: Array[MultiMeshInstance3D] = []   ## front, rear: two wheels in one draw each
var _doorway: MeshInstance3D
var _door: float = 0.0
var _door_want: float = 0.0
var _beam: SpotLight3D
var _glow: OmniLight3D
var _flames: Flames = Flames.new()
var _hubs: PackedVector3Array = PackedVector3Array()
var _blur: PackedFloat32Array = [0.0, 0.0]
var _radius: float = 0.5
var _steer_axis: Vector3 = Vector3(0.0, 0.857, 0.515)

var _m_paint: ShaderMaterial
var _m_trim: ShaderMaterial
var _m_glass: ShaderMaterial
var _m_lights: ShaderMaterial
var _m_interior: ShaderMaterial
var _m_cockpit: ShaderMaterial
var _m_display: ShaderMaterial
var _m_flare: ShaderMaterial
var _m_contact: ShaderMaterial
var _m_wheels: Array[ShaderMaterial] = []
var _m_dirty: Array[ShaderMaterial] = []
var _m_grounded: Array[ShaderMaterial] = []

var _brake_shown: float = -1.0
var _reverse_shown: float = -1.0
var _brake_level: float = 0.0
var _display_timer: float = 0.0
var _signal: int = 0            # -1 left, 1 right, 2 both, 0 off
var _signal_set: int = 0        # what set_indicators() asked for
var _signal_hold: float = 0.0
var _blink_t: float = 0.0
var _blink_shown: Vector2 = Vector2(-1.0, -1.0)
var _light_timer: float = 0.0
var _light_again: int = 0
var _light_key: Vector4 = Vector4(-1.0, 0.0, 0.0, 0.0)
var _sun: DirectionalLight3D
var _flip: Basis = Basis(Vector3.UP, PI)


func _ready() -> void:
	process_priority = 200      # after the camera rig (100): the cockpit check needs this frame's camera
	_load_dims()
	_make_materials()
	_make_nodes()
	set_paint(paint_index)
	set_destination(destination)
	var t: int = tier if tier >= 0 else Tier.HIGH
	tier = -1
	set_quality(t)
	set_headlights(headlights)
	pose_showroom(0.0, 0.6)


# --------------------------------------------------------------- public interface

func paint_names() -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	for p: Dictionary in PAINTS:
		out.append(p.n)
	return out


func paint_color(i: int) -> Color:
	return PAINTS[posmod(i, PAINTS.size())].c


func set_paint(i: int) -> void:
	paint_index = posmod(i, PAINTS.size())
	if _m_paint == null:
		return
	var p: Dictionary = PAINTS[paint_index]
	_m_paint.set_shader_parameter(&"base_color", p.c)
	_m_paint.set_shader_parameter(&"color_a", p.a)
	_m_paint.set_shader_parameter(&"color_b", p.b)
	_m_paint.set_shader_parameter(&"letter_color", p.t)
	_m_paint.set_shader_parameter(&"metal", p.m)
	_m_paint.set_shader_parameter(&"livery", load("res://bus/livery_%s.png" % p.p))
	_apply_palette(p.s, p.h)


func destination_names() -> PackedStringArray:
	return PackedStringArray(DESTINATIONS)


## The place shown on the front, side and rear boards.
func set_destination(i: int) -> void:
	destination = posmod(i, DESTINATIONS.size())
	if _m_lights != null:
		_m_lights.set_shader_parameter(&"board_row", float(destination))


## Shows the name of a world of worlds/registry.gd.
func set_destination_world(id: String) -> void:
	set_destination(WORLD_ROWS.get(id, 0))


## -1 left, 1 right, 2 hazard lights, 0 off (automatic ones still work).
func set_indicators(which: int) -> void:
	_signal_set = clampi(which, -1, 2)
	_blink_t = 0.0


## The front door, on the right. It takes most of a second; there is nothing to draw while it is shut.
func open_door(on: bool, at_once: bool = false) -> void:
	_door_want = 1.0 if on else 0.0
	if at_once:
		_door = _door_want
		_show_door()


func _show_door() -> void:
	_doorway.visible = _door > 0.0
	(_doorway.material_override as ShaderMaterial).set_shader_parameter(&"open", smoothstep(0.0, 1.0, _door))


## 0 clean .. 1 filthy. Cheap to call every frame: small changes are held back until they show.
func set_dirt(amount: float) -> void:
	amount = clampf(amount, 0.0, 1.0)
	if absf(amount - dirt) < 0.004 and (amount > 0.0 or dirt == 0.0):
		return
	dirt = amount
	for m: ShaderMaterial in _m_dirty:
		m.set_shader_parameter(&"dirt", dirt)


## Colour of the local ground, as seen on the bus.
func set_dirt_color(c: Color) -> void:
	for m: ShaderMaterial in _m_dirty:
		m.set_shader_parameter(&"dirt_col", c)


func set_quality(t: int) -> void:
	t = clampi(t, 0, 2)
	_flames.set_quality(t)
	if _body == null or t == tier:
		tier = t
		return
	tier = t
	var root: Node = (load(MODELS[t]) as PackedScene).instantiate()
	_m_paint.shader = load("res://bus/shaders/paint_low.gdshader" if t == Tier.LOW else "res://bus/shaders/paint.gdshader")
	_dress(_body, root, "Body")
	_dress(_interior, root, "Interior")
	if not cockpit_view:
		_dress(_steering, root, "Steering")
	for a: int in 2:
		_axles[a].multimesh.mesh = _mesh_of(root, "WheelF" if a == 0 else "WheelR")
		_axles[a].material_override = _m_wheels[a]
	root.free()


func set_night(on: bool) -> void:
	if _glow != null:
		_glow.visible = on


func set_headlights(on: bool) -> void:
	headlights = on
	if _m_lights == null:
		return
	var k: float = 1.0 if on else 0.0
	_m_lights.set_shader_parameter(&"head", k)
	_m_lights.set_shader_parameter(&"tail", k)
	_m_interior.set_shader_parameter(&"cabin_lamp", k * 1.1)
	_m_glass.set_shader_parameter(&"cabin_lamp", k)
	_m_display.set_shader_parameter(&"lamps", k)
	_flares.visible = on
	_beam.visible = on
	_brake_shown = -1.0
	_set_rear_lamps(_brake_level, maxf(_reverse_shown, 0.0))


## Shows the driver's cab and full saloon instead of the interior meant to be seen through the windows.
func set_cockpit_view(on: bool) -> void:
	if on == cockpit_view or _body == null:
		return
	cockpit_view = on
	var root: Node = (load(COCKPIT_MODEL if on else MODELS[tier]) as PackedScene).instantiate()
	if on:
		if _cockpit.mesh == null:
			_dress(_cockpit, root, "Cockpit", true)
		_dress(_steering, root, "SteeringHi", true)
	else:
		_dress(_steering, root, "Steering")
	root.free()
	_cockpit.visible = on
	_interior.visible = not on


## Poses the bus from the physics state. Call once per rendered frame.
func update_from(v: Vehicle, delta: float) -> void:
	if _body == null or v == null:
		return
	var ws: Array[WheelState] = v.wheels
	if ws.size() < 4:
		return
	for i: int in 4:
		var w: WheelState = ws[i]
		_hubs[i] = w.hub_local
		_pose_wheel(i, w.steer, w.spin)
	for a: int in 2:
		var om: float = maxf(absf(ws[a * 2].omega), absf(ws[a * 2 + 1].omega))
		_blur[a] = lerpf(_blur[a], smoothstep(16.0, 46.0, om), 1.0 - exp(-delta * 8.0))
		_m_wheels[a].set_shader_parameter(&"blur", _blur[a])
	_steering.basis = Basis(_steer_axis, -v.steer_angle * STEER_RATIO)
	_brake_level = move_toward(_brake_level, 1.0 if v.brake > 0.03 else 0.0, delta * 14.0)
	_set_rear_lamps(_brake_level, 1.0 if v.gear < 0 else 0.0)
	_step_indicators(v.steer_angle, absf(v.speed), delta)
	if _door != _door_want:
		_door = move_toward(_door, _door_want, delta * 1.3)
		_show_door()
	_pose_contact(ws)
	_flames.burn(v.nitro_active, delta)
	if cockpit_view:
		_display_timer -= delta
		_m_display.set_shader_parameter(&"rev", clampf(v.rpm / maxf(v.redline * 1.16, 1.0), 0.0, 1.0))
		if _display_timer <= 0.0:
			_display_timer = 0.1
			_m_display.set_shader_parameter(&"speed", absf(v.speed) * 3.6)
			_m_display.set_shader_parameter(&"gear", v.gear)


## Shows the nitro flames for a moment behind the loading screen, so their shader compiles there.
func prewarm_flames(on: bool) -> void:
	_flames.prewarm(on)


## Showroom helper: steers (+ = right) and rolls the wheels without a Vehicle.
func pose_showroom(steer: float, spin: float, brake: float = 0.0) -> void:
	_flames.put_out()
	for i: int in 4:
		_pose_wheel(i, steer if i < 2 else 0.0, spin)
	_steering.basis = Basis(_steer_axis, -steer * STEER_RATIO)
	_set_rear_lamps(brake, 0.0)
	_show_blink(Vector2.ZERO)


## For the showroom and tests: 0 = sharp rims, 1 = fully blurred.
func set_wheel_blur(b: float) -> void:
	for m: ShaderMaterial in _m_wheels:
		m.set_shader_parameter(&"blur", b)


## Call after switching time of day to skip the half-second poll.
func refresh_ground_light() -> void:
	_light_timer = 0.0
	_light_again = 3


## light = what a white, upward-facing surface next to the bus would look like (linear).
func set_ground_light(light: Color) -> void:
	var g: Vector3 = Vector3(light.r, light.g, light.b) * 0.17
	for m: ShaderMaterial in _m_grounded:
		m.set_shader_parameter(&"ground_light", g)


# --------------------------------------------------------------- internals

func _process(delta: float) -> void:
	_light_timer -= delta
	if _light_timer <= 0.0:
		_light_timer = 0.5
		_measure_ground_light()
	if not auto_cockpit:
		return
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam != null:
		# From the body, like the camera itself: a point of its own would be a tick late after a jump to another place.
		var body: Node3D = get_parent() as Node3D
		var eye: Vector3 = cockpit_eye.global_position
		if body != null:
			eye = body.get_global_transform_interpolated() * body.to_local(eye)
		var seen: Vector3 = cam.get_global_transform_interpolated().origin if cam.is_physics_interpolated() else cam.global_position
		set_cockpit_view(eye.distance_to(seen) < (COCKPIT_LEAVE if cockpit_view else COCKPIT_RADIUS))


## The body reflects and is lit by the road under it. Same estimate as CarVisual, redone only when sun or sky change.
func _measure_ground_light() -> void:
	if not is_instance_valid(_sun) or not _sun.is_inside_tree() or _sun.get_world_3d() != get_world_3d(): # the next world may be loaded, with a sun of its own
		_sun = null
		var found: Array[Node] = get_tree().root.find_children("*", "DirectionalLight3D", true, false)
		for n in found:
			if (n as DirectionalLight3D).get_world_3d() == get_world_3d():
				_sun = n
				break
	var cam: Camera3D = get_viewport().get_camera_3d()
	var e: Environment = cam.environment if cam != null and cam.environment != null else get_world_3d().environment
	var up: float = 0.0
	var power: float = 0.0
	if _sun != null and _sun.is_visible_in_tree():
		up = maxf(_sun.global_basis.z.y, 0.0)
		power = _sun.light_energy
	var key: Vector4 = Vector4(up, power, e.background_energy_multiplier * e.tonemap_exposure if e != null else 0.0, float(e.sky.get_instance_id() % 9973) if e != null and e.sky != null else 0.0)
	if not key.is_equal_approx(_light_key):
		_light_key = key
		_light_again = 3
	if _light_again <= 0:
		return
	_light_again -= 1           # the engine rebuilds the sky's light map a frame late, so measure again
	_light_timer = 0.1
	var light: Color = Color(0.0, 0.0, 0.0)
	var inside: Color = Color(0.0, 0.0, 0.0)
	if _sun != null:
		light = _sun.light_color.srgb_to_linear() * (up * power)
		inside = _sun.light_color.srgb_to_linear() * (maxf(up, 0.35 * smoothstep(0.0, 0.08, up)) * power)
	if e != null and e.sky != null:
		var img: Image = RenderingServer.environment_bake_panorama(e.get_rid(), true, Vector2i(16, 8))
		if img != null and not img.is_empty():
			var sky_up: Color = img.get_pixel(8, 0)
			var side: Color = (img.get_pixel(0, 3) + img.get_pixel(4, 3) + img.get_pixel(8, 3) + img.get_pixel(12, 3)) * 0.25
			light += sky_up
			inside += Color(maxf(sky_up.r, side.r), maxf(sky_up.g, side.g), maxf(sky_up.b, side.b))
	elif e != null:
		var amb: Color = e.ambient_light_color.srgb_to_linear() * e.ambient_light_energy
		light += amb
		inside += amb
	set_ground_light(light)
	var cabin: Vector3 = Vector3(inside.r, inside.g, inside.b) * 0.17
	# the eye takes most of the colour of the sky out of the light in the cab
	cabin = cabin.lerp(Vector3(1.02, 1.0, 0.97) * cabin.dot(Vector3(0.2126, 0.7152, 0.0722)), 0.75)
	var seen: float = cabin.dot(Vector3(0.2126, 0.7152, 0.0722)) * (e.tonemap_exposure if e != null else 1.0)
	_m_cockpit.set_shader_parameter(&"cabin_light", cabin * clampf(pow(CABIN_LEVEL / maxf(seen, 0.001), 0.8), 1.0, 3.0))


func _pose_wheel(i: int, steer: float, spin: float) -> void:
	# the mesh is a left wheel (face at -X); right wheels are the same mesh turned round
	var b: Basis = Basis(Vector3.UP, -steer) * Basis(Vector3.RIGHT, -spin)
	_axles[i >> 1].multimesh.set_instance_transform(i & 1, Transform3D(b if i & 1 == 0 else b * _flip, _hubs[i]))


func _set_rear_lamps(brake: float, reverse: float) -> void:
	if brake != _brake_shown:
		_brake_shown = brake
		_m_lights.set_shader_parameter(&"brake", brake)
		_m_flare.set_shader_parameter(&"tail", 0.3 + 0.7 * brake)
	if reverse != _reverse_shown:
		_reverse_shown = reverse
		_m_lights.set_shader_parameter(&"reverse", reverse)


func _step_indicators(steer: float, speed: float, delta: float) -> void:
	_signal_hold = maxf(0.0, _signal_hold - delta)
	if auto_indicators and absf(steer) > 0.20 and speed > 0.5 and speed < 10.0:
		var now: int = 1 if steer > 0.0 else -1
		if _signal != now:
			_blink_t = 0.0
		_signal = now
		_signal_hold = 0.8
	elif _signal_hold <= 0.0:
		_signal = 0
	var use: int = _signal_set if _signal_set != 0 else _signal
	if use == 0:
		_show_blink(Vector2.ZERO)
		return
	_blink_t = fmod(_blink_t + delta, BLINK_TIME * 2.0)
	var on: float = 1.0 if _blink_t < BLINK_TIME else 0.0
	_show_blink(Vector2(on if use != 1 else 0.0, on if use != -1 else 0.0))


func _show_blink(b: Vector2) -> void:
	if b != _blink_shown:
		_blink_shown = b
		_m_lights.set_shader_parameter(&"blink", b)
		_m_display.set_shader_parameter(&"blink", b)


func _pose_contact(ws: Array[WheelState]) -> void:
	# lie on the ground under the tyres, whatever the body is doing; fade out when airborne
	var grounded: int = 0
	var up: Vector3 = Vector3.ZERO
	var c: Vector3 = Vector3.ZERO
	for w: WheelState in ws:
		if w.grounded:
			grounded += 1
			up += w.normal
			c += w.contact
	if grounded < 2 or up.length_squared() < 0.01:
		_contact.visible = false
		return
	_contact.visible = true
	up = up.normalized()
	var g: Transform3D = global_transform
	var plane: Plane = Plane(up, c / float(grounded))
	var origin: Vector3 = plane.project(g.origin) + up * 0.012
	var right: Vector3 = (-g.basis.z).cross(up).normalized()
	_contact.global_transform = Transform3D(Basis(right, up, right.cross(up)), origin + right.cross(up) * 0.10)


func _load_dims() -> void:
	var f: FileAccess = FileAccess.open(DIMS_PATH, FileAccess.READ)
	if f != null:
		var d: Variant = JSON.parse_string(f.get_as_text())
		if d is Dictionary:
			dims = d
	var half: float = float(dims.get("wheelbase", 5.6)) * 0.5
	var tf: float = float(dims.get("track_front", 2.08)) * 0.5
	var tr: float = float(dims.get("track_rear", 1.77)) * 0.5
	_radius = float(dims.get("radius_front", 0.5))
	_hubs = PackedVector3Array([Vector3(-tf, _radius, -half), Vector3(tf, _radius, -half), Vector3(-tr, _radius, half), Vector3(tr, _radius, half)])
	var ax: Array = dims.get("steer_axis", [0.0, 0.857, 0.515])
	_steer_axis = Vector3(ax[0], ax[1], ax[2]).normalized()


func _mat(path: String) -> ShaderMaterial:
	var m: ShaderMaterial = ShaderMaterial.new()
	m.shader = load(path)
	return m


func _make_materials() -> void:
	_m_paint = _mat("res://bus/shaders/paint.gdshader")
	_m_paint.set_shader_parameter(&"detail", load("res://bus/tex_detail.png"))
	_m_trim = _mat("res://car/shaders/trim.gdshader")
	_m_glass = _mat("res://bus/shaders/glass.gdshader")
	_m_lights = _mat("res://bus/shaders/lights.gdshader")
	_m_lights.set_shader_parameter(&"board", load("res://bus/tex_board.png"))
	_m_lights.set_shader_parameter(&"board_rows", float(DESTINATIONS.size()))
	_m_interior = _mat("res://bus/shaders/interior.gdshader")
	_m_cockpit = _mat("res://bus/shaders/cockpit.gdshader")
	_m_display = _mat("res://bus/shaders/display.gdshader")
	_m_flare = _mat("res://car/shaders/flare.gdshader")
	_m_flare.set_shader_parameter(&"head", 1.0)
	_m_contact = _mat("res://car/shaders/contact.gdshader")
	_m_contact.set_shader_parameter(&"tex", load("res://bus/tex_contact.png"))
	_m_contact.render_priority = -1
	var tyre: Texture2D = load("res://bus/tex_tyre.png")
	for a: int in 2:
		var m: ShaderMaterial = _mat("res://bus/shaders/wheel.gdshader")
		m.set_shader_parameter(&"tyre_map", tyre)
		_m_wheels.append(m)
	_m_dirty = [_m_paint, _m_trim, _m_glass, _m_wheels[0], _m_wheels[1]]
	_m_grounded = [_m_paint, _m_trim, _m_glass, _m_wheels[0], _m_wheels[1], _m_interior, _m_cockpit]
	var mask: Texture2D = load("res://car/tex_dirt.res")
	var half: float = float(dims.get("wheelbase", 5.6)) * 0.5
	for m: ShaderMaterial in _m_dirty:
		m.set_shader_parameter(&"dirt_tex", mask)
		m.set_shader_parameter(&"dirt_axles", Vector2(-half, half))
		m.set_shader_parameter(&"dirt_zone", Vector4(0.45, 1.70, 3.6, 5.3))


func _apply_palette(seat: Color, accent: Color) -> void:
	# rgb is linear here, w = roughness. Order matches P and I in bus/src/make_bus.py
	var none: Vector4 = Vector4(0.02, 0.02, 0.02, 0.6)
	var out: Array[Vector4] = [
		Vector4(0.030, 0.031, 0.033, 0.55), Vector4(0.007, 0.007, 0.008, 0.08), Vector4(0.34, 0.345, 0.35, 0.38), Vector4(0.006, 0.006, 0.006, 0.75),
		Vector4(0.62, 0.63, 0.65, 0.16), Vector4(0.82, 0.84, 0.86, 0.02), Vector4(0.010, 0.010, 0.010, 0.7), Vector4(0.007, 0.007, 0.007, 0.95),
		Vector4(0.62, 0.60, 0.50, 0.45), Vector4(0.02, 0.02, 0.022, 0.5), Vector4(0.20, 0.205, 0.21, 0.5), none, none, none, none, none]
	var out_m: PackedFloat32Array = [0.0, 0.0, 0.9, 0.0, 1.0, 1.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
	_m_trim.set_shader_parameter(&"pal", out)
	_m_trim.set_shader_parameter(&"pal_m", out_m)
	var s: Color = seat.srgb_to_linear()
	var h: Color = accent.srgb_to_linear()
	var ins: Array[Vector4] = [
		Vector4(0.105, 0.106, 0.112, 0.55), Vector4(0.012, 0.012, 0.013, 0.12), Vector4(0.45, 0.46, 0.47, 0.35), Vector4(s.r, s.g, s.b, 0.85),
		Vector4(h.r, h.g, h.b, 0.8), Vector4(0.50, 0.50, 0.485, 0.7), Vector4(0.50, 0.51, 0.53, 0.3), Vector4(0.27, 0.275, 0.285, 0.65),
		Vector4(0.72, 0.42, 0.025, 0.4), Vector4(0.075, 0.078, 0.085, 0.8), Vector4(0.022, 0.022, 0.023, 0.65), Vector4(0.085, 0.086, 0.092, 0.6),
		Vector4(0.78, 0.78, 0.76, 0.5), none, none, Vector4(0.55, 0.55, 0.53, 0.8)]
	var ins_m: PackedFloat32Array = [0.0, 0.0, 0.8, 0.0, 0.0, 0.0, 0.9, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
	for m: ShaderMaterial in [_m_interior, _m_cockpit]:
		m.set_shader_parameter(&"pal", ins)
		m.set_shader_parameter(&"pal_m", ins_m)


func _setup(m: GeometryInstance3D, n: String) -> void:
	m.name = n
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# posed every rendered frame, so the engine must not interpolate it again
	m.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(m)


func _mesh_node(n: String) -> MeshInstance3D:
	var m: MeshInstance3D = MeshInstance3D.new()
	_setup(m, n)
	return m


func _make_nodes() -> void:
	_body = _mesh_node("Body")
	_interior = _mesh_node("Interior")
	_steering = _mesh_node("Steering")
	_cockpit = _mesh_node("Cockpit")
	_cockpit.visible = false
	for a: int in 2:
		var mm: MultiMesh = MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.instance_count = 2
		var mi: MultiMeshInstance3D = MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.custom_aabb = AABB(Vector3(-1.6, -0.4, _hubs[a * 2].z - 0.8), Vector3(3.2, 1.8, 1.6))
		_setup(mi, "WheelsFront" if a == 0 else "WheelsRear")
		_axles.append(mi)
	# one simplified, slightly shrunk caster for the whole bus: a single draw per shadow split
	var caster: MeshInstance3D = _mesh_node("ShadowProxy")
	caster.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	var sr: Node = (load("res://bus/bus_shadow.glb") as PackedScene).instantiate()
	caster.mesh = _mesh_of(sr, "ShadowProxy")
	sr.free()
	_contact = _mesh_node("ContactShadow")
	var pm: PlaneMesh = PlaneMesh.new()
	pm.size = Vector2(4.0, 13.0)
	pm.material = _m_contact
	_contact.mesh = pm
	_contact.position = Vector3(0.0, 0.012, 0.10)
	_flares = _mesh_node("Flares")
	_flares.mesh = _flare_mesh()
	_flares.material_override = _m_flare
	_flares.custom_aabb = AABB(Vector3(-2.0, 0.0, -6.0), Vector3(4.0, 3.0, 12.0))
	_doorway = _mesh_node("Doorway")
	var door: QuadMesh = QuadMesh.new()
	door.size = Vector2(0.83, 2.20)
	_doorway.mesh = door
	_doorway.material_override = _mat("res://bus/shaders/doorway.gdshader")
	_doorway.transform = Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(1.29, 1.50, -3.915))
	_doorway.visible = false
	add_child(_flames)
	_flames.setup(EXHAUSTS)
	_glow = OmniLight3D.new()
	_glow.name = "NightGlow"
	_glow.position = Vector3(1.4, 5.2, 7.0)
	_glow.omni_range = 13.0
	_glow.light_color = Color(1.0, 0.90, 0.78)
	_glow.light_energy = 5.0
	_glow.light_specular = 0.5
	_glow.visible = false
	add_child(_glow)
	_beam = SpotLight3D.new()
	_beam.name = "Beam"
	_beam.position = Vector3(0.0, 1.55, -5.3)
	_beam.rotation.x = deg_to_rad(-7.0)
	_beam.light_color = Color(0.94, 0.97, 1.0)
	_beam.light_energy = 75.0
	_beam.spot_range = 90.0
	_beam.spot_angle = 48.0
	_beam.spot_angle_attenuation = 2.2      # higher = softer rim on the road
	_beam.spot_attenuation = 0.8
	_beam.shadow_enabled = false
	_beam.visible = false
	add_child(_beam)
	var sp: Array = dims.get("steer_pivot", [-0.62, 1.5, -4.45])
	_steering.position = Vector3(sp[0], sp[1], sp[2])


func _mesh_of(root: Node, n: String) -> Mesh:
	var m: MeshInstance3D = root.find_child(n) as MeshInstance3D
	return m.mesh if m != null else null


func _dress(target: MeshInstance3D, root: Node, n: String, cockpit: bool = false) -> void:
	var mesh: Mesh = _mesh_of(root, n)
	target.mesh = mesh
	if mesh == null:            # Low has its hand wheel inside the interior mesh
		return
	for s: int in mesh.get_surface_count():
		var use: Material = null
		match mesh.surface_get_material(s).resource_name:
			"paint": use = _m_paint
			"trim": use = _m_trim
			"glass": use = _m_glass
			"light": use = _m_lights
			"interior": use = _m_cockpit if cockpit else _m_interior
			"display": use = _m_display
		target.set_surface_override_material(s, use)


func _flare_mesh() -> ArrayMesh:
	var pts: Array[Vector3] = [Vector3(-0.85, 0.93, -5.10), Vector3(0.85, 0.93, -5.10), Vector3(-1.08, 1.42, 5.36), Vector3(1.08, 1.42, 5.36)]
	var corner: Array[Vector2] = [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]
	var v: PackedVector3Array = PackedVector3Array()
	var n: PackedVector3Array = PackedVector3Array()
	var c: PackedColorArray = PackedColorArray()
	var u: PackedVector2Array = PackedVector2Array()
	for i: int in 4:
		for k: Vector2 in corner:
			v.append(pts[i])
			n.append(Vector3(0, 0, -1.0 if i < 2 else 1.0))
			c.append(Color(0.8, 0.9, 1.0) if i < 2 else Color(1.0, 0.04, 0.02))
			u.append(k)
	var arr: Array = []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_COLOR] = c
	arr[Mesh.ARRAY_TEX_UV] = u
	var m: ArrayMesh = ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m
