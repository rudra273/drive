extends SceneTree
## Lays out a snowy, a tropical and a countryside road from the kit and saves pictures from driver height, by day and at dusk.
## HEAVY_MAX=200 tools/heavy.sh godot --resolution 1600x720 -s res://worlds/kit_nature/test_scene.gd -- out=/dir [scenes=snow,island,country,houses,plants] [tods=day,dusk] [check]
const K := "res://worlds/kit_nature/"
var kit: Dictionary
var world: Node3D
var items := {}
var sky_mat := ShaderMaterial.new()
var ground := ShaderMaterial.new()
var sea := ShaderMaterial.new()
var env := Environment.new()
var sun := DirectionalLight3D.new()
var cam := Camera3D.new()
var rng := RandomNumberGenerator.new()
var lights := PackedVector4Array()
var scene := ""
var count := 0
const VIEWS := {
	"snow": [[Vector3(1.8, 1.35, 30), Vector3(-0.5, 2.6, -30)], [Vector3(1.8, 1.35, -78), Vector3(-7, 3.0, -118)], [Vector3(1.8, 1.35, -160), Vector3(8, 4, -230)]],
	"island": [[Vector3(1.8, 1.35, 30), Vector3(0.5, 3.0, -30)], [Vector3(1.8, 1.35, -52), Vector3(16, 1.6, -92)], [Vector3(1.8, 1.35, -150), Vector3(-1, 4, -220)]],
	"country": [[Vector3(1.8, 1.35, 34), Vector3(-0.5, 2.4, -30)], [Vector3(1.8, 1.35, -58), Vector3(-3, 3.2, -100)], [Vector3(1.8, 1.35, -165), Vector3(10, 2.6, -215)]],
	"houses": [[Vector3(-54, 5, 27), Vector3(-54, 4, -10)], [Vector3(-10, 5, 27), Vector3(-10, 5, -10)], [Vector3(36, 5, 27), Vector3(36, 5, -10)], [Vector3(76, 5, 24), Vector3(76, 5, -10)], [Vector3(110, 3, 16), Vector3(110, 1.5, -10)]],
	"plants": [[Vector3(-30, 1.6, 14), Vector3(-30, 4.4, -10)], [Vector3(2, 1.6, 15), Vector3(2, 5, -10)], [Vector3(32, 1.6, 15), Vector3(32, 5, -10)], [Vector3(60, 1.5, 6), Vector3(60, 0.7, 0)]],
	"lods": [[Vector3(-90, 3, 34), Vector3(-90, 5.5, -10)], [Vector3(-30, 3, 34), Vector3(-30, 5.5, -10)], [Vector3(30, 3, 34), Vector3(30, 5.5, -10)], [Vector3(90, 3, 40), Vector3(90, 5.5, -10)], [Vector3(160, 3, 40), Vector3(160, 5.5, -10)]]}

func _init() -> void: _run.call_deferred()

func height(x: float, z: float) -> float:
	var a := absf(x)
	match scene:
		"snow": return smoothstep(14.0, 150.0, a) * (30.0 + 22.0 * sin(z * 0.013 + x * 0.01) + 10.0 * sin(z * 0.04 + 1.0)) + smoothstep(-230.0, -420.0, z) * 60.0 + (0.35 * sin(x * 0.4) * sin(z * 0.31) * smoothstep(6.0, 12.0, a))
		"island": return (-2.6 * smoothstep(12.0, 46.0, x) - 2.0 * smoothstep(46.0, 80.0, x)) if x > 0.0 else smoothstep(20.0, 140.0, a) * (22.0 + 12.0 * sin(z * 0.018)) + smoothstep(8.0, 16.0, a) * 0.25 * sin(z * 0.3 + x * 0.4)
		"country": return smoothstep(20.0, 220.0, a) * (13.0 + 8.0 * sin(z * 0.011 + signf(x))) + smoothstep(8.0, 18.0, a) * 0.10 * sin(z * 0.2 + x * 0.3)
	return 0.0

func put(n: String, x: float, z: float, yaw := 0.0, scale := 1.0, y := NAN, col := Color.WHITE) -> void:
	if not items.has(n): items[n] = []
	count += 1
	var p := Vector3(x, height(x, z) if is_nan(y) else y, z)
	items[n].append([Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * scale), p), NatureKit.seed_of(count), col])
	if kit.pieces[n].has("lights") and lights.size() < 64: lights.append(Vector4(p.x, p.y, p.z, 1.0))

