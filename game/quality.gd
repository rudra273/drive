extends Node
## Picks a graphics tier for the device, then holds the frame rate by moving the 3D render scale, and as a
## last resort the tier. Physics is unaffected: it always runs at its own fixed rate.

signal tier_changed(tier: int)

const BASE_SCALE := [0.6, 0.8, 1.0]
## Panels beyond this many lines gain nothing at arm's length and cost a lot.
const MAX_LINES := [560.0, 864.0, 1080.0]
const MIN_SHARE := 0.62
const STEP := 0.08

var active := false
var _share := 1.0
var _sum := 0.0
var _n := 0
var _good := 0.0
var _bad_at_floor := 0.0
var _wait := 4.0
var _hold := 0.0
var _before := 0.0

func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	Settings.changed.connect(_on_setting)
	get_tree().root.size_changed.connect(_apply_scale)

func start() -> void:
	if int(Settings.values["auto_tier"]) < 0:
		Settings.set_value("auto_tier", guess(RenderingServer.get_video_adapter_name(), int(OS.get_memory_info().get("physical", 0)), OS.get_processor_count(), OS.has_feature("mobile")))
	_resolve()

func _on_setting(k: String) -> void:
	if k == "quality":
		_resolve()
	elif k == "fps30":
		_cap()

func _resolve() -> void:
	var q: int = Settings.values["quality"]
	set_tier(q if q >= 0 else int(Settings.values["auto_tier"]))

func set_tier(t: int) -> void:
	Settings.tier = clampi(t, 0, 2)
	_share = 1.0
	_hold = 2.0
	_good = 0.0
	_bad_at_floor = 0.0
	var vp := get_viewport()
	vp.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X][Settings.tier]
	RenderingServer.directional_shadow_atlas_set_size([1024, 2048, 2048][Settings.tier], true)
	_cap()
	_apply_scale()
	tier_changed.emit(Settings.tier)

## Makes the renderer allocate its 3D buffers afresh. While worlds are swapped there is no environment, so glow and its
## buffers go away; when they return with 4x MSAA at full scale, Adreno drivers keep showing the old, black one.
## Call it with the new world in place and the loading screen still up.
func rebuild_buffers() -> void:
	var vp := get_viewport()
	var want: Viewport.MSAA = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X][Settings.tier]
	if want == Viewport.MSAA_DISABLED:
		return
	vp.msaa_3d = Viewport.MSAA_DISABLED
	for i in 2:
		await get_tree().process_frame
	vp.msaa_3d = want
	await get_tree().process_frame

## Frame times of the next seconds say nothing about the graphics level: something else is being done.
func hold(seconds: float) -> void:
	_hold = maxf(_hold, seconds)
	_sum = 0.0
	_n = 0

func _cap() -> void:
	Engine.max_fps = target()

func target() -> int:
	return 30 if Settings.values["fps30"] else 60

func _apply_scale() -> void:
	var lines := maxf(float(get_tree().root.size.y), 1.0)
	var s: float = minf(BASE_SCALE[Settings.tier], MAX_LINES[Settings.tier] / lines) * _share
	# Fewer distinct sizes: each change reallocates the 3D buffers.
	get_viewport().scaling_3d_scale = clampf(snappedf(s, 0.02), 0.25, 1.0)

func _process(dt: float) -> void:
	if not active or get_tree().paused or dt > 0.5:
		return
	_hold -= dt
	if _hold > 0.0:
		return
	_sum += dt
	_n += 1
	if _sum < 0.75:
		return
	var ms := _sum / _n * 1000.0
	_sum = 0.0
	_n = 0
	evaluate(ms, 0.75)

## One decision from a mean frame time. Separate from _process so it can be tested with made-up numbers.
func evaluate(ms: float, span: float) -> void:
	var want := 1000.0 / target()
	if ms > want * 1.12:
		_good = 0.0
		if _share > MIN_SHARE + 0.001:
			# Raising the scale just failed: be slower to try again.
			if _before > 0.0 and _share > _before:
				_wait = minf(_wait * 2.0, 60.0)
			_before = 0.0
			_share = maxf(MIN_SHARE, _share - STEP * (2.0 if ms > want * 1.5 else 1.0))
			_hold = 0.5
			_apply_scale()
		else:
			_bad_at_floor += span
			if _bad_at_floor > 5.0 and ms > want * 1.2 and Settings.tier > 0 and int(Settings.values["quality"]) < 0:
				Settings.set_value("auto_tier", Settings.tier - 1)
				set_tier(Settings.tier - 1)
	elif ms < want * 1.05:
		_bad_at_floor = 0.0
		_good += span
		if _good > _wait and _share < 1.0:
			_good = 0.0
			_before = _share
			_share = minf(1.0, _share + STEP * 0.5)
			_apply_scale()

func share() -> float:
	return _share

static func guess(gpu: String, ram: int, cores: int, mobile: bool) -> int:
	if not mobile:
		return 2
	var g := gpu.to_lower()
	var num := 0
	var m := RegEx.create_from_string("(\\d{2,4})").search(g)
	if m:
		num = int(m.get_string(1))
	var t := 1
	if "adreno" in g:
		t = 2 if num >= 730 and num < 1000 else 1 if num >= 640 else 0
	elif "immortalis" in g or "xclipse" in g:
		t = 2
	elif "mali-g" in g:
		t = 2 if num >= 710 and num < 1000 else 1 if num in [76, 77, 78, 68, 610, 615] else 0
	elif "mali" in g or "powervr" in g or "swiftshader" in g:
		t = 0
	var gb := ram / 1073741824.0
	if (gb > 0.1 and gb < 4.5) or cores < 6:
		t = 0
	elif gb > 0.1 and gb < 7.0:
		t = mini(t, 1)
	return t
