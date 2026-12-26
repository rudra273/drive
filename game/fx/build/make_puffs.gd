extends SceneTree
## Bakes game/fx/puffs.res: a 2x2 sheet of four billowing puffs, 128 px each.
## tools/heavy.sh godot --headless -s game/fx/build/make_puffs.gd [-- png=<preview.png>]
## r: thickness (the shader thins a puff by cutting this down), g, b: surface slope for lighting, a: crevice shade.
const N := 128
const BLOBS := 20

func _initialize() -> void:
	var img := Image.create(N * 2, N * 2, false, Image.FORMAT_RGBA8)
	for t in 4:
		_tile(img, t)
	img.generate_mipmaps()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("png="):
			img.save_png(a.substr(4))
	print("puffs.res: ", error_string(ResourceSaver.save(ImageTexture.create_from_image(img), "res://game/fx/puffs.res", ResourceSaver.FLAG_COMPRESS)))
	quit()

func _tile(img: Image, t: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 101 + t * 17
	var noise := FastNoiseLite.new()
	noise.seed = 7 + t
	noise.frequency = 0.022
	noise.fractal_octaves = 4
	noise.fractal_gain = 0.42
	var bx := PackedFloat32Array()
	var by := PackedFloat32Array()
	var br := PackedFloat32Array()
	for i in BLOBS:
		var a := rng.randf() * TAU
		var d := sqrt(rng.randf()) * 0.62
		bx.append(cos(a) * d)
		by.append(sin(a) * d)
		br.append(lerpf(0.50, 0.24, d / 0.62) * rng.randf_range(0.75, 1.25))
	var h := PackedFloat32Array()
	h.resize(N * N)
	for y in N:
		for x in N:
			# Warped coordinates turn the round lobes into curls.
			var u := (x + 0.5) / N * 2.0 - 1.0 + noise.get_noise_2d(x, y) * 0.34
			var v := (y + 0.5) / N * 2.0 - 1.0 + noise.get_noise_2d(x + 300.0, y) * 0.34
			var sum := 0.0
			for i in BLOBS:
				var q := 1.0 - ((u - bx[i]) * (u - bx[i]) + (v - by[i]) * (v - by[i])) / (br[i] * br[i])
				if q > 0.0:
					var b := q * (0.55 + br[i])
					sum += b * b * b
			h[y * N + x] = pow(sum, 1.0 / 3.0) * (1.0 + 0.42 * noise.get_noise_2d(x * 1.9, y * 1.9 + 500.0))
	for y in N:
		for x in N:
			var c := h[y * N + x]
			var gx := h[y * N + mini(x + 5, N - 1)] - h[y * N + maxi(x - 5, 0)]
			var gy := h[mini(y + 5, N - 1) * N + x] - h[maxi(y - 5, 0) * N + x]
			var p := Vector2((x + 0.5) / N * 2.0 - 1.0, (y + 0.5) / N * 2.0 - 1.0)
			var rad := p.length()
			# Local lobes plus the roundness of the whole puff. +y is up in the sprite, so the row gradient flips.
			var n := Vector2(-gx, gy) * 0.85 + Vector2(p.x, -p.y) * 0.55
			n = n / sqrt(1.0 + n.length_squared())
			var thick := clampf(c * 0.85, 0.0, 1.0) * smoothstep(0.97, 0.30, rad)
			var crev := clampf(0.35 + 0.75 * (c - 0.45 * (1.0 - rad)), 0.0, 1.0)
			img.set_pixel((t & 1) * N + x, (t >> 1) * N + y, Color(thick, n.x * 0.5 + 0.5, n.y * 0.5 + 0.5, crev))