## one MultiMesh per piece and version, drawn everywhere and cut to its ring by the shader, as a world would do per cell
func _flush() -> void:
	for n: String in items:
		var p: Dictionary = kit.pieces[n]
		var lo := 0.0
		for l in p.lods.size():
			var hi: float = p.lod_end[l]
			var last: bool = l == p.lods.size() - 1
			var surf: String = p.surfaces[0] if p.surfaces.size() == 1 else p.surfaces[l]
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_colors = true
			mm.use_custom_data = true
			mm.mesh = load(p.lods[l])
			var list: Array = items[n].filter(func(i: Array) -> bool: return near(i[0].origin, lo, hi))
			lo = hi
			if list.is_empty(): continue
			mm.instance_count = list.size()
			for i in list.size():
				mm.set_instance_transform(i, list[i][0])
				mm.set_instance_color(i, list[i][2])
				mm.set_instance_custom_data(i, Color(list[i][1], 0, 0, 0))
			var mi := MultiMeshInstance3D.new()
			mi.multimesh = mm
			mi.material_override = NatureKit.material(surf, p.lod_end[l - 1] if l > 0 else 0.0, hi, last)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if surf != "impostor" and l == 0 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			world.add_child(mi)

func near(p: Vector3, lo: float, hi: float) -> bool:
	for v: Array in VIEWS[scene]:
		var d: float = p.distance_to(v[0])
		if d > lo - 5.0 and (hi <= 0.0 or d < hi + 5.0): return true
	return false

func forest(names: Array, n: int, x0: float, x1: float, z0: float, z1: float, s0 := 0.8, s1 := 1.2, gap := 3.5, free := Callable()) -> void:
	var done: Array[Vector2] = []
	for i in n:
		var p := Vector2(rng.randf_range(x0, x1), rng.randf_range(z0, z1))
		if free.is_valid() and not free.call(p): continue
		var ok := true
		for q in done: if q.distance_squared_to(p) < gap * gap: ok = false; break
		if not ok: continue
		done.append(p)
		put(names[rng.randi() % names.size()], p.x, p.y, rng.randf() * TAU, rng.randf_range(s0, s1))

func _snow() -> void:
	var clear_of := func(p: Vector2) -> bool: return not (p.x < 0.0 and p.x > -36.0 and p.y < -84.0 and p.y > -146.0) and not (p.x > 0.0 and p.x < 34.0 and p.y < -98.0 and p.y > -130.0)
	for s: float in [-1.0, 1.0]:
		forest(["spruce_snow_a", "spruce_snow_a", "spruce_snow_b"], 900, 9.5 * s if s > 0 else -130.0, 130.0 if s > 0 else -9.5, -340, 26, 0.75, 1.2, 4.6, clear_of)
		forest(["birch_bare"], 26, 9.0 * s, 24.0 * s, -200, 20, 0.7, 1.0, 9.0, clear_of)
		forest(["shrub_snow"], 260, 7.5 * s, 26.0 * s, -230, 20, 0.6, 1.2, 1.8)
		for i in 60:
			if s < 0 and i > 27 and i < 43: continue
			put("snowbank", s * 5.4, 24 - i * 4.0, PI * 0.5 * s, 1.0)
		for z: float in ([26.0, -214.0] if s > 0 else [26.0, -86.0, -146.0, -214.0]):
			var near_end := z == 26.0 or z == -146.0
			put("snowbank_end_r" if near_end == (s < 0) else "snowbank_end_l", s * 5.4, z, PI * 0.5 * s)
		for i in 10: put("snow_pole", s * 4.5, 12 - i * 25.0)
	put("alpine_a", -15, -96, -PI * 0.5); put("alpine_b", -13.5, -114, -PI * 0.5 + 0.12); put("chapel", -17, -134, -PI * 0.5); put("alpine_b", 15, -112, PI * 0.5)
	for z: float in [-88, -106, -124]: put("lantern_snow", -6.6, z)
	put("signpost_snow", 5.6, -84, PI * 0.0)
	for i in 6: put("fence_wood", -8.0, -101.0 - i * 3.0 - (8.0 if i > 1 else 0.0), PI * 0.5)

