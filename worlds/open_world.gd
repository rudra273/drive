class_name OpenWorld
extends Node3D
## Free-roam world engine. Everything about a world comes from its baked data (worlds/build/); there is no code per world.
## Same interface as World, plus is_open, nearest_road, road_transform, map_lines, map_bounds, places, and the exits to other worlds.
signal built
signal progress(p: float)

const TEX := "res://world/tex/"
const SH := "res://worlds/shaders/"
const Link := preload("res://worlds/link_tunnel.gd")
const HALF := 1536.0
const CELL := 3.0
const TILE := 128.0
const KC := 64.0 ## instance cell size
const CAMERA_FAR := 12000.0
const NO_SHADOW_SUN := 1.9
const TIMES: PackedStringArray = ["Clear Day", "Golden Hour", "Dusk", "Overcast", "Night"]
const SKY_EL := [47.9, 19.1, 7.0, 40.7] ## and its height
const SKY_AZ := [214.243539663462, 216.123046875, 216.03515625, 241.700288923794] ## sun azimuth in each panorama (world/build/sky.py)
## lod0: terrain detail distance. near: static tile detail distance. far: how far static tiles are drawn. dens: scatter and ground cover density.
const TIER := [
	{"lod0": 98.0, "near": {"road": 60.0, "cliff": 50.0, "struct": 40.0, "": 90.0}, "far": 4500.0, "shadow": 0.0, "wind": 0.0},
	{"lod0": 104.0, "near": {"road": 160.0, "cliff": 150.0, "": 180.0}, "far": 6000.0, "shadow": 55.0, "wind": 1.0},
	{"lod0": 104.0, "near": {"road": 230.0, "cliff": 290.0, "": 300.0}, "far": 6000.0, "shadow": 85.0, "wind": 1.0},
]
## Same fields as World.TOD (read by the game's effects); sel: channel of the baked light map.
var TOD: Array[Dictionary] = [
	{"sun": Color(1.0, 0.965, 0.90), "e": 0.92, "gain": 0.92, "amb": 0.62, "exp": 1.0, "fog": 0.00010, "fogc": Color(0.66, 0.77, 0.90), "fe": 1.0, "dark": false, "glint": 1.0, "deep": Color(0.03, 0.21, 0.32), "lamps": 0.0, "scatter": 0.03, "sel": Vector4(1, 0, 0, 0), "pano": 0},
	{"sun": Color(1.0, 0.82, 0.60), "e": 1.10, "gain": 0.80, "amb": 0.55, "exp": 1.0, "fog": 0.00016, "fogc": Color(0.84, 0.77, 0.68), "fe": 1.0, "dark": false, "glint": 1.0, "deep": Color(0.05, 0.19, 0.28), "lamps": 0.0, "scatter": 0.12, "sel": Vector4(0, 1, 0, 0), "pano": 1},
	{"sun": Color(1.0, 0.62, 0.36), "e": 0.95, "gain": 0.34, "amb": 0.60, "exp": 1.0, "fog": 0.00020, "fogc": Color(0.72, 0.58, 0.52), "fe": 0.9, "dark": true, "glint": 1.2, "deep": Color(0.06, 0.14, 0.22), "lamps": 0.55, "scatter": 0.2, "sel": Vector4(0, 0, 1, 0), "pano": 2},
	{"sun": Color(0.95, 0.97, 1.0), "e": 0.22, "gain": 0.55, "amb": 0.88, "exp": 1.0, "fog": 0.00034, "fogc": Color(0.70, 0.74, 0.78), "fe": 1.0, "dark": false, "glint": 0.4, "deep": Color(0.10, 0.23, 0.28), "lamps": 0.0, "scatter": 0.0, "sel": Vector4(0.3, 0, 0, 0.7), "pano": 3},
	{"sun": Color(0.62, 0.74, 1.0), "e": 0.24, "gain": 0.0, "amb": 0.34, "exp": 1.0, "fog": 0.00022, "fogc": Color(0.085, 0.085, 0.115), "fe": 1.0, "dark": true, "glint": 0.8, "deep": Color(0.012, 0.03, 0.06), "lamps": 1.0, "scatter": 0.0, "sel": Vector4(1, 0, 0, 0), "pano": -1},
]

var world_id := ""
var track_length := 0.0
var centerline := Curve3D.new()
var sun: DirectionalLight3D
var env: Environment
var is_built := false
## Set to a node to keep solid props around it; default: the vehicle, else the camera.
var focus: Node3D

var _d: Dictionary
var _p: PackedVector3Array
var _t: PackedVector3Array
var _hw: PackedFloat32Array
var _bank: PackedFloat32Array
var _ds := 2.0
var _n := 0
var _tier := 1
var _ultra := false ## High with detailed trees, ground plants and real shadows further out
const ULTRA := 1.35

## How far each level of a kind is drawn. Ultra moves the changes between them out; what ends at the horizon stays.
func _ranges(k: Dictionary) -> Array:
	var r: Array = k.ranges[_tier]
	if not _ultra: return r
	var out := []
	for i in r.size(): out.append(float(r[i]) * ULTRA if i < r.size() - 1 or float(r[i]) < 150.0 else r[i])
	return out
var _tod := 0
var _height: PackedFloat32Array ## 0..1, metres = h0 + 655.35 * v
var _h0 := 0.0
var _hmin := 0.0
var _hmax := 0.0
var _mats: Dictionary = {}
var _lit: Array[ShaderMaterial] = []
var _sky_mat: ShaderMaterial
var _patches: Array[MultiMeshInstance3D] = []
var _hole_boxes: Array[Rect2] = []
var _tubes: Array = []
var _big: Array[Dictionary] = []
var _layers: Array[Dictionary] = []
var layer_budget := 800 ## microseconds per frame for refreshing scatter layers
var _covers: Array[Dictionary] = []
var _kcells: Array[Dictionary] = []
var _kshapes: Array = []
var _solid: Dictionary = {}
var _solid_at := Vector2i(-99, -99)
var _water: Array[Dictionary] = []
var _stream_cells := {}
var _ext: Array[Node3D] = [] ## world extensions: nodes with setup, apply_tod, apply_quality, update, focus_at (worlds/README.md)
var _last_pos := Vector3(1e9, 0, 0)
var _tile_pos := Vector3(1e9, 0, 0)
var _turn := 0
var _dusty := false ## info.dust: the world's shaders draw their own low dust layer (shaders/ow_common.gdshaderinc, DUST)
var _dust := Vector4.ZERO
var _links: Array[Link] = [] ## tunnels to other worlds, in the order of exits()
var _exits: Array[Dictionary] = []
var _deep := 0.0 ## 1 = the camera is so far down a link tunnel that no daylight reaches it
var _rays: MeshInstance3D ## soft shafts of light towards a low sun, High only
# road network, 2 m samples of all edges in one row
var _rp: PackedVector3Array
var _rb: PackedFloat32Array
var _re: PackedInt32Array
var _rgrid: Dictionary = {}
var _edges: Array = []
var _estart: PackedInt32Array

# ---------------------------------------------------------------- interface

func is_open() -> bool: return true
func time_names() -> PackedStringArray: return TIMES
func is_dark() -> bool: return TOD[_tod].dark
func spawn_transform() -> Transform3D: return respawn_transform(_d.route.spawn)

## Main route, distance s: just above the surface, facing the driving direction.
func respawn_transform(s: float) -> Transform3D:
	var f := fposmod(s, track_length) / _ds
	var i := int(f) % _n
	var j := (i + 1) % _n
	var u := f - floorf(f)
	return _pose(_p[i].lerp(_p[j], u), _t[i].lerp(_t[j], u), lerpf(_bank[i], _bank[j], u))

func _pose(at: Vector3, dir: Vector3, bank: float) -> Transform3D:
	var fw := dir.normalized()
	var r := Vector3(-fw.z, 0, fw.x).normalized()
	r = (r - Vector3.UP * bank).normalized()
	var up := r.cross(fw).normalized()
	r = fw.cross(up).normalized()
	return Transform3D(Basis(r, up, -fw), at + up * 0.05)

## {s, lateral, width} on the main route. Pass the previous s as hint.
func track_position(p: Vector3, hint: float = -1.0) -> Dictionary:
	var best := -1
	var bd := 1e18
	if hint >= 0.0:
		var c := int(hint / _ds)
		for k in range(-8, 13):
			var i := posmod(c + k, _n)
			var d := (_p[i].x - p.x) * (_p[i].x - p.x) + (_p[i].z - p.z) * (_p[i].z - p.z)
			if d < bd: bd = d; best = i
		if bd > 900.0: best = -1
	if best < 0:
		bd = 1e18
		for i in range(0, _n, 6):
			var d := (_p[i].x - p.x) * (_p[i].x - p.x) + (_p[i].z - p.z) * (_p[i].z - p.z)
			if d < bd: bd = d; best = i
		var c := best
		for k in range(-6, 7):
			var i := posmod(c + k, _n)
			var d := (_p[i].x - p.x) * (_p[i].x - p.x) + (_p[i].z - p.z) * (_p[i].z - p.z)
			if d < bd: bd = d; best = i
	var t := _t[best]
	var l := sqrt(t.x * t.x + t.z * t.z)
	var dx := p.x - _p[best].x
	var dz := p.z - _p[best].z
	var along := (dx * t.x + dz * t.z) / l
	return {"s": fposmod(best * _ds + clampf(along, -_ds, _ds), track_length), "lateral": (-dx * t.z + dz * t.x) / l, "width": _hw[best] * 2.0}

func minimap_points() -> PackedVector2Array:
	var o := PackedVector2Array()
	for i in range(0, _n, 6): o.append(Vector2(_p[i].x, _p[i].z))
	return o

## Every road as x, z points about 12 m apart.
func map_lines() -> Array[PackedVector2Array]:
	var o: Array[PackedVector2Array] = []
	for e: Dictionary in _edges:
		var l := PackedVector2Array()
		var q: PackedVector3Array = e.p
		for i in range(0, q.size(), 6): l.append(Vector2(q[i].x, q[i].z))
		l.append(Vector2(q[-1].x, q[-1].z))
		o.append(l)
	return o

