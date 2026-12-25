extends SceneTree
## Draws the one-colour themed icon layer. The picture layers come from tools/make_art.py.
## godot --headless -s ui/src/make_icon.gd
func _fg(mono: bool) -> String:
	var road := "#ffffff" if mono else "#0b1013"
	var kerb := "#ffffff" if mono else "#ffc21a"
	var dash := "#000000" if mono else "#f4f6f3"
	return '<path d="M92 432C110 330 262 330 262 270C262 228 196 226 212 172H226C224 214 352 218 352 282C352 344 300 352 330 432Z" fill="%s"/><path d="M212 432C214 336 308 332 306 274C304 226 206 222 219 176" fill="none" stroke="%s" stroke-width="7" stroke-dasharray="30 22"/><path d="M130 352C168 318 262 316 262 270C262 246 240 236 224 222" fill="none" stroke="%s" stroke-width="15"/>' % [road, dash, kerb]
func _svg(body: String, box: String = "0 0 432 432", d: String = "") -> String:
	return '<svg xmlns="http://www.w3.org/2000/svg" width="432" height="432" viewBox="%s">%s%s</svg>' % [box, d, body]
func _png(svg: String, size: int, path: String) -> void:
	var img := Image.new()
	img.load_svg_from_string(svg, size / 432.0)
	img.resize(size, size, Image.INTERPOLATE_LANCZOS)
	img.save_png(path)
func _initialize() -> void:
	_png(_svg(_fg(true)), 432, "res://ui/icon/adaptive_mono_432.png")
	quit()