func _island() -> void:
	var free := func(p: Vector2) -> bool: return not (p.x < -6 and p.x > -26 and p.y < -30 and p.y > -128)
	for i in 34:
		var z := 22.0 - i * 9.0
		put(["palm_a", "palm_b"][i % 2], 7.6 + rng.randf() * 3.0, z + rng.randf() * 3.0, rng.randf() * TAU, rng.randf_range(0.85, 1.15))
		if free.call(Vector2(-9, z)): put(["palm_b", "palm_a"][i % 2], -7.6 - rng.randf() * 3.0, z + rng.randf() * 4.0, rng.randf() * TAU, rng.randf_range(0.85, 1.15))
	forest(["palm_a", "palm_b"], 60, 12, 24, -330, 20, 0.8, 1.1, 7.0)
	forest(["palm_a", "tree_broad", "palm_b", "tree_broad"], 700, -150, -14, -340, 24, 0.75, 1.1, 7.5, free)
	forest(["palm_short", "bush_tropical", "bush_tropical", "fern", "fern"], 900, -34, -5.6, -260, 26, 0.75, 1.3, 1.5, func(p: Vector2) -> bool: return not (p.x < -9 and p.x > -24 and p.y < -30 and p.y > -128))
	forest(["bush_tropical", "grass_beach", "grass_beach", "palm_short"], 420, 5.4, 17, -260, 26, 0.7, 1.2, 1.5)
	put("tropic_a", -14.5, -42, -PI * 0.5); put("tropic_b", -14, -58, -PI * 0.5); put("tropic_a", -14.5, -74, -PI * 0.5 + 0.1); put("tropic_b", -14, -90, -PI * 0.5); put("harbour_shed", -14, -112, -PI * 0.5)
	put("tropic_c", 17, -80, PI * 0.5)
	for i in 6: put("umbrella", 25.0 + (i % 2) * 3.0, -62.0 - i * 6.5, 0.4 * i)
	put("lifebuoy", 21, -74, PI * 0.5); put("signpost_beach", 5.6, -48)
	for i in 6: put("pier", 38.0 + i * 6.0, -100, PI * 0.5, 1.0, -2.2)
	put("boat_fishing", 60, -106, 1.3, 1.0, -2.2); put("boat_row", 50, -95.5, 1.9, 1.0, -2.2); put("boat_row", 29, -90, 2.4, 1.0, height(29, -90) + 0.2)
	put("lighthouse", 34, -262, 0.0, 1.0)
	for z: float in [-36, -66, -98]: put("lantern", -5.6, z)

func _country() -> void:
	var village := func(p: Vector2) -> bool: return not (absf(p.x) < 34.0 and p.y < -62.0 and p.y > -160.0)
	for i in 23: put("wall_stone", -5.2, 28.0 - i * 4.0, PI * 0.5)
	for i in 16: put("hedge", 5.8, 28.0 - i * 4.0, PI * 0.5)
	put("gate", 5.8, -36.6, PI * 0.5)
	for i in 5: put("hedge", 5.8, -41.0 - i * 4.0, PI * 0.5)
	for i in 30: put("hedge", -5.8 if i < 15 else 5.8, -170.0 - (i % 15) * 4.0, PI * 0.5)
	for i in 16: for j in 26: put("wheat", 9.4 + i * 2.9, 28.0 - j * 2.9, 0.0 if (i + j) % 2 else PI * 0.5)
	for i in 14: put("bale", -16.0 - (i * 7) % 31, 14.0 - (i * 13) % 70, i * 0.9)
	forest(["oak", "oak", "poplar"], 700, -260, -70, -380, 30, 0.8, 1.15, 13.0, village)
	forest(["oak", "poplar", "oak"], 700, 62, 260, -380, 30, 0.8, 1.15, 13.0, village)
	for z: float in [6, -34, -62]: put("oak", -11.5, z, z)
	for i in 9: put("poplar", 60, 20 - i * 9.0, i * 1.3, rng.randf_range(0.85, 1.1))
	for i in 5: put("oak", 14.5 + i % 2 * 6, -168 - i * 16.0, i * 2.0, 0.9)
	forest(["flowers"], 420, -7.6, -5.7, -64, 30, 0.7, 1.2, 0.55); forest(["flowers"], 160, 3.7, 4.9, -64, 30, 0.6, 0.9, 0.6)
	put("pub", -13.5, -84, -PI * 0.5); put("cottage_a", -12, -102, -PI * 0.5); put("cottage_c", -12, -119, -PI * 0.5); put("cottage_b", 12.5, -78, PI * 0.5); put("cottage_c", 12, -95, PI * 0.5); put("church", 20, -118, PI * 0.5); put("cottage_a", 12, -141, PI * 0.5); put("cottage_b", -12, -138, -PI * 0.5)
	for z: float in [-72, -92, -110, -128]: put("lantern", -5.4 if int(z) % 4 else 5.4, z)
	put("signpost", 5.2, -62, 0.0)
	put("farmhouse", 34, -196, PI * 0.5 + 0.2); put("barn", 48, -222, 0.5); put("silo", 36.5, -219); put("haystack", 30, -212)
	for i in 14: put("orchard", 14 + (i % 4) * 5.5, -178 - (i / 4) * 5.5, i, rng.randf_range(0.85, 1.1))
	for i in 12: put("fence_wood", 24, -174 - i * 3.0, PI * 0.5)