func map_bounds() -> Rect2: return Rect2(-HALF, -HALF, HALF * 2.0, HALF * 2.0)

func places() -> Array[Dictionary]:
	var o: Array[Dictionary] = []
	for q: Dictionary in _d.places:
		var at := Vector3(q.pos[0], q.pos[1], q.pos[2])
		var dir := Vector3(q.dir[0], 0, q.dir[1])
		# lie on the ground: slope along and across
		var r := Vector3(-dir.z, 0, dir.x)
		var near := nearest_road(at)
		if near.dist < near.width * 0.5: 
			var x := _on_road(near, at, dir)
			if q.has("view"): x.basis = Basis(x.basis.y, (-x.basis.z).signed_angle_to(Vector3(q.view[0], 0, q.view[1]), x.basis.y)) * x.basis # a stop that looks away from the road
			o.append({"name": q.name, "transform": x.orthonormalized()}); continue
		var a := terrain_height(at + dir * 1.5) - terrain_height(at - dir * 1.5)
		var b := terrain_height(at - r) - terrain_height(at + r)
		at.y = terrain_height(at)
		o.append({"name": q.name, "transform": _pose(at + Vector3.UP * 0.05, dir + Vector3.UP * a / 3.0, b / 2.0)})
	return o

# ---------------------------------------------------------------- exits to other worlds

## Roads out of this world, one entry each, the same every call. Everything is in world space, on the centre line, -Z along the drive.
## id: name of the exit in this world. to, to_exit: world and exit it leads to. name: that world's name for the player.
## available: false when that world is not in this build; a barrier then closes the tunnel, and nothing else needs to be done.
## approach: Vector3 on the road where loading may start, approach_distance: the value of exit_distance() there.
## portal: tunnel mouth. dark: exit_distance() from which on the outside cannot be seen any more.
## leave: the swap line, facing out of this world. arrive: the same place, facing into it. end: exit_distance() at the closed end, negative.
func exits() -> Array[Dictionary]: return _exits

## One entry of exits(), or {} when there is none of that name (then use spawn_transform()).
func exit_by_id(id: String) -> Dictionary:
	for e in _exits: if e.id == id: return e
	return {}

## Metres left to the swap line of the nearest exit: straight to the mouth plus the way inside; negative beyond the line. INF without exits.
## Cheap enough for every tick: no allocation, one short search inside a tunnel.
func exit_distance(p: Vector3) -> float:
	var i := nearest_exit(p)
	if i < 0: return INF
	return Link.SWAP - _links[i].where(p).x if _links[i].holds(p) else p.distance_to(_links[i].position) + Link.SWAP

## Index into exits() of the exit whose tunnel p is in, else of the one with the nearest mouth. -1 without exits.
func nearest_exit(p: Vector3) -> int:
	var best := -1; var bd := 1e18
	for i in _links.size():
		if _links[i].holds(p): return i
		var d := p.distance_squared_to(_links[i].position)
		if d < bd: bd = d; best = i
	return best

## Where something at t in the tunnel of exit `from` (old world) belongs in the tunnel of exit `into` (new world).
## Turn velocities with the same change: carry(from, into, Transform3D.IDENTITY).basis * v.
static func carry(from: Dictionary, into: Dictionary, t: Transform3D) -> Transform3D:
	return (into.arrive as Transform3D) * (from.leave as Transform3D).affine_inverse() * t

func _in_link(p: Vector3) -> Link:
	for l in _links: if l.holds(p): return l
	return null

## The tunnels are built here and not baked: they are the same in every world, only their place and the names on the signs come from the data.
func _build_links() -> void:
	for l: Dictionary in _d.get("links", []):
		var to := WorldRegistry.find(l.to)
		var ok := not to.is_empty() and WorldRegistry.available().has(to)
		var n := Link.new()
		n.name = "Exit_" + str(l.id)
		add_child(n)
		if not _mats.has("link_sign"): _param(_mat("link_sign", "prop")); _mats.link_sign.set_shader_parameter("instanced", 0.0)
		n.setup(l, "%s/%s" % [world_id, l.id] > "%s/%s" % [l.to, l.to_exit], ok, str(to.get("name", "Road closed")), _mats.link_sign)
		_links.append(n)
		var ed: Dictionary = _edges[int(l.edge)]
		var q: PackedVector3Array = ed.p
		var a := q[int(ed.cut0 / 2.0) + 1] # as soon as the car has turned into the exit road
		var leave := n.pose(Link.SWAP)
		_exits.append({"id": str(l.id), "name": str(to.get("name", "")), "to": str(l.to), "to_exit": str(l.to_exit), "available": ok, "edge": int(l.edge),
			"approach": a, "approach_distance": a.distance_to(n.position) + Link.SWAP, "portal": n.transform, "dark": Link.SWAP - 270.0,
			"leave": leave, "arrive": Transform3D(leave.basis.rotated(Vector3.UP, PI), leave.origin), "end": Link.SWAP - Link.LENGTH})

## Far inside, the sun and sky of this world no longer reach the car: it looks the same on both sides of the swap line.
func _dim(c: Vector3) -> void:
	var k := 0.0
	var inside := false
	for l in _links:
		if l.holds(c): k = smoothstep(280.0, 380.0, l.where(c).x); inside = true
		l.visible = inside or l.position.distance_squared_to(c) < 810000.0
	if absf(k - _deep) < 0.004 and (k == _deep or (k > 0.0 and k < 1.0)): return
	_deep = k
	_apply_dim()

func _apply_dim() -> void:
	var c := TOD[_tod]
	sun.light_energy = _sun_e * (1.0 - _deep)
	env.ambient_light_color = _amb_c.lerp(Color(0.80, 0.69, 0.50), _deep)
	env.ambient_light_energy = lerpf(_amb_e, 0.85, _deep)
	env.ambient_light_sky_contribution = _amb_s * (1.0 - _deep)
	env.background_energy_multiplier = 1.0 - _deep
	env.tonemap_exposure = lerpf(c.exp, 1.0, _deep)
var _sun_e := 1.0
var _amb_c := Color.WHITE
var _amb_e := 1.0
var _amb_s := 1.0

## Closest road of the whole network: {pos, dir, width, dist, edge, s, bank}. pos is on the centre line. Empty only without roads.
func nearest_road(p: Vector3) -> Dictionary:
	var ln := _in_link(p)
	if ln != null:
		var m := clampf(ln.where(p).x, 0.0, Link.LENGTH); var x := ln.pose(m)
		return {"pos": x.origin, "dir": -x.basis.z, "width": Link.HALF_ROAD * 2.0, "dist": Vector2(p.x - x.origin.x, p.z - x.origin.z).length(), "edge": int(ln.link.edge), "s": float(_edges[int(ln.link.edge)].L) + m, "bank": 0.0}
	var ci := int(floorf((p.x + HALF) / 64.0)); var cj := int(floorf((p.z + HALF) / 64.0))
	var bd := 1e18; var best := -1
	for ring in 48:
		if best >= 0 and bd < (ring - 1) * (ring - 1) * 4096.0: break
		for j in range(cj - ring, cj + ring + 1):
			var edge_row := j == cj - ring or j == cj + ring
			for i in range(ci - ring, ci + ring + 1, 1 if edge_row or ring == 0 else 2 * ring):
				var l: Variant = _rgrid.get(j * 64 + i if i >= 0 and i < 64 and j >= 0 else -1)
				if l == null: continue
				for k: int in l as PackedInt32Array:
					var q := _rp[k]
					var d := (q.x - p.x) * (q.x - p.x) + (q.z - p.z) * (q.z - p.z) + minf(absf(q.y - p.y), 30.0) * 0.5
					if d < bd: bd = d; best = k
	if best < 0: return {}
	var e := _re[best]
	var s0 := _estart[e]; var s1 := _estart[e + 1] - 1
	var bi := best; bd = 1e18
	for k in range(maxi(s0, best - 3), mini(s1, best + 3) + 1):
		var d := (_rp[k].x - p.x) * (_rp[k].x - p.x) + (_rp[k].z - p.z) * (_rp[k].z - p.z)
		if d < bd: bd = d; bi = k
	var a := _rp[maxi(bi - 1, s0)]; var b := _rp[mini(bi + 1, s1)]
	var dir := (b - a).normalized()
	var fl := Vector2(dir.x, dir.z).normalized()
	var along := clampf((p.x - _rp[bi].x) * fl.x + (p.z - _rp[bi].z) * fl.y, -1.0 if bi > s0 else 0.0, 1.0 if bi < s1 else 0.0)
	var c := _rp[bi].lerp(_rp[clampi(bi + (1 if along > 0.0 else -1), s0, s1)], absf(along) / 2.0)
	var ed: Dictionary = _edges[e]
	return {"pos": c, "dir": dir, "width": float(ed.hw) * 2.0, "dist": Vector2(p.x - c.x, p.z - c.z).length(), "edge": e, "s": (bi - s0) * float(ed.L) / (s1 - s0) + along, "bank": _rb[bi]}

## Safe reset pose on the closest road, in the right-hand lane for the direction the car was facing.
func road_transform(p: Vector3, facing: Vector3) -> Transform3D:
	var ln := _in_link(p)
	if ln != null:
		var x := ln.pose(clampf(ln.where(p).x, 2.0, Link.LENGTH - 12.0))
		var d := -x.basis.z if -x.basis.z.dot(facing) >= 0.0 else x.basis.z
		return _pose(x.origin + Vector3(-d.z, 0, d.x) * Link.HALF_ROAD * 0.5, d, 0.0)
	var r := nearest_road(p)
	if r.is_empty(): return Transform3D(Basis.IDENTITY, Vector3(p.x, terrain_height(p) + 0.2, p.z))
	var ed: Dictionary = _edges[r.edge]
	# keep clear of dead ends
	var s0 := _estart[r.edge]; var m := _estart[r.edge + 1] - s0
	var s := clampf(r.s, 8.0, float(ed.L) - 8.0) / float(ed.L) * (m - 1)
	var i := s0 + clampi(int(s), 0, m - 2)
	r.pos = _rp[i].lerp(_rp[i + 1], s - floorf(s)); r.bank = _rb[i]; r.dir = (_rp[i + 1] - _rp[i]).normalized()
	var dir: Vector3 = r.dir if r.dir.dot(facing) >= 0.0 else -r.dir
	var side := Vector3(-dir.z, 0, dir.x).normalized()
	return _on_road(r, r.pos + side * float(ed.hw) / (2.0 * float(ed.lanes)), dir)

