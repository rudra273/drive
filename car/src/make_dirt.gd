extends SceneTree
## Bakes car/tex_dirt.res, a tiling 256 px mask shared by the dirt on the car and the sand blowing over the road.
## tools/heavy.sh godot --headless -s car/src/make_dirt.gd [-- png=<preview.png>]
## r: soft blotches (where dirt settles first), g: fine grain.
const N := 256

func _initialize() -> void:
	var big := _noise(11, 0.018, 4)
	var fine := _noise(29, 0.42, 2)
	var img := Image.create(N, N, false, Image.FORMAT_RG8)
	for y in N:
		for x in N:
			img.set_pixel(x, y, Color(big.get_pixel(x, y).r, fine.get_pixel(x, y).r, 0.0))
	img.generate_mipmaps()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("png="):
			img.save_png(a.substr(4))
	print("tex_dirt.res: ", error_string(ResourceSaver.save(ImageTexture.create_from_image(img), "res://car/tex_dirt.res", ResourceSaver.FLAG_COMPRESS)))
	quit()

func _noise(s: int, f: float, octaves: int) -> Image:
	var n := FastNoiseLite.new()
	n.seed = s
	n.frequency = f
	n.fractal_octaves = octaves
	return n.get_seamless_image(N, N, false, false, 0.25, true)