func _houses() -> void:
	var x := -72.0
	for n: String in ["cottage_a", "cottage_b", "cottage_c", "church", "pub", "farmhouse", "barn", "silo", "alpine_a", "alpine_b", "chapel", "tropic_a", "tropic_b", "tropic_c", "harbour_shed", "lighthouse"]:
		var w: float = kit.pieces[n].footprint[0]
		put(n, x + w * 0.5, -2.0, PI + 0.45); x += w * 0.92 + 1.6
	x = 98.0
	for n: String in ["boat_row", "boat_fishing", "pier", "wall_stone", "fence_wood", "gate", "bale", "haystack", "signpost", "signpost_snow", "snow_pole", "snowbank", "lifebuoy", "umbrella", "bridge_rail", "lantern"]:
		put(n, 100.0 + fmod(x * 1.0, 24.0), 2.0 - floorf((x - 98.0) / 24.0) * 5.0, PI + 0.5, 1.0, 0.4 if n.begins_with("boat") else (0.0)); x += 6.0

func _plants() -> void:
	var x := -46.0
	for n: String in ["palm_a", "palm_b", "palm_short", "tree_broad", "spruce_snow_a", "spruce_snow_b", "birch_bare", "oak", "poplar", "orchard"]:
		var w: float = kit.pieces[n].footprint[0]
		put(n, x + w * 0.5, -12.0, 0.6); x += w * 0.8 + 2.0
	x = 53.0
	for n: String in ["bush_tropical", "fern", "grass_beach", "shrub_snow", "wheat", "flowers", "hedge"]:
		put(n, x, 0.0 if n != "hedge" else -0.5, 0.5 if n != "hedge" else 0.0); x += 2.3
	put("hedge", x + 1.7, -0.5)

## Every version of a piece side by side at the same distance, to compare shape and colour
func _lods() -> void:
	var x := -116.0
	for n: String in ["palm_a", "palm_b", "palm_short", "spruce_snow_a", "spruce_snow_b", "birch_bare", "oak", "tree_broad", "poplar", "orchard", "cottage_a", "pub", "church", "alpine_a", "tropic_b", "lighthouse"]:
		var p: Dictionary = kit.pieces[n]
		var w: float = p.footprint[0] * 0.95
		for l in p.lods.size():
			var mi := MeshInstance3D.new()
			mi.mesh = load(p.lods[l])
			mi.material_override = NatureKit.material(p.surfaces[0] if p.surfaces.size() == 1 else p.surfaces[l], 0.0, 0.0, false)
			mi.position = Vector3(x + w * 0.5, 0, -6); mi.rotation.y = PI + 0.4
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			world.add_child(mi); x += w
		x += 1.0

