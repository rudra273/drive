extends SceneTree
## Bakes game/fx/spray.res: a 2x2 sheet of 128 px tiles, three clumps of flying water (root at the bottom) and one patch of foam.
## tools/heavy.sh godot --headless -s game/fx/build/make_spray.gd [-- png=<preview.png>]
## r: thickness, g: brightness inside the clump.
const N := 128

func _initialize() -> void:
	var img := Image.create(N * 2, N * 2, false, Image.FORMAT_RGBA8)
	for t in 3:
		_clump(img, t)
	_foam(img)
	img.generate_mipmaps()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("png="):
			img.save_png(a.substr(4))
	print("spray.res: ", error_string(ResourceSaver.save(ImageTexture.create_from_image(img), "res://game/fx/spray.res", ResourceSaver.FLAG_COMPRESS)))
	quit()

func _clump(img: Image, t: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 41 + t * 13
	var h := PackedFloat32Array()
	h.resize(N * N)
	# Fingers of water from the foot, each a row of drops that get smaller and drift apart.
	for f in 17:
		var a := rng.randfn(0.0, 0.42)
		var reach := rng.randf_range(0.45, 0.95) * (1.0 - 0.35 * absf(a))
		var n := rng.randi_range(9, 15)
		for i in n:
			var k := (i + rng.randf()) / n
			var wide := rng.randfn(0.0, 0.02 + 0.05 * k)
			var x := 0.5 + rng.randfn(0.0, 0.05) * (1.0 - k) + sin(a) * k * reach * 0.62 + wide
			var y := 0.96 - cos(a) * k * reach * 0.92
			var r := lerpf(0.075, 0.014, sqrt(k)) * rng.randf_range(0.6, 1.3)
			_drop(h, x, y, r, r * rng.randf_range(1.2, 2.4), a, lerpf(0.62, 1.0, k))
	var noise := FastNoiseLite.new()
	noise.seed = 3 + t
	noise.frequency = 0.05
	for y in N:
		for x in N:
			var u := (x + 0.5) / N
			var v := (y + 0.5) / N
			var mist := maxf(0.0, 1.0 - Vector2((u - 0.5) * 2.1, (v - 0.72) * 1.7).length()) * (0.55 + 0.45 * noise.get_noise_2d(x, y)) * 0.40
			var edge := smoothstep(0.0, 0.05, minf(minf(u, 1.0 - u), minf(v, 1.0 - v)))
			var c := clampf(maxf(h[y * N + x], mist), 0.0, 1.0) * edge
			img.set_pixel((t & 1) * N + x, (t >> 1) * N + y, Color(c, clampf(0.35 + 0.65 * h[y * N + x] + 0.25 * (0.6 - v), 0.0, 1.0), 0.0, 1.0))

func _drop(h: PackedFloat32Array, cx: float, cy: float, rx: float, ry: float, turn: float, top: float) -> void:
	var reach := int(maxf(rx, ry) * N) + 2
	var px := int(cx * N)
	var py := int(cy * N)
	for y in range(maxi(py - reach, 0), mini(py + reach, N - 1) + 1):
		for x in range(maxi(px - reach, 0), mini(px + reach, N - 1) + 1):
			var p := Vector2((x + 0.5) / N - cx, (y + 0.5) / N - cy).rotated(-turn)
			var d := Vector2(p.x / rx, p.y / ry).length()
			if d < 1.0:
				h[y * N + x] = maxf(h[y * N + x], top * smoothstep(1.0, 0.35, d))

func _foam(img: Image) -> void:
	var cells := FastNoiseLite.new()
	cells.noise_type = FastNoiseLite.TYPE_CELLULAR
	cells.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
	cells.frequency = 0.075
	var soft := FastNoiseLite.new()
	soft.frequency = 0.03
	for y in N:
		for x in N:
			var p := Vector2((x + 0.5) / N * 2.0 - 1.0, (y + 0.5) / N * 2.0 - 1.0)
			var r := p.length() + 0.12 * soft.get_noise_2d(x, y)
			# Bubbles meet in thin bright lines; most of them at the rim, where the ripple runs.
			var web := 1.0 - clampf((cells.get_noise_2d(x, y) + 1.0) * 1.7, 0.0, 1.0)
			var ring := exp(-pow((r - 0.70) / 0.13, 2.0))
			var body := smoothstep(0.80, 0.15, r)
			var c := clampf((web * 0.9 + 0.25) * (ring * 0.9 + body * 0.7), 0.0, 1.0) * smoothstep(1.0, 0.86, p.length())
			img.set_pixel(N + x, N + y, Color(c, 1.0, 0.0, 1.0))