func _on_road(r: Dictionary, at: Vector3, dir: Vector3) -> Transform3D:
	var d: Vector3 = r.dir
	var right := Vector3(-d.z, 0, d.x).normalized()
	var lat := (at - (r.pos as Vector3)).dot(right)
	var sg := 1.0 if d.dot(dir) >= 0.0 else -1.0
	return _pose(Vector3(at.x, r.pos.y - lat * r.bank + (at - (r.pos as Vector3)).dot(Vector3(d.x, 0, d.z)) * d.y, at.z), d * sg, r.bank * sg)

func set_time_of_day(i: int) -> void:
	_tod = clampi(i, 0, TIMES.size() - 1)
	if is_built: _apply_tod()

func set_quality(tier: int) -> void:
	var st := get_tree().root.get_node_or_null("Settings") if is_inside_tree() else null
	_ultra = tier > 2 or (tier == 2 and st != null and st.ultra)
	_tier = clampi(tier, 0, 2)
	if is_built: _apply_quality()

## Off the map, under the ground or in deep water: the game should call road_transform (or respawn_transform).
func is_out_of_world(p: Vector3) -> bool:
	if in_tunnel(p): return false # an exit tunnel may leave the map
	if absf(p.x) > HALF - 30.0 or absf(p.z) > HALF - 30.0: return true
	var h := terrain_height(p)
	for w in _water:
		if p.y < w.level - 0.55 and h < w.level - 0.9 and (w.poly.is_empty() or Geometry2D.is_point_in_polygon(Vector2(p.x, p.z), w.poly)): return true
	return p.y < h - 4.0

## Height of the water surface at p, or -INF where there is none. Lakes, the sea and streams (which fall towards the lake).
func water_height(p: Vector3) -> float:
	var best := -INF
	for w in _water:
		if w.level > -800.0 and w.level > best and terrain_height(p) < w.level and (w.poly.is_empty() or Geometry2D.is_point_in_polygon(Vector2(p.x, p.z), w.poly)): best = w.level
	for q: Array in _stream_cells.get(Vector2i(floori(p.x / 32.0), floori(p.z / 32.0)), []):
		var a: Vector3 = q[0]; var b: Vector3 = q[1]
		var d := Vector2(b.x - a.x, b.z - a.z)
		var t := clampf((Vector2(p.x - a.x, p.z - a.z)).dot(d) / maxf(d.length_squared(), 0.01), 0.0, 1.0)
		if Vector2(p.x - a.x - d.x * t, p.z - a.z - d.y * t).length() < lerpf(q[2], q[3], t): best = maxf(best, lerpf(a.y, b.y, t))
	return best

## Metres of water above p, for example a wheel's contact point. 0 on dry ground and on bridges.
func water_depth(p: Vector3) -> float: return maxf(water_height(p) - p.y, 0.0)

## Exact height of the visible ground, which is also the collision surface. Roads lie 0.1 m above it, bridges far above.
func terrain_height(p: Vector3) -> float:
	var fx := clampf((p.x + HALF) / CELL, 0.0, 1022.999)
	var fz := clampf((p.z + HALF) / CELL, 0.0, 1022.999)
	var i := int(fx); var j := int(fz)
	var u := fx - i; var v := fz - j
	var k := j * 1024 + i
	var b := _height[k + 1]; var c := _height[k + 1024]
	var h: float
	if u + v < 1.0:
		var a := _height[k]
		h = a + (b - a) * u + (c - a) * v
	else:
		var d := _height[k + 1025]
		h = d + (c - d) * (1.0 - u) + (b - d) * (1.0 - v)
	return _h0 + h * 655.35

func in_tunnel(p: Vector3) -> bool:
	if _in_link(p) != null: return true
	for t: Dictionary in _tubes:
		var q := Vector2(p.x - t.o[0], p.z - t.o[2])
		var al: float = q.x * t.u[0] + q.y * t.u[1]; var y: float = p.y - t.o[1] - t.g * al
		if absf(al) < t.hl and absf(-q.x * t.u[1] + q.y * t.u[0]) < t.hw + 1.0 and y > -1.5 and y < t.h: return true
	return false

# ---------------------------------------------------------------- build

func build() -> void:
	if is_built: return
	await _step(0.02)
	var path := "res://worlds/%s/world.res" % world_id
	if is_inside_tree():
		ResourceLoader.load_threaded_request(path)
		while ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS: await get_tree().process_frame
		_d = (ResourceLoader.load_threaded_get(path) as OpenWorldData).d
	else: _d = (load(path) as OpenWorldData).d
	for k: String in _d.info.tod:
		var over: Dictionary = _d.info.tod[k]
		for f: String in over: TOD[int(k)][f] = Color(over[f][0], over[f][1], over[f][2]) if over[f] is Array and over[f].size() == 3 else over[f]
	_dusty = bool(_d.info.get("dust", false))
	_index_roads()
	await _step(0.2)
	_make_env()
	_make_materials()
	_build_height()
	await _step(0.4)
	_build_ground_collision()
	await _step(0.55)
	_build_road_collision()
	await _step(0.7)
	_build_terrain()
	_build_tiles()
	await _step(0.85)
	_build_kinds()
	_build_covers()
	_build_water()
	_build_links()
	if _dusty: _build_rays()
	for e: Dictionary in _d.get("ext", []):
		var n: Node3D = (load(e.script) as GDScript).new()
		add_child(n)
		await n.setup(self, e.data)
		_ext.append(n)
	_d.erase("height"); _d.erase("surface"); _d.erase("soups"); _d.erase("strips"); _d.erase("tiles")
	is_built = true
	_apply_tod()
	_apply_quality()
	await _step(1.0)
	built.emit()

func _step(p: float) -> void:
	progress.emit(p)
	if is_inside_tree(): await get_tree().process_frame

func _index_roads() -> void:
	var r: Dictionary = _d.route
	_p = r.p; _t = r.t; _hw = r.hw; _bank = r.bank; _ds = r.ds; track_length = r.L; _n = _p.size()
	for i in range(0, _n, 3): centerline.add_point(_p[i], -_t[i] * _ds, _t[i] * _ds)
	centerline.add_point(_p[0], -_t[0] * _ds, _t[0] * _ds)
	_edges = _d.edges; _tubes = _d.tubes
	for i in _edges.size():
		var e: Dictionary = _edges[i]
		_estart.append(_rp.size())
		_rp.append_array(e.p); _rb.append_array(e.bank)
		for k in e.p.size(): _re.append(i)
		for k in range(0, e.p.size(), 3):
			var q: Vector3 = e.p[k]
			var c := int((q.z + HALF) / 64.0) * 64 + int((q.x + HALF) / 64.0)
			if not _rgrid.has(c): _rgrid[c] = PackedInt32Array()
			var l: PackedInt32Array = _rgrid[c]
			l.append(_estart[i] + k); _rgrid[c] = l
	_estart.append(_rp.size())

func _level(i: int) -> Image:
	var im := Image.new()
	im.load_png_from_buffer(_d.height[i])
	im.convert(Image.FORMAT_RG8)
	im = Image.create_from_data(im.get_width(), im.get_height(), false, Image.FORMAT_R16, im.get_data())
	im.convert(Image.FORMAT_RF)
	return im

func _build_height() -> void:
	_h0 = _d.h0
	var im := _level(0)
	var bytes := im.get_data()
	_height = bytes.to_float32_array()
	var lo := 1e9; var hi := -1e9
	for i in range(0, _height.size(), 37): lo = minf(lo, _height[i]); hi = maxf(hi, _height[i])
	_hmin = _h0 + lo * 655.35 - 8.0; _hmax = _h0 + hi * 655.35 + 8.0
	for i in range(1, 6): bytes.append_array(_level(i).get_data())
	# mips 6..10 are never read, but the texture must be complete
	for i in range(6, 11): bytes.append_array(PackedFloat32Array(range((1024 >> i) * (1024 >> i)).map(func(_x: int) -> float: return 0.0)).to_byte_array())
	var ht := ImageTexture.create_from_image(Image.create_from_data(1024, 1024, true, Image.FORMAT_RF, bytes))
	im.bump_map_to_normal_map(655.35 / CELL)
	im.convert(Image.FORMAT_RGB8)
	im.generate_mipmaps()
	var nt := ImageTexture.create_from_image(im)
	for k: String in ["terrain", "terrain_hole", "cover"]:
		if _mats.has(k): _mats[k].set_shader_parameter("height_tex", ht)
	for m in _lit: m.set_shader_parameter("height_tex", ht)
	for k: String in ["terrain", "terrain_hole"]: _mats[k].set_shader_parameter("norm_tex", nt)
	for m in _lit: m.set_shader_parameter("h0", _h0)

func _body(surface: int) -> StaticBody3D:
	var b := StaticBody3D.new()
	b.collision_layer = 1
	b.collision_mask = 0
	b.set_meta("surface", 2 if surface == 6 else surface) # 6 = the bed of a ford: gravel under water
	if surface == 6: b.set_meta("water", true)
	b.name = ["Asphalt", "Kerb", "Gravel", "Grass", "Sand", "Barrier", "Ford"][surface]
	var pm := PhysicsMaterial.new()
	pm.friction = 0.25 if surface == 5 else 0.8
	b.physics_material_override = pm
	return b

func _shape(b: StaticBody3D, s: Shape3D, x := Transform3D.IDENTITY) -> void:
	var o := b.create_shape_owner(b)
	b.shape_owner_add_shape(o, s)
	b.shape_owner_set_transform(o, x)