const GROUND := "shader_type spatial;
uniform int kind = 0; uniform vec4 lamp[64]; uniform int n = 0; uniform float lamps = 0.0; varying vec3 w; varying float rd;
float h(vec2 p){ vec3 q=fract(vec3(p.xyx)*.1031); q+=dot(q,q.yzx+33.33); return fract((q.x+q.y)*q.z); }
float ns(vec2 p){ vec2 i=floor(p),f=fract(p); f=f*f*(3.-2.*f); return mix(mix(h(i),h(i+vec2(1,0)),f.x),mix(h(i+vec2(0,1)),h(i+vec2(1,1)),f.x),f.y); }
void vertex(){ w=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz; }
void fragment(){
	vec2 p=w.xz; float fw=length(fwidth(p)); float ax=abs(p.x+.25*(ns(p*.35)-.5)); float dt=smoothstep(.6,.05,fw);
	float big=ns(p*.06)*.6+ns(p*.21)*.4; float fine=mix(.5,ns(p*7.)*.5+ns(p*19.)*.5,dt);
	vec3 g=kind==0?vec3(.72,.75,.80)*(.92+.07*big+.05*(fine-.5)):kind==1?mix(vec3(.72,.64,.49),vec3(.30,.38,.17),smoothstep(-2.,-9.,p.x+2.*big)*.9)*(.84+.2*big+.18*(fine-.5)):mix(vec3(.30,.38,.15),vec3(.44,.47,.22),big)*(.78+.45*fine);
	if(kind==1&&w.y<-1.9) g*=mix(1.,.72,smoothstep(-1.9,-2.3,w.y));
	if(kind==2&&p.x>7.8&&p.x<56.&&p.y>-47.&&p.y<30.) g=vec3(.50,.40,.20)*(.7+.4*fine);
	vec3 a=vec3(.235,.235,.245)*(.84+.18*ns(p*.5)+.22*(fine-.5)); if(kind==0) a=mix(a,vec3(.72,.75,.80),smoothstep(.42,.75,ns(p*vec2(1.6,.10))*.6+ns(p*vec2(.8,.4))*.35+.10*smoothstep(1.5,3.5,ax))*.85);
	float line=(1.-smoothstep(.05,.06+fw,abs(abs(p.x)-3.1)))+(1.-smoothstep(.05,.06+fw,abs(p.x)))*step(fract(p.y/6.),.5); if(kind==0) line*=.35;
	a=mix(a,vec3(.80,.80,.77),clamp(line,0.,1.)*.8); float r=kind<3?(1.-smoothstep(3.35,3.55,ax))*step(-300.,p.y):0.; vec3 c=mix(g,a,r); vec3 l=vec3(0.);
	for(int i=0;i<n;i++){ vec2 d=p-lamp[i].xz; l+=vec3(1.,.74,.44)*.8*exp(-dot(d,d)/22.); }
	ALBEDO=c; EMISSION=c*l*lamps; ROUGHNESS=1.; SPECULAR=0.; }
void light(){ DIFFUSE_LIGHT+=clamp(dot(NORMAL,LIGHT),0.,1.)*ATTENUATION*LIGHT_COLOR/PI; }"
const SEA := "shader_type spatial; varying vec3 w; uniform vec3 sky=vec3(.6,.75,.9); void vertex(){ w=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz; }
void fragment(){ float s=smoothstep(28.,75.,w.x); float r=sin(w.x*.9+w.z*.35+TIME)*.5+sin(w.z*1.3-w.x*.5+TIME*1.3)*.5; float f=pow(1.-clamp(dot(NORMAL,VIEW),0.,1.),4.); float foam=smoothstep(.35,.9,sin((w.x+sin(w.z*.12)*2.)*1.1))*smoothstep(39.,34.,w.x); ALBEDO=vec3(0.); EMISSION=(mix(mix(vec3(.26,.70,.68),vec3(.04,.33,.48),s)*(1.+.05*r),vec3(1.),f*.35+foam*.5))*sky; ALPHA=mix(.55,.97,smoothstep(28.,44.,w.x)); ROUGHNESS=1.; SPECULAR=0.; }"
const SKY := "shader_type sky; uniform vec3 top=vec3(.25,.46,.76); uniform vec3 hor=vec3(.74,.82,.90); uniform vec3 sund=vec3(0.,1.,0.); uniform vec3 suncol=vec3(1.);
float h(vec2 p){ vec3 q=fract(vec3(p.xyx)*.1031); q+=dot(q,q.yzx+33.33); return fract((q.x+q.y)*q.z); } float ns(vec2 p){ vec2 i=floor(p),f=fract(p); f=f*f*(3.-2.*f); return mix(mix(h(i),h(i+vec2(1,0)),f.x),mix(h(i+vec2(0,1)),h(i+vec2(1,1)),f.x),f.y); }
void sky(){ float y=clamp(EYEDIR.y,0.,1.); vec3 c=mix(hor,top,pow(y,.5)); vec2 q=EYEDIR.xz/max(y+.12,.05)*1.6; float n=ns(q)*.5+ns(q*2.1)*.27+ns(q*4.3)*.15+ns(q*9.)*.08; float cl=smoothstep(.52,.78,n)*smoothstep(.02,.2,y); float d=max(dot(EYEDIR,sund),0.); c=mix(c,mix(hor*1.08,suncol,.35+.4*pow(d,6.)),cl*.7); c+=suncol*(pow(d,700.)*2.+pow(d,8.)*.16); COLOR=c; }"

