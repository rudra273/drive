extends Node
## Picks a graphics tier for the device, then holds the frame rate by moving the 3D render scale, and as a
## last resort the tier. Physics is unaffected: it always runs at its own fixed rate.

signal tier_changed(tier: int)

const BASE_SCALE := [0.6, 0.8, 1.0]
## Panels beyond this many lines gain nothing at arm's length and cost a lot.
const MAX_LINES := [560.0, 864.0, 1080.0]
const ULTRA_LINES := 1440.0 ## on a 1080 line screen the picture is drawn larger and scaled down
const ULTRA_SCALE := 1.16
## A warm phone slows its graphics chip down by itself, all at once. Easing off when it reports the first heat keeps the frame rate steady.
const HEAT := [1.0, 0.84, 0.76, 0.68] ## most of the scale to use, by thermal status: none, light, moderate, severe and worse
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
var _ceil := 1.0 ## from HEAT
var _heat_t := 3.0
var _power: Object ## Android PowerManager
var _asked := 60.0
var _warm := 0 ## looks in a row with moderate heat or more
var _resting := false ## no more than 60 fps until the phone is cool again
var _stuck := 0 ## looks in a row at just 60 fps although more is wanted
var _limit := 999 ## frame rate this device turned out to manage

func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	Settings.changed.connect(_on_setting)
	get_tree().root.size_changed.connect(_apply_scale)
	if OS.has_feature("android") and Engine.has_singleton("AndroidRuntime"):
		var context: Variant = Engine.get_singleton("AndroidRuntime").getApplicationContext()
		if context != null:
			_power = context.getSystemService("power")

## Back from another app the game draws on a new surface, which knows nothing of the frame rate asked for before.
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_RESUMED and _power != null and _asked > 60.0:
		await get_tree().create_timer(1.0).timeout
		_limit = 999
		_cap()

func start() -> void:
	if int(Settings.values["auto_tier"]) < 0:
		Settings.set_value("auto_tier", guess(RenderingServer.get_video_adapter_name(), int(OS.get_memory_info().get("physical", 0)), OS.get_processor_count(), OS.has_feature("mobile")))
	_resolve()

func _on_setting(k: String) -> void:
	if k == "quality":
		_resolve()
	elif k == "fps":
		_limit = 999
		_share = _ceil
		_apply_scale()
		_cap()

func _resolve() -> void:
	var q: int = Settings.values["quality"]
	Settings.ultra = q > 2 and can_ultra()
	set_tier(q if q >= 0 else int(Settings.values["auto_tier"]))

func set_tier(t: int) -> void:
	Settings.tier = clampi(t, 0, 2)
	_share = _ceil
	_hold = 2.0
	_good = 0.0
	_bad_at_floor = 0.0
	var vp := get_viewport()
	vp.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X][Settings.tier]
	RenderingServer.directional_shadow_atlas_set_size(3072 if Settings.ultra else [1024, 2048, 2048][Settings.tier], true)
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
	Engine.max_fps = limiter(target(), DisplayServer.screen_get_refresh_rate())
	_ask_screen(float(target()))
	_stuck = 0

## Android shows games at 60 pictures a second unless their surface asks for more.
func _ask_screen(rate: float) -> void:
	if _power == null or (rate <= 60.0 and _asked <= 60.0): # as it is anyway
		return
	_asked = rate
	var activity: Variant = Engine.get_singleton("AndroidRuntime").getActivity()
	if activity == null:
		return
	var views: Array = [activity.getWindow().getDecorView()]
	while not views.is_empty():
		var v: Object = views.pop_back()
		if v == null:
			continue
		if v.has_java_method("getHolder"):
			v.getHolder().getSurface().setFrameRate(rate, 0)
		elif v.has_java_method("getChildAt"):
			for i in int(v.getChildCount()):
				views.append(v.getChildAt(i))

## What the engine's own limiter is set to. Where the screen already gives the beat, a limiter at the same rate is a second clock beside it:
## the two drift against each other and frames come late until they happen to fall into step. There it stays just above, out of the way.
static func limiter(want: int, screen: float) -> int:
	return want + 4 if absf(screen - want) < 1.5 else want

func target() -> int:
	return mini(int(Settings.values["fps"]), mini(_limit, 60 if _resting else 999))

## The frame rates this screen can show.
static func rates() -> Array[int]:
	var hz: Array = [DisplayServer.screen_get_refresh_rate()]
	if OS.has_feature("android") and Engine.has_singleton("AndroidRuntime"): # the engine is told 60 there until the game asks for more
		var activity: Variant = Engine.get_singleton("AndroidRuntime").getActivity()
		if activity != null:
			var all: Variant = activity.getWindowManager().getDefaultDisplay().getSupportedRefreshRates()
			if all is PackedFloat32Array or all is Array:
				hz = Array(all)
	return offer(hz)