## The visible level-0 triangles as height fields, 192 m each, one body per surface type. Where types meet they overlap by one quad.
func _build_ground_collision() -> void:
	var pad := PackedFloat32Array()
	for j in 1025:
		var r := mini(j, 1023) * 1024
		pad.append_array(_height.slice(r, r + 1024)); pad.append(_height[r + 1023])
	var im := Image.create_from_data(1025, 1025, false, Image.FORMAT_RF, pad.to_byte_array())
	var si := Image.new(); si.load_png_from_buffer(_d.surface); si.convert(Image.FORMAT_L8)
	var surf := si.get_data()
	var holes := {}
	var hl: PackedInt32Array = _d.hole
	for i in range(0, hl.size(), 2): holes[hl[i] * 1025 + hl[i + 1]] = true
	var bodies := {}
	for cj in 16:
		for ci in 16:
			var lst: Array = _d.surf_list[cj * 16 + ci]
			var base := HeightMapShape3D.new()
			base.map_width = 65; base.map_depth = 65
			base.update_map_data_from_image(im.get_region(Rect2i(ci * 64, cj * 64, 65, 65)), _h0, _h0 + 655.35)
			var x := Transform3D(Basis.from_scale(Vector3(CELL, 1, CELL)), Vector3((ci * 64 + 32) * CELL - HALF, 0, (cj * 64 + 32) * CELL - HALF))
			for sf: int in lst:
				var sh := base
				if lst.size() > 1 or not holes.is_empty():
					var a := base.map_data
					var hit := false
					for j in 65:
						var row := mini(cj * 64 + j, 1023) * 1024
						for i in 65:
							var k := row + mini(ci * 64 + i, 1023)
							if (surf[k] >> sf) & 1 == 0: a[j * 65 + i] = NAN; hit = true
					for q: int in holes:
						var j := q / 1025 - cj * 64; var i := q % 1025 - ci * 64
						if j >= 0 and i >= 0 and j < 65 and i < 65: a[j * 65 + i] = NAN; hit = true
					if hit:
						sh = HeightMapShape3D.new(); sh.map_width = 65; sh.map_depth = 65; sh.map_data = a
				if not bodies.has(sf): bodies[sf] = _body(sf); bodies[sf].name = "Ground%d" % sf
				_shape(bodies[sf], sh, x)
	for b: int in bodies: add_child(bodies[b])

func _build_road_collision() -> void:
	var faces := {} # surface -> 512 m cell -> triangles
	var put := func(sf: int, f: PackedVector3Array) -> void:
		var c := int((f[0].x + HALF) / 512.0) * 16 + int((f[0].z + HALF) / 512.0)
		if not faces.has(sf): faces[sf] = {}
		if not faces[sf].has(c): faces[sf][c] = [f]
		else: faces[sf][c].append(f)
	for e: Dictionary in _d.soups: put.call(int(e.surface), e.f)
	for e: Dictionary in _d.strips:
		var v: PackedVector3Array = e.v
		var c := int(e.c)
		var by := {}
		for q in c - 1:
			var f := PackedVector3Array()
			var rows := v.size() / c
			f.resize((rows - 1) * 6)
			var o := 0
			for r in rows - 1:
				var a := r * c + q
				var A := v[a]; var B := v[a + c]; var C := v[a + c + 1]; var D := v[a + 1]
				f[o] = A; f[o + 1] = B; f[o + 2] = C; f[o + 3] = A; f[o + 4] = C; f[o + 5] = D
				o += 6
			var sf := int(e.s[q])
			if not by.has(sf): by[sf] = f
			else: by[sf].append_array(f)
		for sf: int in by: put.call(sf, by[sf])
	for sf: int in faces:
		var b := _body(sf)
		b.name = "Road%d" % sf
		for c: int in faces[sf]:
			var all := PackedVector3Array()
			for f: PackedVector3Array in faces[sf][c]: all.append_array(f)
			var sh := ConcavePolygonShape3D.new()
			sh.backface_collision = sf == 5
			sh.set_faces(all)
			_shape(b, sh)
		add_child(b)

# ---------------------------------------------------------------- materials

func _tex(n: String) -> Texture: return load(n if n.begins_with("res://") else TEX + n + ".png")

func _mat(n: String, shader: String, tex := {}) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(SH + shader + ("_dust" if _dusty and ResourceLoader.exists(SH + shader + "_dust.gdshader") else "") + ".gdshader")
	for k: String in tex: m.set_shader_parameter(k, _tex(tex[k]))
	_mats[n] = m
	_lit.append(m)
	return m

## Shader of a surface: the world's own (info.shaders) or the common one. tier -1: without tier suffix.
func _sh(k: String, tier: int) -> String:
	var own: Dictionary = _d.info.get("shaders", {})
	var n: String = own.get("terrain", "terrain") + "_hole" if k == "terrain_hole" else own.get(k, k)
	return n if tier < 0 else "%s_%d" % [n, tier]

func _own(n: String) -> Texture2D:
	var q := "res://worlds/%s/%s.png" % [world_id, n]
	return load(q) if ResourceLoader.exists(q) else null

func _make_materials() -> void:
	var inf: Dictionary = _d.info
	var g := {"ground": "ground", "ground_n": "ground_n", "noise_tex": "noise"}
	for k: String in ["terrain", "terrain_hole", "cliff"]: _mat(k, _sh(k, _tier), g)
	_mat("road", _sh("road", _tier), {"ground": "ground", "ground_n": "ground_n", "noise_tex": "noise", "asphalt": "asphalt", "asphalt_n": "asphalt_n"})
	_mat("struct", _sh("struct", -1), {"ground": "ground", "noise_tex": "noise"})
	if _d.info.has("boards"): _mats.struct.set_shader_parameter("board_tex", load(_d.info.boards)) # lettering of the race track's boards
	if _d.tiles.has("fence"): _mat("fence", "fence", {})
	var st := PackedVector3Array()
	for i in 6: st.append(Vector3(inf.strata[i][0], inf.strata[i][1], inf.strata[i][2]) if inf.strata.size() == 6 else Vector3(0.5, 0.48, 0.45) * (0.8 + 0.08 * i))
	var a := PackedVector4Array(); var b := PackedVector4Array()
	for c: Dictionary in _d.classes:
		a.append(Vector4(c.centre, c.edge, c.lanes, c.look))
		b.append(Vector4(c.walk, 1.0 if c.walk > 0.0 else 0.0, inf.get("asphalt", 1.0), 0.0 if c.walk > 0.0 else 1.0))
	while a.size() < 8: a.append(Vector4(0, 0, 1, 0)); b.append(Vector4(0, 0, 1, 0))
	var ta := PackedVector4Array(); var tb := PackedVector4Array()
	for t: Dictionary in _tubes: ta.append(Vector4(t.o[0], t.o[2], t.u[0], t.u[1])); tb.append(Vector4(t.hl + 0.5, t.hw + 0.35, t.o[1], t.g))
	while ta.size() < 8: ta.append(Vector4.ZERO); tb.append(Vector4.ZERO)
	var par := {"macro_tex": _own("macro"), "control_tex": _own("control"), "light_map": _own("light"), "pool_map": _own("pools"), "strata_col": st, "strata_h": inf.get("strata_h", 4.6),
		"tint_rock": _v3(inf.tint_rock), "base_layers": Vector2(inf.base_layers[0], inf.base_layers[1]), "layers": _v3(inf.layers), "cls_a": a, "cls_b": b, "tube_a": ta, "tube_b": tb, "tubes": _tubes.size()}
	if inf.has("wet"): par.wet = float(inf.wet)
	for k: String in ["verge_col", "dirt_col", "white_col", "yellow_col"]: if inf.has(k): par[k] = _v3(inf[k])
	_d.par = par
	for m in _lit: _param(m)

func _v3(a: Array) -> Vector3: return Vector3(a[0], a[1], a[2])
func _param(m: ShaderMaterial) -> void:
	for k: String in _d.par: if _d.par[k] != null: m.set_shader_parameter(k, _d.par[k])

func _inst(mesh: Mesh, mat: Material, pos := Vector3.ZERO, shadow := false) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = mat
	m.position = pos
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	m.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(m)
	return m

# ---------------------------------------------------------------- terrain: quadtree of one shared patch

func _build_terrain() -> void:
	var v := PackedVector3Array(); var nn := PackedVector3Array(); var ix := PackedInt32Array()
	for j in 9: for i in 9: v.append(Vector3(i, 0, j)); nn.append(Vector3.UP)
	for j in 8: for i in 8:
		var a := j * 9 + i
		ix.append_array([a, a + 1, a + 9, a + 1, a + 10, a + 9]) # diagonal (i + 1, j) - (i, j + 1), as in Jolt's height field
	var arr := []; arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v; arr[Mesh.ARRAY_NORMAL] = nn; arr[Mesh.ARRAY_INDEX] = ix
	var mesh := ArrayMesh.new(); mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	for q in 9 if not _tubes.is_empty() else 8:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D; mm.use_custom_data = true; mm.mesh = mesh; mm.instance_count = 420; mm.visible_instance_count = 0
		var m := MultiMeshInstance3D.new()
		m.multimesh = mm; m.material_override = _mats.terrain_hole if q == 8 else _mats.terrain
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; m.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		add_child(m); _patches.append(m)
	for t: Dictionary in _tubes:
		var r: float = t.hl + 16.0
		_hole_boxes.append(Rect2(t.o[0] - r, t.o[2] - r, 2.0 * r, 2.0 * r))
	if _d.has("backdrop"):
		var b := _inst(_d.backdrop, _mat_plain("backdrop", {"noise_tex": "noise"}))
		b.extra_cull_margin = 1000.0
		if _dusty: _lit.append(_mats.backdrop)

func _mat_plain(shader: String, tex: Dictionary) -> ShaderMaterial:
	var m := ShaderMaterial.new(); m.shader = load(SH + _sh(shader, -1) + ".gdshader")
	for k: String in tex: m.set_shader_parameter(k, _tex(tex[k]))
	_mats[shader] = m
	return m

var _buf: Array[PackedFloat32Array] = []
var _cnt := PackedInt32Array()
var _box: Array[Rect2] = []
var _cl := Vector3.ZERO
var _l0 := 100.0