func _shader(m: ShaderMaterial, code: String) -> void:
	var s := Shader.new()
	s.code = code
	m.shader = s

func _terrain() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var xs: Array[float] = []
	var x := -300.0
	while x <= 300.0:
		xs.append(x); x += 2.0 if absf(x) < 40.0 else 6.0
	var nz_ := 130
	for j in nz_ + 1: for i in xs.size(): st.add_vertex(Vector3(xs[i], height(xs[i], 60.0 - j * 4.0), 60.0 - j * 4.0))
	for j in nz_: for i in xs.size() - 1:
		var a := j * xs.size() + i; var b := a + xs.size()
		for q: int in [a, b, a + 1, a + 1, b, b + 1]: st.add_index(q)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit(); mi.material_override = ground
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.add_child(mi)
	if scene == "island":
		var p := PlaneMesh.new(); p.size = Vector2(1800, 2400)
		var s := MeshInstance3D.new()
		s.mesh = p; s.position = Vector3(900 + 26, -2.2, -400); s.material_override = sea
		world.add_child(s)

func _tod(dusk: bool) -> void:
	var v := {"lamps": 1.0 if dusk else 0.0, "rt_shadow": 60.0}
	for m: ShaderMaterial in NatureKit.materials(): for k: String in v: m.set_shader_parameter(k, v[k])
	ground.set_shader_parameter("lamps", v.lamps)
	var snowy := scene == "snow"
	sun.rotation_degrees = Vector3(-9, 118, 0) if dusk else Vector3(-42 if not snowy else -28, 58, 0)
	sun.light_color = Color(1.0, 0.60, 0.36) if dusk else Color(1.0, 0.95, 0.87)
	sun.light_energy = 0.95 if dusk else 0.92   # as OpenWorld.TOD
	env.ambient_light_color = Color(0.40, 0.40, 0.56) if dusk else Color(0.74, 0.80, 0.90)
	env.ambient_light_energy = 0.60 if dusk else 0.62
	env.fog_light_color = Color(0.56, 0.44, 0.46) if dusk else Color(0.72, 0.80, 0.88)
	env.fog_density = 0.0016 if not snowy else 0.0022
	sky_mat.set_shader_parameter("top", Vector3(0.16, 0.20, 0.40) if dusk else (Vector3(0.25, 0.46, 0.76) if not snowy else Vector3(0.40, 0.56, 0.76)))
	sky_mat.set_shader_parameter("hor", Vector3(0.80, 0.52, 0.42) if dusk else Vector3(0.76, 0.84, 0.91))
	sky_mat.set_shader_parameter("sund", sun.basis.z)
	sky_mat.set_shader_parameter("suncol", Vector3(1.0, 0.66, 0.42) if dusk else Vector3(1.0, 0.98, 0.94))
	sea.set_shader_parameter("sky", Vector3(0.55, 0.46, 0.52) if dusk else Vector3(0.95, 1.0, 1.0))

func _shot(path: String) -> Image:
	for i in 4: await process_frame
	await RenderingServer.frame_post_draw
	var im := root.get_texture().get_image()
	if path != "": im.save_png(path)
	return im