## 90 only on a screen with that mode: on one with 120 it would run unevenly.
static func offer(hz: Array) -> Array[int]:
	var out: Array[int] = [30, 60]
	for r: int in [90, 120]:
		if hz.any(func(x: float) -> bool: return absf(x - r) < 2.0):
			out.append(r)
	return out

static func can_ultra() -> bool:
	return strong(RenderingServer.get_video_adapter_name(), OS.has_feature("mobile"))

## Chips well above what High needs.
static func strong(gpu: String, mobile: bool) -> bool:
	if not mobile:
		return true
	var g := gpu.to_lower()
	var m := RegEx.create_from_string("(\\d{3,4})").search(g)
	var num := int(m.get_string(1)) if m else 0
	if "adreno" in g:
		return (num >= 740 and num < 800) or (num >= 830 and num < 1000)
	if "immortalis" in g:
		return num >= 720
	return "xclipse" in g and num >= 940

func _watch_heat() -> void:
	if _power == null:
		return
	var status: Variant = _power.getCurrentThermalStatus()
	if status is int:
		feel_heat(status)

## One look at the thermal status, every 3 s. More than 60 fps is what heats a phone most: that goes first, after half a minute
## of moderate heat or at once when it is severe, and comes back when the phone has cooled down.
func feel_heat(status: int) -> void:
	_ceil = HEAT[clampi(status, 0, 3)]
	_warm = _warm + 1 if status >= 2 else 0
	var rest := status >= 3 or _warm >= 10 or (_resting and status >= 1)
	if rest != _resting:
		_resting = rest
		if int(Settings.values["fps"]) > 60:
			_share = _ceil
			_bad_at_floor = 0.0
			_apply_scale()
			_cap()

func _apply_scale() -> void:
	var lines := maxf(float(get_tree().root.size.y), 1.0)
	var s: float = (minf(ULTRA_SCALE, ULTRA_LINES / lines) if Settings.ultra else minf(BASE_SCALE[Settings.tier], MAX_LINES[Settings.tier] / lines)) * _share
	# Fewer distinct sizes: each change reallocates the 3D buffers.
	get_viewport().scaling_3d_scale = clampf(snappedf(s, 0.02), 0.25, ULTRA_SCALE)

func _process(dt: float) -> void:
	if not active or get_tree().paused or dt > 0.5:
		return
	_hold -= dt
	if _hold > 0.0:
		return
	_heat_t -= dt
	if _heat_t <= 0.0:
		_heat_t = 3.0
		_watch_heat()
	if _share > _ceil + 0.001:
		_share = maxf(_ceil, _share - STEP * 0.5)
		_hold = 0.4
		_before = 0.0
		_apply_scale()
		return
	_sum += dt
	_n += 1
	var ms := _sum / _n * 1000.0
	if _sum < 0.75 and not (_sum > 0.3 and ms * target() > 1300.0): # far too slow: do not wait for the full look
		return
	var span := _sum
	_sum = 0.0
	_n = 0
	evaluate(ms, span)

## One decision from a mean frame time. Separate from _process so it can be tested with made-up numbers.
func evaluate(ms: float, span: float) -> void:
	var want := 1000.0 / target()
	if target() > 60:
		_stuck = _stuck + 1 if absf(ms - 16.67) < 0.35 else 0
		if _stuck >= 4: # the screen gives no more: a smaller picture would not help
			_limit = 60
			_share = _ceil
			_bad_at_floor = 0.0
			_apply_scale()
			_cap()
			return
	if ms > want * 1.12:
		_good = 0.0
		if _share > MIN_SHARE + 0.001:
			# Raising the scale just failed: be slower to try again.
			if _before > 0.0 and _share > _before:
				_wait = minf(_wait * 2.0, 60.0)
			_before = 0.0
			# The time goes with the number of pixels: straight to where it should fit, not there in small steps.
			_share = maxf(MIN_SHARE, minf(_share - STEP, _share * sqrt(want / ms)))
			_hold = 0.5
			_apply_scale()
		else:
			_bad_at_floor += span
			if target() > 60 and _bad_at_floor > 4.0: # not to be had here: the next lower rate, held steadily
				_limit = 90 if target() > 90 and 90 in rates() else 60
				_bad_at_floor = 0.0
				_cap()
				return
			if _bad_at_floor > 5.0 and ms > want * 1.2 and Settings.tier > 0 and int(Settings.values["quality"]) < 0:
				Settings.set_value("auto_tier", Settings.tier - 1)
				set_tier(Settings.tier - 1)
	elif ms < want * 1.05:
		_bad_at_floor = 0.0
		_good += span
		if _good > _wait and _share < _ceil:
			_good = 0.0
			_before = _share
			_share = minf(_ceil, _share + STEP * 0.5)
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