func _update_terrain(c: Vector3) -> void:
	_l0 = TIER[_tier].lod0
	_cl = Vector3(c.x, maxf(c.y - terrain_height(c) - 12.0, 0.0), c.z)
	if _buf.is_empty():
		for q in 9: _buf.append(PackedFloat32Array()); _buf[q].resize(420 * 16)
		_cnt.resize(9); _box.resize(9)
	_cnt.fill(0)
	for j in 4: for i in 4: _visit(i * 768.0 - HALF, j * 768.0 - HALF, 5)
	for q in _patches.size():
		var m := _patches[q]
		m.multimesh.visible_instance_count = _cnt[q]
		m.visible = _cnt[q] > 0
		if _cnt[q] > 0:
			m.multimesh.buffer = _buf[q]
			m.custom_aabb = AABB(Vector3(_box[q].position.x, _hmin, _box[q].position.y), Vector3(_box[q].size.x, _hmax - _hmin, _box[q].size.y))
	_mats.terrain.set_shader_parameter("cam_lod", _cl); _mats.terrain_hole.set_shader_parameter("cam_lod", _cl)

func _visit(x: float, z: float, k: int) -> void:
	var size := 24.0 * (1 << k)
	if k > 0:
		var dx := maxf(maxf(x - _cl.x, _cl.x - x - size), 0.0); var dz := maxf(maxf(z - _cl.z, _cl.z - z - size), 0.0)
		var r := _l0 * (1 << (k - 1))
		if dx * dx + dz * dz + _cl.y * _cl.y < r * r:
			var h := size * 0.5
			_visit(x, z, k - 1); _visit(x + h, z, k - 1); _visit(x, z + h, k - 1); _visit(x + h, z + h, k - 1)
			return
	var ax := x + size * 0.5 - _cl.x; var az := z + size * 0.5 - _cl.z
	var q := (4 if az > 0.0 else 0) + (2 if ax > 0.0 else 0) + (1 if absf(ax) > absf(az) else 0)
	var rc := Rect2(x, z, size, size)
	for b in _hole_boxes: if b.intersects(rc): q = 8; break
	var n := _cnt[q]
	if n >= 420: return
	_box[q] = rc if n == 0 else _box[q].merge(rc)
	_cnt[q] = n + 1
	var o := n * 16; var s := CELL * (1 << k)
	var b := _buf[q]
	b[o] = s; b[o + 3] = x; b[o + 5] = 1.0; b[o + 10] = s; b[o + 11] = z; b[o + 12] = k

# ---------------------------------------------------------------- static tiles

func _build_tiles() -> void:
	for mat: String in _d.tiles:
		var t: Dictionary = _d.tiles[mat]
		var m: ShaderMaterial = _mats.get(mat)
		if m == null: # "prop@res://texture.png"
			m = _mat(mat, "prop"); m.set_shader_parameter("instanced", 0.0); _param(m)
			if "@" in mat: m.set_shader_parameter("albedo_tex", load(mat.get_slice("@", 1)))
		var g := {}
		for e: Dictionary in t.far:
			var n := _inst(e.m, m, Vector3(e.pos[0], e.pos[1], e.pos[2])); n.visible = false
			g[int(e.j) * 8 + int(e.i)] = {"mat": mat, "x": int(e.i) * TILE * 3.0 - HALF, "z": int(e.j) * TILE * 3.0 - HALF, "far": n, "near": []}
		for e: Dictionary in t.near:
			var k := int(e.j) / 3 * 8 + int(e.i) / 3
			var n := _inst(e.m, m, Vector3(e.pos[0], e.pos[1], e.pos[2]), mat != "road" and mat != "fence"); n.visible = false
			if not g.has(k): g[k] = {"mat": mat, "x": int(e.i) / 3 * TILE * 3.0 - HALF, "z": int(e.j) / 3 * TILE * 3.0 - HALF, "far": null, "near": []}
			g[k].near.append(n)
		if mat == "road" and _d.info.get("join_roads", false): # towns: the 9 near tiles of a far tile in 3 strips, on Low and Medium
			for k: int in g:
				var row := {}
				for n: MeshInstance3D in g[k].near:
					var j := int((n.position.z - float(g[k].z)) / TILE)
					if not row.has(j): row[j] = []
					row[j].append(n)
				var strips: Array[MeshInstance3D] = []
				for j: int in row:
					var st := SurfaceTool.new(); var o := Vector3(g[k].x + TILE * 1.5, 0, g[k].z + (j + 0.5) * TILE)
					for n: MeshInstance3D in row[j]: st.append_from(n.mesh, 0, Transform3D(Basis.IDENTITY, n.position - o))
					strips.append(_inst(st.commit(), m, o, false)); strips[-1].visible = false
				g[k].strips = strips
		# four far tiles joined into one mesh for the distance
		var big := {}
		for k: int in g:
			var b := (k / 8 / 2) * 4 + (k % 8) / 2
			if not big.has(b): big[b] = {"node": null, "tiles": []}
			big[b].tiles.append(g[k])
		for b: int in big:
			var o := Vector3((b % 4 + 0.5) * TILE * 6.0 - HALF, 0, (b / 4 + 0.5) * TILE * 6.0 - HALF)
			var st := SurfaceTool.new(); var any := 0
			for q: Dictionary in big[b].tiles:
				if q.far != null: st.append_from(q.far.mesh, 0, Transform3D(Basis.IDENTITY, q.far.position - o)); any += 1
			if any > 1: big[b].node = _inst(st.commit(), m, o); big[b].node.visible = false
			_big.append(big[b])

func _update_tiles(c: Vector3) -> void:
	var q: Dictionary = TIER[_tier]
	var street: float = 16.0 if _tier == 0 and _d.info.get("join_roads", false) else float(q.near.road) # flat streets can be coarse closer by
	for g in _big:
		var any_near := false
		for t: Dictionary in g.tiles:
			var dx := maxf(maxf(t.x - c.x, c.x - t.x - TILE * 3.0), 0.0); var dz := maxf(maxf(t.z - c.z, c.z - t.z - TILE * 3.0), 0.0)
			var d := sqrt(dx * dx + dz * dz)
			t.is_near = d < (street if t.mat == "road" else float(q.near.get(t.mat, q.near[""]))); t.is_far = d < q.far
			if t.is_near: any_near = true
		var whole: bool = g.node != null and not any_near
		if g.node != null: g.node.visible = whole
		for t: Dictionary in g.tiles:
			var joined: bool = _tier < 2 and t.has("strips")
			for n: MeshInstance3D in t.near: if n.visible != (t.is_near and not joined): n.visible = t.is_near and not joined
			if t.has("strips"): for n: MeshInstance3D in t.strips: n.visible = t.is_near and joined
			if t.far != null: t.far.visible = not t.is_near and t.is_far and not whole

# ---------------------------------------------------------------- instanced kinds

func _build_kinds() -> void:
	var quad := QuadMesh.new(); quad.size = Vector2.ONE; quad.center_offset = Vector3(0, 0.5, 0)
	for ki in _d.kinds.size():
		var k: Dictionary = _d.kinds[ki]
		var cells := {}
		var key: PackedInt32Array = k.cell
		var i := 0
		while i < key.size():
			var j := i
			while j < key.size() and key[j] == key[i]: j += 1
			cells[key[i]] = [i, j - i, null]
			i = j
		_kcells.append(cells)
		var sh := []
		for c: Array in k.collider:
			var at := Vector3(c[1][0], c[1][1], c[1][2])
			var s: Shape3D
			match c[0]:
				"box": s = BoxShape3D.new(); s.size = Vector3(c[2][0], c[2][1], c[2][2]) * 2.0
				"cyl": s = CylinderShape3D.new(); s.radius = c[2]; s.height = c[3]
				"sphere": s = SphereShape3D.new(); s.radius = c[2]
			sh.append([s, at])
		_kshapes.append(sh)
		if key.is_empty(): continue
		for l in k.lods.size():
			var src: Variant = k.lods[l]
			var mesh: Mesh
			var imp: bool = src is String and src == "impostor"
			if imp: mesh = quad
			else: mesh = load(src) if src is String else src
			var m: ShaderMaterial = null
			if k.mat != "keep" or imp:
				m = _mat("%s_%d" % [k.name, l], "impostor" if imp else k.mat)
				var tx: Variant = k.params.get("imp_tex", "imp") if imp else k.tex; var tn: Variant = k.params.get("imp_tex_n", "imp_n") if imp else k.tex_n
				if tx != null: m.set_shader_parameter("albedo_tex", _tex(tx))
				if tn != null: m.set_shader_parameter("normal_tex", _tex(tn))
				_kind_params(m, k.params)
			elif mesh.get_surface_count() == 1 and mesh.surface_get_material(0) is ShaderMaterial and (mesh.surface_get_material(0) as ShaderMaterial).shader.get_shader_uniform_list().any(func(u: Dictionary) -> bool: return u.name == "lod_hi"):
				m = mesh.surface_get_material(0).duplicate() # own copy per layer: it holds this layer's distance ring
				if _dusty: _dust_shader(m)
				_lit.append(m); _kind_params(m, k.params)
			else:
				for s in mesh.get_surface_count():
					var q := mesh.surface_get_material(s)
					if q is ShaderMaterial and not _lit.has(q): _lit.append(q); _param(q)
			var col: bool = k.colors or k.mat in ["prop", "keep"]
			var nodes: Array[MultiMeshInstance3D] = []
			for q in 4:
				var mm := MultiMesh.new()
				mm.transform_format = MultiMesh.TRANSFORM_3D; mm.use_colors = col; mm.use_custom_data = true; mm.mesh = mesh
				var n := MultiMeshInstance3D.new()
				n.multimesh = mm; n.material_override = m; n.visible = false
				n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if k.shadow and l == 0 and not imp else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				n.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
				add_child(n); nodes.append(n)
			_layers.append({"k": ki, "l": l, "nodes": nodes, "m": m, "at": Vector2(1e9, 1e9), "col": col, "stride": 20 if col else 16, "fine": not imp and _tris(mesh) >= 40, "tris": _tris(mesh)})

func _tris(m: Mesh) -> int:
	var n := 0
	for i in m.get_surface_count(): n += (m as ArrayMesh).surface_get_array_index_len(i) / 3 if m is ArrayMesh else 2
	return n