func _run() -> void:
	var out := OS.get_user_data_dir(); var scenes := ["snow", "island", "country"]; var tods := ["day", "dusk"]; var check := false
	for a in OS.get_cmdline_user_args():
		if a.begins_with("out="): out = a.substr(4)
		if a.begins_with("scenes="): scenes = Array(a.substr(7).split(","))
		if a.begins_with("tods="): tods = Array(a.substr(5).split(","))
		if a == "check": check = true
	DirAccess.make_dir_recursive_absolute(out)
	kit = JSON.parse_string(FileAccess.get_file_as_string(K + "kit.json"))
	_shader(sky_mat, SKY); _shader(ground, GROUND); _shader(sea, SEA)
	var sky := Sky.new(); sky.sky_material = sky_mat; sky.radiance_size = Sky.RADIANCE_SIZE_64
	env.background_mode = Environment.BG_SKY; env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.tonemap_mode = Environment.TONE_MAPPER_AGX; env.tonemap_white = 6.0
	env.fog_enabled = true; env.fog_mode = Environment.FOG_MODE_EXPONENTIAL; env.fog_sky_affect = 0.0
	var we := WorldEnvironment.new(); we.environment = env
	root.add_child(we)
	sun.shadow_enabled = true; sun.directional_shadow_max_distance = 60.0; sun.shadow_bias = 0.06; sun.shadow_normal_bias = 1.2
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	root.add_child(sun)
	cam.fov = 58; cam.near = 0.2; cam.far = 3000
	root.add_child(cam); cam.current = true
	if check: await _check(out); quit(); return
	for s: String in scenes:
		scene = s; rng.seed = 7; items = {}; lights = PackedVector4Array(); NatureKit.clear()
		if world: world.queue_free()
		world = Node3D.new(); root.add_child(world)
		ground.set_shader_parameter("kind", {"snow": 0, "island": 1, "country": 2}.get(s, 3))
		_terrain()
		call("_" + s); _flush()
		ground.set_shader_parameter("lamp", lights); ground.set_shader_parameter("n", lights.size())
		for t: String in tods:
			_tod(t == "dusk")
			for i in VIEWS[s].size():
				cam.look_at_from_position(VIEWS[s][i][0], VIEWS[s][i][1])
				for m: ShaderMaterial in NatureKit.materials(): m.set_shader_parameter("cam_pos", cam.position)
				var path := "%s/%s_%s_%d.png" % [out, s, t, i + 1]
				await _shot(path)
				print("%s  %d triangles, %d draw calls" % [path, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)])
	quit()

## The hand-over test: the same mesh stands on both sides of a limit, so any gap or double pixel in the fade shows up as a difference to the plain picture.
func _check(out: String) -> void:
	scene = "plants"; world = Node3D.new(); root.add_child(world); _tod(false); sun.shadow_enabled = false
	for n: String in ["palm_a_0", "palm_b_1", "palm_short_0", "tree_broad_1", "spruce_snow_a_1", "spruce_snow_b_0", "birch_bare_0", "birch_bare_imp", "oak_0", "oak_imp", "poplar_1", "orchard_0", "hedge_0"]:
		var surf := "impostor" if n.ends_with("imp") else "veg"
		for frac: float in [0.0, 0.3, 0.5, 0.85]:
			var im: Array[Image] = []
			for both in [false, true]:
				NatureKit.clear()
				for c in world.get_children(): c.free()
				for part in (2 if both else 1):
					var mi := MeshInstance3D.new()
					mi.mesh = load(K + "mesh/%s.res" % n)
					var lim := 30.0 + 4.0 * frac
					mi.material_override = NatureKit.material(surf, 0.0, 0.0, false) if not both else (NatureKit.material(surf, 0.0, lim, false) if part == 0 else NatureKit.material(surf, lim, 0.0, false))
					(mi.material_override as ShaderMaterial).set_shader_parameter("wind", 0.0)
					(mi.material_override as ShaderMaterial).set_shader_parameter("cam_pos", Vector3(0, 0, 30))
					world.add_child(mi)
				cam.look_at_from_position(Vector3(0, 0, 30), Vector3(0, 6, 0))
				im.append(await _shot(""))
			var bad := 0
			var a := im[0].get_data(); var b := im[1].get_data()
			for i in a.size(): if absi(a[i] - b[i]) > 2: bad += 1
			print("check %s, %d %% through the band: %d bytes differ of %d" % [n, int(frac * 100), bad, a.size()])
