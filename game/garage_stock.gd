extends Node3D
## Keeps every vehicle ready, so that changing in the garage takes a moment: its files, its materials (and with them its textures and
## shaders, which the engine would otherwise forget together with the vehicle), and the names of its shaders for game/shader_prep.gd.

const Warmup := preload("res://game/shader_warmup.gd")
const Vehicles := preload("res://vehicle/registry.gd")
const CarAudio := preload("res://audio/car_audio.gd")

signal progress(share: float)

## "path|kind" of all shaders of the vehicles taken in so far, see shader_warmup.gd
var keys: Array[String] = []

var _m: Node
var _held := {} ## vehicle id: [files, materials, keys]
var _tier := -1
var _run := 0

func setup(main: Node) -> void:
	_m = main
	process_mode = PROCESS_MODE_ALWAYS
	visible = false

## Takes in all vehicles at this graphics level, one after the other. Waits while the player drives. A later call replaces this one.
func fill(tier: int) -> void:
	if tier == _tier:
		return
	_tier = tier
	_run += 1
	var run := _run
	keys.clear()
	var old := _held
	_held = {}
	var all := Vehicles.list()
	for i in all.size():
		while _m.state != _m.State.LOADING and _m.state != _m.State.MENU:
			await get_tree().process_frame
		var e := all[i]
		var paths: Array[String] = [e.scene, e.visual]
		paths.append_array(Vehicles.model_files(e, tier))
		for b: int in e.sound.bands:
			for load_name: String in ["on", "off"]:
				paths.append("%s%s_%d_%s.wav" % [CarAudio.DIR, e.sound.engine, b, load_name])
		var files: Array[Resource] = []
		for p in paths:
			if ResourceLoader.exists(p) and ResourceLoader.load_threaded_request(p) == OK:
				while ResourceLoader.load_threaded_get_status(p) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
					await get_tree().process_frame
				files.append(ResourceLoader.load_threaded_get(p))
		if run != _run:
			return
		_take(e, files, tier)
		old.erase(e.id)
		progress.emit(float(i + 1) / all.size())
		await get_tree().process_frame
		if run != _run:
			return

## Puts the vehicle up once, unseen, to learn what it is made of.
func _take(e: Dictionary, files: Array[Resource], tier: int) -> void:
	var v := (load(e.visual) as PackedScene).instantiate() as Node3D
	v.set("tier", tier)
	add_child(v)
	var mats: Array[Material] = []
	var mine := {}
	for inside: bool in [false, true]:
		v.call("set_cockpit_view", inside)
		for k in Warmup.shaders_of(v):
			mine[k] = true
		mats.append_array(Warmup.materials_of(v))
	v.free()
	for k: String in mine:
		if not k in keys:
			keys.append(k)
	_held[e.id] = [files, mats, mine.keys()]

## Everything of this vehicle is there and its shaders have been drawn.
func ready_for(id: String, tier: int) -> bool:
	return tier == _tier and _held.has(id) and (DisplayServer.get_name() == "headless" or (_held[id][2] as Array).all(func(k: String) -> bool: return Warmup.is_done(tier, k)))