## Kit materials (mat "keep") get the version with the low dust or mist layer, when their kit has one.
func _dust_shader(m: ShaderMaterial) -> void:
	var p := m.shader.resource_path.replace(".gdshader", "_dust.gdshader")
	if ResourceLoader.exists(p): m.shader = load(p)

func _kind_params(m: ShaderMaterial, params: Dictionary) -> void:
	for p: String in params:
		var pv: Variant = params[p]
		m.set_shader_parameter(p, Vector4(pv[0], pv[1], pv[2], pv[3]) if pv is Array and pv.size() == 4 else _v3(pv) if pv is Array and pv.size() == 3 else (Vector2(pv[0], pv[1]) if pv is Array else pv))
	_param(m)

## Instance buffer of one cell, decoded on first use.
func _cell_buffer(ki: int, key: int, col: bool) -> PackedFloat32Array:
	var c: Array = _kcells[ki][key]
	if c[2] != null: return c[2]
	var k: Dictionary = _d.kinds[ki]
	var pos: PackedByteArray = k.pos; var rot: PackedByteArray = k.rot; var cl: PackedByteArray = k.col
	var st := 20 if col else 16
	var o := PackedFloat32Array(); o.resize(c[1] * st)
	for n: int in c[1]:
		var x := _kx(ki, c[0] + n)
		var i: int = c[0] + n; var b := n * st
		var B := x.basis; var t := x.origin
		o[b] = B.x.x; o[b + 1] = B.y.x; o[b + 2] = B.z.x; o[b + 3] = t.x
		o[b + 4] = B.x.y; o[b + 5] = B.y.y; o[b + 6] = B.z.y; o[b + 7] = t.y
		o[b + 8] = B.x.z; o[b + 9] = B.y.z; o[b + 10] = B.z.z; o[b + 11] = t.z
		b += 12
		if col:
			if cl.is_empty(): o[b] = 1.0; o[b + 1] = 1.0; o[b + 2] = 1.0
			else: o[b] = cl[i * 3] / 127.5; o[b + 1] = cl[i * 3 + 1] / 127.5; o[b + 2] = cl[i * 3 + 2] / 127.5
			o[b + 3] = 1.0; b += 4
		o[b] = rot[i * 5 + 4] / 255.0
	c[2] = o
	return o

func _kx(ki: int, i: int) -> Transform3D:
	var k: Dictionary = _d.kinds[ki]
	var pos: PackedByteArray = k.pos; var rot: PackedByteArray = k.rot
	var t := Vector3(pos.decode_u16(i * 6) / 65535.0 * 3072.0 - HALF, _h0 + pos.decode_u16(i * 6 + 4) * 0.01, pos.decode_u16(i * 6 + 2) / 65535.0 * 3072.0 - HALF)
	var yaw := rot[i * 5] / 256.0 * TAU
	var up := Vector3((rot[i * 5 + 2] - 128) * 0.01, 1.0, (rot[i * 5 + 3] - 128) * 0.01).normalized()
	var z := Vector3(sin(yaw), 0, cos(yaw))
	var x := up.cross(z).normalized(); z = x.cross(up)
	var s := rot[i * 5 + 1] / 255.0 * float(k.smax)
	return Transform3D(Basis(x * s, up * s, z * s), t)

func _update_layer(l: Dictionary, c: Vector3) -> void:
	l.at = Vector2(c.x, c.z)
	var k: Dictionary = _d.kinds[l.k]
	var rg: Array = _ranges(k)
	var hi: float = rg[l.l]
	var lo: float = rg[l.l - 1] if l.l > 0 else 0.0
	var parts: Array[PackedFloat32Array] = [PackedFloat32Array(), PackedFloat32Array(), PackedFloat32Array(), PackedFloat32Array()]
	var cells: Dictionary = _kcells[l.k]
	var pick_all: bool = l.fine and hi <= 90.0
	if hi > lo:
		var slack := _slack(hi)
		var i0 := maxi(int((c.x - hi - slack + HALF) / KC), 0); var i1 := mini(int((c.x + hi + slack + HALF) / KC), 47)
		var j0 := maxi(int((c.z - hi - slack + HALF) / KC), 0); var j1 := mini(int((c.z + hi + slack + HALF) / KC), 47)
		var split := hi > (90.0 if _tier > 0 else 200.0)
		var dens: float = k.density[_tier]
		# Detailed meshes with a short range: only the instances near their ring, not the whole 64 m cells. 12 m spare, because layers wait their turn.
		var pick: bool = l.fine and hi <= 90.0
		var k1 := (hi + slack + 12.0) * (hi + slack + 12.0); var k0 := maxf(lo - slack - 16.0, 0.0); k0 *= k0
		for j in range(j0, j1 + 1):
			for i in range(i0, i1 + 1):
				if not cells.has(j * 48 + i): continue
				var ax := absf((i + 0.5) * KC - HALF - c.x); var az := absf((j + 0.5) * KC - HALF - c.z)
				var nx := maxf(ax - 32.0, 0.0); var nz := maxf(az - 32.0, 0.0)
				if nx * nx + nz * nz > (hi + slack) * (hi + slack): continue
				var near := lo - slack - 8.0 # kit meshes fade in over the 4 m before lo, conifers over 8 m
				var far2 := (ax + 32.0) * (ax + 32.0) + (az + 32.0) * (az + 32.0)
				if near > 0.0 and far2 < near * near: # all of the cell is nearer than this level; the shader measures in 3D, so count the height too
					var dy := c.y - terrain_height(Vector3((i + 0.5) * KC - HALF, 0.0, (j + 0.5) * KC - HALF))
					if far2 + dy * dy < near * near: continue
				var b := _cell_buffer(l.k, j * 48 + i, l.col)
				if dens < 1.0: b = b.slice(0, int(ceilf(b.size() / l.stride * dens)) * l.stride)
				var q := 0 if not split else (2 if (j + 0.5) * KC - HALF > c.z else 0) + (1 if (i + 0.5) * KC - HALF > c.x else 0)
				if pick and (far2 > k1 or nx * nx + nz * nz < k0): _append_near(parts[q], b, l.stride, c, k0, k1)
				else: parts[q].append_array(b)
	if (parts[1].size() + parts[2].size() + parts[3].size()) > 0 and (parts[0].size() + parts[1].size() + parts[2].size() + parts[3].size()) / l.stride * l.tris < (2500 if _tier == 0 else 5000):
		for q in 3: parts[0].append_array(parts[q + 1]); parts[q + 1].clear() # so little that one draw is cheaper than leaving out what is behind the camera
	for q in 4:
		var n: MultiMeshInstance3D = l.nodes[q]
		var m: int = parts[q].size() / l.stride
		n.visible = m > 0
		if m > 0:
			if pick_all and m > 1 and m < 400: parts[q] = _near_first(parts[q], l.stride, c)
			if n.multimesh.instance_count != m: n.multimesh.instance_count = m
			n.multimesh.buffer = parts[q]
	if l.m != null:
		l.m.set_shader_parameter("lod_lo", lo); l.m.set_shader_parameter("lod_hi", hi); l.m.set_shader_parameter("lod_last", 1.0 if l.l == k.lods.size() - 1 or rg[l.l + 1] <= hi else 0.0)

## Closest first, so that what stands behind near branches is hidden before it costs anything. Within one draw the order is the buffer's.
func _near_first(b: PackedFloat32Array, st: int, c: Vector3) -> PackedFloat32Array:
	var o := PackedInt64Array()
	for i in range(0, b.size(), st):
		var x := b[i + 3] - c.x; var z := b[i + 11] - c.z
		o.append(int((x * x + z * z) * 16.0) << 20 | i)
	o.sort()
	var out := PackedFloat32Array()
	for v in o: out.append_array(b.slice(v & 0xFFFFF, (v & 0xFFFFF) + st))
	return out

## Appends the instances whose squared distance to c lies between k0 and k1, in runs.
func _append_near(out: PackedFloat32Array, b: PackedFloat32Array, st: int, c: Vector3, k0: float, k1: float) -> void:
	var from := -1
	for i in range(0, b.size(), st):
		var x := b[i + 3] - c.x; var y := b[i + 7] - c.y; var z := b[i + 11] - c.z; var d := x * x + z * z
		if d < k1 and d + y * y >= k0:
			if from < 0: from = i
		elif from >= 0: out.append_array(b.slice(from, i)); from = -1
	if from >= 0: out.append_array(b.slice(from))

func _slack(hi: float) -> float: return clampf(hi * 0.08, 8.0, 60.0)

## Solid props exist only in the 3 x 3 cells (192 m) around the focus.
func _update_solid(p: Vector3) -> void:
	for n in _ext: n.focus_at(p)
	var c := Vector2i(int((p.x + HALF) / KC), int((p.z + HALF) / KC))
	if c == _solid_at: return
	_solid_at = c
	for k: int in _solid.keys():
		if absi(k % 48 - c.x) > 2 or absi(k / 48 - c.y) > 2: _solid[k].free(); _solid.erase(k)
	for j in range(maxi(c.y - 1, 0), mini(c.y + 1, 47) + 1):
		for i in range(maxi(c.x - 1, 0), mini(c.x + 1, 47) + 1):
			var key := j * 48 + i
			if _solid.has(key): continue
			var b: StaticBody3D = null
			for ki in _kcells.size():
				if _kshapes[ki].is_empty() or not _kcells[ki].has(key): continue
				if b == null: b = _body(5)
				var r: Array = _kcells[ki][key]
				for n: int in r[1]:
					var x := _kx(ki, r[0] + n)
					for s: Array in _kshapes[ki]: _shape(b, s[0], x * Transform3D(Basis.IDENTITY, s[1]))
			if b != null: add_child(b); _solid[key] = b

# ---------------------------------------------------------------- ground cover

func _build_covers() -> void:
	for c: Dictionary in _d.covers:
		var m := _mat("cover_" + c.name, "cover")
		_param(m)
		m.set_shader_parameter("height_tex", _mats.terrain.get_shader_parameter("height_tex")); m.set_shader_parameter("h0", _h0)
		if c.tex != null: m.set_shader_parameter("albedo_tex", _tex(c.tex))
		m.set_shader_parameter("tint", _v3(c.tint)); m.set_shader_parameter("size_", Vector2(c.scale[0], c.scale[1])); m.set_shader_parameter("solid", c.rock)
		m.set_shader_parameter("cells", Vector2(c.cells[0], c.cells.size())); m.set_shader_parameter("ucell", c.ucell)
		_covers.append({"d": c, "m": m, "nodes": [] as Array[MultiMeshInstance3D], "b": 0.0, "mesh": load(c.mesh) if c.mesh is String else c.mesh})

func _setup_cover(c: Dictionary) -> void:
	for n: Node in c.nodes: n.queue_free()
	c.nodes.clear()
	var r: float = c.d.range[_tier] * (ULTRA if _ultra else 1.0)
	c.m.set_shader_parameter("range", r); c.m.set_shader_parameter("wind", c.d.wind * TIER[_tier].wind)
	if r <= 0.0: return
	var b := ceilf(r / 2.0); c.b = b; c.at = Vector2i(9999, 0)
	var rng := RandomNumberGenerator.new(); rng.seed = 7
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D; mm.mesh = c.mesh
	var k := maxi(int(sqrt(b * b * c.d.per_m2 * c.d.density[_tier])), 1)
	mm.instance_count = k * k
	for i in k * k: mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3((i % k + rng.randf()) * b / k, 0, (i / k + rng.randf()) * b / k)))
	for i in 25:
		var n := MultiMeshInstance3D.new()
		n.multimesh = mm; n.material_override = c.m; n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; n.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		n.custom_aabb = AABB(Vector3(-1, -14, -1), Vector3(b + 2, 28, b + 2))
		add_child(n); c.nodes.append(n)

func _update_covers(p: Vector3) -> void:
	for c in _covers:
		if c.nodes.is_empty(): continue
		var b: float = c.b
		var at := Vector2i(int(floorf(p.x / b)), int(floorf(p.z / b)))
		var r: float = c.d.range[_tier] * (ULTRA if _ultra else 1.0)
		for i in 25:
			var x := (at.x + i % 5 - 2) * b; var z := (at.y + i / 5 - 2) * b
			var n: MultiMeshInstance3D = c.nodes[i]
			var dx := maxf(maxf(x - p.x, p.x - x - b), 0.0); var dz := maxf(maxf(z - p.z, p.z - z - b), 0.0)
			n.visible = dx * dx + dz * dz < r * r
			if at != c.at: n.position = Vector3(x, terrain_height(Vector3(x + b * 0.5, 0, z + b * 0.5)), z)
		c.at = at

# ---------------------------------------------------------------- water

func _build_water() -> void:
	for q: Dictionary in _d.get("streams", []): # 32 m cells with the stream pieces that reach into them, for water_height()
		var c: PackedVector3Array = q.p; var hw: PackedFloat32Array = q.w
		for i in c.size() - 1:
			var m := maxf(hw[i], hw[i + 1])
			for cx in range(floori((minf(c[i].x, c[i + 1].x) - m) / 32.0), floori((maxf(c[i].x, c[i + 1].x) + m) / 32.0) + 1):
				for cz in range(floori((minf(c[i].z, c[i + 1].z) - m) / 32.0), floori((maxf(c[i].z, c[i + 1].z) + m) / 32.0) + 1):
					var k := Vector2i(cx, cz)
					if not _stream_cells.has(k): _stream_cells[k] = []
					_stream_cells[k].append([c[i], c[i + 1], hw[i], hw[i + 1]])
	for w: Dictionary in _d.water:
		var m := _mat_plain(w.get("shader", "water"), {"waves": "waves", "noise_tex": "noise"})
		_lit.append(m); _param(m)
		var wm := _own("water")
		if wm != null: m.set_shader_parameter("water_map", wm)
		m.set_shader_parameter("deep", _v3(w.deep)); m.set_shader_parameter("shallow", _v3(w.shallow)); m.set_shader_parameter("calm", 0.0 if w.kind == "sea" else 1.0)
		var o := {"level": float(w.level), "m": m, "poly": PackedVector2Array(), "deep": _v3(w.deep)}
		if w.kind == "sea":
			o.n = _inst(_disc(), m, Vector3(0, w.level, 0)); o.n.extra_cull_margin = 2000.0; o.sea = true
		else:
			for q: Vector3 in w.poly: o.poly.append(Vector2(q.x, q.z))
			var ix: PackedInt32Array = w.tris if w.has("tris") else Geometry2D.triangulate_polygon(o.poly)
			for i in range(0, ix.size(), 3): # clockwise from above
				var a: Vector2 = o.poly[ix[i]]; var b: Vector2 = o.poly[ix[i + 1]]; var c: Vector2 = o.poly[ix[i + 2]]
				if (b - a).cross(c - a) < 0.0: var t := ix[i + 1]; ix[i + 1] = ix[i + 2]; ix[i + 2] = t
			var arr := []; arr.resize(Mesh.ARRAY_MAX)
			var nn := PackedVector3Array(); for q: Vector3 in w.poly: nn.append(Vector3.UP)
			arr[Mesh.ARRAY_VERTEX] = w.poly; arr[Mesh.ARRAY_NORMAL] = nn; arr[Mesh.ARRAY_INDEX] = ix
			var am := ArrayMesh.new(); am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
			o.n = _inst(am, m); o.sea = false
		_water.append(o)

func _disc() -> ArrayMesh:
	var rings := 20; var seg := 48
	var v := PackedVector3Array([Vector3.ZERO]); var idx := PackedInt32Array(); var nn := PackedVector3Array([Vector3.UP])
	for r in rings:
		var rad := 14.0 * pow(11000.0 / 14.0, r / float(rings - 1))
		for s in seg: v.append(Vector3(cos(TAU * s / seg) * rad, 0, sin(TAU * s / seg) * rad)); nn.append(Vector3.UP)
	for s in seg: idx.append_array([0, 1 + s, 1 + (s + 1) % seg])
	for r in rings - 1:
		for s in seg:
			var a := 1 + r * seg + s; var b := 1 + r * seg + (s + 1) % seg
			idx.append_array([a, a + seg, b + seg, a, b + seg, b])
	var arr := []; arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v; arr[Mesh.ARRAY_NORMAL] = nn; arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new(); m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m

# ---------------------------------------------------------------- light

func _make_env() -> void:
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	_sky_mat = ShaderMaterial.new()
	_sky_mat.shader = load(SH + "sky.gdshader")
	sky.sky_material = _sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	sky.process_mode = Sky.PROCESS_MODE_QUALITY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_white = 6.0
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.name = "Sun"
	add_child(sun)
	sun.light_angular_distance = 0.0
	sun.shadow_bias = 0.06
	sun.shadow_normal_bias = 1.2
	sun.directional_shadow_blend_splits = false

func _apply_tod() -> void:
	var c := TOD[_tod]
	var sd: Array = _d.info.suns[_tod]
	var dir := Vector3(sd[0], sd[1], sd[2]).normalized()
	sun.basis = Basis.looking_at(-dir, Vector3.UP)
	sun.light_color = c.sun
	sun.light_specular = 1.0
	var pano := int(c.pano)
	_sky_mat.set_shader_parameter("night", 1.0 if pano < 0 else 0.0)
	if pano >= 0:
		_sky_mat.set_shader_parameter("pano", load("res://world/gen/sky%d.res" % pano))
		_sky_mat.set_shader_parameter("rot", deg_to_rad(SKY_AZ[pano]) / TAU - atan2(dir.x, -dir.z) / TAU)
	_sky_mat.set_shader_parameter("sun_dir", dir)
	_sky_mat.set_shader_parameter("sun_col", Vector3(c.sun.r, c.sun.g, c.sun.b) * (0.0 if pano == 3 else 1.0))
	_sky_mat.set_shader_parameter("gain", c.gain)
	var f: Color = c.fogc
	_sky_mat.set_shader_parameter("horizon", Vector3(f.r, f.g, f.b) * c.fe)
	env.ambient_light_energy = c.amb
	env.ambient_light_sky_contribution = 1.0 if pano >= 0 else 0.15 # the night sky alone is too dark to see the road edges by
	env.ambient_light_color = Color(0.52, 0.60, 0.84)
	# Compatibility ignores ambient energy at full sky contribution, so `amb` alone does nothing by day.
	# `fill` = [r, g, b, share] swaps that share of the sky light for a plain colour, which lifts shaded woods.
	if c.has("fill"):
		env.ambient_light_color = Color(c.fill[0], c.fill[1], c.fill[2])
		env.ambient_light_energy = 1.0
		env.ambient_light_sky_contribution = 1.0 - float(c.fill[3])
	env.tonemap_exposure = c.exp
	env.fog_light_color = f
	env.fog_light_energy = c.fe
	env.fog_density = c.fog
	env.fog_sun_scatter = c.scatter
	env.fog_aerial_perspective = 0.35 if pano >= 0 else 0.0
	env.fog_sky_affect = 0.0
	_sky_mat.set_shader_parameter("haze", Vector2.ZERO)
	if _dusty: _apply_dust(c, dir)
	for m in _lit:
		m.set_shader_parameter("sun_sel", c.sel)
		m.set_shader_parameter("lamps", c.lamps)
	for w in _water:
		w.m.set_shader_parameter("glint", c.glint); w.m.set_shader_parameter("shade", 0.5 if pano < 0 else 1.0)
	_amb_c = env.ambient_light_color; _amb_e = env.ambient_light_energy; _amb_s = env.ambient_light_sky_contribution
	_apply_shadow()
	var lit: Color = (Color(f.r, f.g, f.b) * c.fe).lerp(c.sun, 0.3 * minf(c.e, 1.0)) * (0.14 if pano < 0 else 0.62)
	for l in _links: l.mat.set_shader_parameter("day", Vector3(lit.r, lit.g, lit.b))
	for n in _ext: n.apply_tod(_tod)

func _build_rays() -> void:
	var v := PackedVector3Array(); var uv := PackedVector2Array(); var k := PackedVector2Array(); var ix := PackedInt32Array()
	for i in 6:
		for q: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 1)]: v.append(Vector3(q.x, q.y, i)); uv.append(q); k.append(Vector2(i, 0))
		ix.append_array([i * 4, i * 4 + 1, i * 4 + 2, i * 4 + 1, i * 4 + 3, i * 4 + 2])
	var arr := []; arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v; arr[Mesh.ARRAY_TEX_UV] = uv; arr[Mesh.ARRAY_TEX_UV2] = k; arr[Mesh.ARRAY_INDEX] = ix
	var mesh := ArrayMesh.new(); mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var m := _mat_plain("sun_rays", {"noise_tex": "noise"})
	_lit.append(m); _param(m)
	_rays = _inst(mesh, m)
	_rays.custom_aabb = AABB(Vector3(-HALF, -500, -HALF), Vector3(HALF * 2.0, 2000, HALF * 2.0))
	_rays.visible = false

## What the bodywork mirrors beside the road: info.reflect = [strength, metres from the car to the trees, their height], picture worlds/<id>/reflect.png. Medium and High.
var _refl_at := Vector3.ZERO
var _refl_m := 0.0
var _refl_tex: Texture2D
func _update_reflect(cam: Camera3D) -> void:
	var q: Array = _d.info.get("reflect", [0.0, 9.0, 16.0]) if _tier > 0 else [0.0, 9.0, 16.0]
	var step_ := cam.global_position - _refl_at; _refl_at = cam.global_position
	if q[0] > 0.0 and _refl_tex == null: _refl_tex = _own("reflect"); RenderingServer.global_shader_parameter_set("refl_strip", _refl_tex)
	if step_.length_squared() < 400.0: _refl_m = fposmod(_refl_m - step_.dot(cam.global_basis.z), float(q[2]) * 4.0) # not when the camera jumps
	RenderingServer.global_shader_parameter_set("refl_env", Vector4(float(q[0]) * (1.0 - _deep), _refl_m, q[1], q[2]))

func _exit_tree() -> void: RenderingServer.global_shader_parameter_set("refl_env", Vector4(0.0, 0.0, 9.0, 16.0))

## Only drawn on High, with a sun that asks for them and roughly in front of the camera.
func _update_rays(cam: Camera3D) -> void:
	var k := float(TOD[_tod].get("rays", 0.0)) if _tier == 2 else 0.0
	if k > 0.0: k *= smoothstep(0.35, 0.85, -cam.global_basis.z.dot(sun.global_basis.z))
	_rays.visible = k > 0.002
	if _rays.visible: _mats.sun_rays.set_shader_parameter("strength", k); _mats.sun_rays.set_shader_parameter("ground_y", _dust.z)

## Dust layer. TOD fields, all optional: dust = [density per metre at the ground, height of the layer in m, density at any height, height of
## the hazy band in the sky in degrees], dust_col and dust_sun = its colour away from and towards the sun, halo = glow round the sun (0..1), rays = strength of the light shafts on High.
func _apply_dust(c: Dictionary, dir: Vector3) -> void:
	var f: Color = c.fogc
	var q: Array = c.get("dust", [0.0, 30.0, c.fog, 4.0])
	var col: Color = c.get("dust_col", f * float(c.fe)); var lit: Color = c.get("dust_sun", (f * float(c.fe)).lerp(c.sun, 0.35 * float(c.gain)))
	_dust = Vector4(q[0], 1.0 / float(q[1]), _dust.z, q[2])
	_sky_mat.set_shader_parameter("haze", Vector2(1.0 / sin(deg_to_rad(float(q[3]))), float(c.get("halo", 0.0))))
	var el := asin(dir.y)
	_sky_mat.set_shader_parameter("lift", (deg_to_rad(SKY_EL[int(c.pano)]) - el) / (1.0 - el / (PI * 0.5)) if int(c.pano) >= 0 else 0.0)
	for m: ShaderMaterial in _lit + [_sky_mat] as Array[ShaderMaterial]:
		m.set_shader_parameter("dust_col", Vector3(col.r, col.g, col.b)); m.set_shader_parameter("dust_sun", Vector3(lit.r, lit.g, lit.b)); m.set_shader_parameter("to_sun", dir); m.set_shader_parameter("dust_layer", _dust)

## The layer lies on the ground, so its floor follows the land under the camera, slowly. info.dust_floor: a fixed height instead, for mist that fills a valley.
func _move_dust(c: Vector3, dt: float, jump: bool) -> void:
	var ln := _in_link(c)
	var y: float = _d.info.get("dust_floor", terrain_height(c) if ln == null else ln.position.y)
	if not jump: y = lerpf(_dust.z, y, 1.0 - exp(-dt * 0.4))
	if absf(y - _dust.z) < 0.02 and not jump: return
	_dust.z = y
	for m in _lit: m.set_shader_parameter("dust_layer", _dust)

func _apply_shadow() -> void:
	var sd: float = TIER[_tier].shadow * (1.3 if _ultra else 1.0)
	var soft := int(TOD[_tod].pano) == 3
	if soft: sd = 0.0
	sun.shadow_enabled = sd > 0.0
	# a shadowed sun is added in its own pass after tone mapping and reads brighter than the single-pass sun
	_sun_e = TOD[_tod].e * (NO_SHADOW_SUN if sd <= 0.0 and not soft else 1.0)
	_apply_dim()
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL if _tier < 2 else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = maxf(sd, 10.0)
	sun.directional_shadow_split_1 = 0.22
	sun.directional_shadow_fade_start = 0.75
	var ns: Array = _d.info.get("near_sun", [0.0, 0.0, 0.0, 0.0]) if _tier == 2 and sd > 0.0 else [0.0, 0.0, 0.0, 0.0]
	var fl: Array = _d.info.get("fleck", [1.0, 1.0, 0.0]) if _tier < 2 and not soft and int(TOD[_tod].pano) >= 0 else [1.0, 1.0, 0.0] # High has real tree shadows
	var ts := sun.global_basis.z if sun.is_inside_tree() else sun.basis.z; var flat_ := Vector2(ts.x, ts.z).normalized()
	for m in _lit: m.set_shader_parameter("fleck", Vector4(fl[0] / maxf(ts.y, 0.25), fl[1], fl[2], 0.0)); m.set_shader_parameter("sun_flat", flat_)
	for m in _lit: m.set_shader_parameter("rt_shadow", sd); m.set_shader_parameter("near_sun", Vector4(ns[0], ns[1], ns[2] * (1.3 if _ultra else 1.0), ns[3] * (1.3 if _ultra else 1.0))); m.set_shader_parameter("through", TOD[_tod].get("through", 0.5))

func _apply_quality() -> void:
	for k: String in ["terrain", "terrain_hole", "road", "cliff"]: _mats[k].shader = load(SH + _sh(k, _tier) + ".gdshader")
	for k: String in ["terrain", "terrain_hole"]: _mats[k].set_shader_parameter("lod0", TIER[_tier].lod0)
	for l in _layers:
		l.at = Vector2(1e9, 1e9)
		var sl: Variant = _d.kinds[l.k].get("shadow_lods") # per tier, how many of the levels cast shadows: a shadow must not vanish at a switch close by
		if sl != null: for n: MultiMeshInstance3D in l.nodes: n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if l.l < int(sl[_tier]) else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if l.m != null: l.m.set_shader_parameter("wind", TIER[_tier].wind)
	for c in _covers: _setup_cover(c)
	env.glow_enabled = _tier > 0
	_sky_mat.set_shader_parameter("disc", 0.9 if _tier == 0 else 2.6) # without the HDR buffer a brighter sun turns violet
	env.glow_intensity = 0.35
	env.glow_strength = 0.9
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = 1.1
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	for l in _links: l.mat.set_shader_parameter("gloss", 0.0 if _tier == 0 else 1.0)
	_apply_shadow()
	_last_pos = Vector3(1e9, 0, 0); _tile_pos = _last_pos
	for n in _ext: n.apply_quality(_tier)

# ---------------------------------------------------------------- per frame

func _process(dt: float) -> void:
	if not is_built: return
	var cam := get_viewport().get_camera_3d()
	if cam == null: return
	var c := cam.global_position
	for m in _lit: m.set_shader_parameter("cam_pos", c)
	for w in _water: if w.sea: w.n.position = Vector3(snappedf(c.x, 4.0), w.level, snappedf(c.z, 4.0))
	var jump := c.distance_squared_to(_last_pos) > 3600.0
	if not _links.is_empty(): _dim(c)
	if _dusty: _move_dust(c, dt, jump); _update_rays(cam)
	_update_reflect(cam)
	if c.distance_squared_to(_last_pos) > 9.0:
		_last_pos = c
		_update_terrain(c)
		_update_covers(c)
	if c.distance_squared_to(_tile_pos) > 400.0:
		_tile_pos = c
		_update_tiles(c)
	# scatter layers refresh in turn for a short time per frame, all at once after a jump. One per frame was too slow for the short ranges at speed: things near the road came late or vanished
	var t0 := Time.get_ticks_usec(); var at := Vector2(c.x, c.z)
	for i in _layers.size():
		_turn = (_turn + 1) % _layers.size()
		var l := _layers[_turn]
		var hi: float = _ranges(_d.kinds[l.k])[l.l]
		if (l.at as Vector2).distance_to(at) > _slack(hi) * 0.85:
			_update_layer(l, c)
			if not jump and Time.get_ticks_usec() - t0 > layer_budget: break
	for n in _ext: n.update(c, jump)

func _physics_process(_dt: float) -> void:
	if not is_built: return
	if focus == null: focus = get_tree().get_first_node_in_group("vehicle") as Node3D
	var f := focus if focus != null else get_viewport().get_camera_3d() as Node3D
	if f != null: _update_solid(f.global_position)

## Put solid props around p at once (tests, or just before teleporting a car).
## Jolt reclaims collision tree nodes only in a physics step: thousands of calls without one abort Godot (about 4700 in the desert).
## Tests that hop around must await physics_frame every few calls. Normal play makes at most one or two per step.
func focus_at(p: Vector3) -> void: _update_solid(p)
