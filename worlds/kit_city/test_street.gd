extends SceneTree
## Lays out one street with a crossing from the kit and saves pictures from driver height, by night and by day.
## HEAVY_MAX=150 tools/heavy.sh godot --resolution 1600x720 -s res://worlds/kit_city/test_street.gd -- out=/dir [views=a,b] [tod=night,day] [low=1] [lod=0|1|2]
const K := "res://worlds/kit_city/"
const ROAD := 7.0      # half width
const WALK := 4.5
const LINE := ROAD + WALK
var kit: Dictionary
var out := "user://kit_city"
var tods := ["night", "day"]
var want := PackedStringArray()
var low := false
var force_lod := -1
var merged := false
var _items := []
var world := Node3D.new()
var lamps := PackedVector3Array()
var env := Environment.new()
var sky_mat := ShaderMaterial.new()
var sun := DirectionalLight3D.new()
var ground := ShaderMaterial.new()
var _count := 0
# name: position, look-at
const VIEWS := {
	"drive": [Vector3(3.4, 1.25, 92), Vector3(1.0, 3.6, 0)],
	"cross": [Vector3(3.4, 1.25, 24), Vector3(0.5, 4.2, -40)],
	"left": [Vector3(2.0, 1.25, 6), Vector3(-40, 5.5, -3)],
	"shops": [Vector3(3.4, 1.25, 66), Vector3(14, 3.0, 50)],
	"close": [Vector3(6.0, 1.4, 45), Vector3(16.0, 2.6, 41)],
	"walk": [Vector3(-8.6, 1.6, 84), Vector3(-9.6, 3.2, 20)],
	"east": [Vector3(20, 1.25, 3.4), Vector3(90, 6, 0)],
	"south": [Vector3(-3.4, 1.25, -70), Vector3(-1, 5.5, 0)],
	"up": [Vector3(3.4, 1.25, -18), Vector3(-12, 26, -62)],
	"yard": [Vector3(66, 1.25, -3), Vector3(80, 3.5, 14)],
	"shed": [Vector3(68, 1.25, 3.4), Vector3(92, 4, -14)],
	"high": [Vector3(60, 95, 150), Vector3(-5, 12, -10)],
}

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=")
		if kv.size() < 2: continue
		match kv[0]:
			"out": out = kv[1]
			"views": want = kv[1].split(",")
			"tod": tods = Array(kv[1].split(","))
			"low": low = kv[1] == "1"
			"merged": merged = kv[1] == "1"
			"lod": force_lod = kv[1].to_int()
	kit = JSON.parse_string(FileAccess.get_file_as_string(K + "kit.json"))
	DirAccess.make_dir_recursive_absolute(out)
	_run()

func place(piece: String, p: Vector3, yaw_deg: float) -> void:
	var e: Dictionary = kit.pieces[piece]
	_count += 1
	var seed_value: float = (load(K + "kit_tools.gd") as GDScript).call("seed_of", _count)
	var building: bool = e.has("street_sides")
	if building and merged:                  # the whole street as one mesh, seeds in CUSTOM0
		_items.append({"mesh": load(e.lods[maxi(force_lod, 0)]), "transform": Transform3D(Basis(Vector3.UP, deg_to_rad(yaw_deg)), p), "seed": seed_value})
		return
	var from := 0.0
	for i in e.lods.size():
		if force_lod >= 0 and i != mini(force_lod, e.lods.size() - 1): continue
		var mm := MultiMesh.new()            # one instance each, to run the same path as the city
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.use_custom_data = true
		mm.mesh = load(e.lods[i])
		mm.instance_count = 1
		mm.set_instance_transform(0, Transform3D.IDENTITY)
		mm.set_instance_color(0, Color.WHITE)
		mm.set_instance_custom_data(0, Color(seed_value, 0, 0, 0))
		var n := MultiMeshInstance3D.new()
		n.multimesh = mm
		n.transform = Transform3D(Basis(Vector3.UP, deg_to_rad(yaw_deg)), p)
		if building and low: n.material_override = load(kit.materials.facade_low)
		if force_lod < 0:
			n.visibility_range_begin = from
			n.visibility_range_end = float(e.lod_end[i])
			from = n.visibility_range_end
		world.add_child(n)
	for l: Dictionary in e.get("lights", []):
		lamps.append(p + Basis(Vector3.UP, deg_to_rad(yaw_deg)) * Vector3(l.pos[0], l.pos[1], l.pos[2]))

## Buildings shoulder to shoulder. along: 0 = street runs on Z, 1 = on X. side -1 / +1: which side of it.
func row(names: Array, start: float, dir: float, along: int, side: float) -> void:
	var t := start
	for n: String in names:
		if n == "": t += dir * 6.0; continue
		var fp: Array = kit.pieces[n].footprint
		var c := t + dir * float(fp[0]) * 0.5
		var o := side * (LINE + float(fp[1]) * 0.5)
		if along == 0: place(n, Vector3(o, 0.15, c), 90.0 * side)
		else: place(n, Vector3(c, 0.15, o), 180.0 if side < 0.0 else 0.0)
		t += dir * (float(fp[0]) + 0.05)

func _layout() -> void:
	# main street on Z; x > 0 is the right-hand side for a driver heading to -Z
	place("corner", Vector3(LINE + 11, 0.15, LINE + 11), 0.0)
	row(["shop_row", "brick_a", "stone_b"], LINE + 22.1, 1, 0, 1)
	place("corner", Vector3(-LINE - 11, 0.15, -LINE - 11), 180.0)
	row(["stone_a", "town_house", "brick_b", "apartment_a"], LINE + 0.1, 1, 0, -1)
	row(["office_mid", "garage", "apartment_b"], -LINE - 0.1, -1, 0, 1)
	row(["brick_a", "tower_b", "tower_a"], -LINE - 22.1, -1, 0, -1)
	row(["tower_a", "", "stone_a", "warehouse_b"], LINE + 20.2, 1, 1, -1)
	row(["town_house", "apartment_a", "warehouse_a"], LINE + 22.1, 1, 1, 1)
	row(["brick_b", "office_mid", "shop_row"], -LINE - 22.1, -1, 1, -1)
	row(["apartment_b", "stone_b"], -LINE - 19.2, -1, 1, 1)
	place("landmark", Vector3(4, 0.15, -260), 180.0)
	for x: float in [-75.0, -40.0, 60.0, 95.0]: place(["tower_a", "tower_b", "apartment_b", "tower_a"][int(absf(x)) % 4], Vector3(x, 0.15, -190 - absf(x)), 180.0)
	var k := ROAD + 0.6
	for i in 5:
		for s: float in [-1.0, 1.0]:
			for q: float in [-1.0, 1.0]:
				place("lamp_single", Vector3(s * k, 0.15, q * (18.0 + i * 28.0 + (14.0 if s > 0 else 0.0))), 90.0 * s)
				place("lamp_single", Vector3(q * (18.0 + i * 28.0 + (14.0 if s > 0 else 0.0)), 0.15, s * k), 180.0 if s < 0 else 0.0)
	var c := ROAD + 1.0
	place("traffic_light_mast", Vector3(c, 0.15, -c), 180.0)      # seen by drivers heading to -Z
	place("traffic_light_mast", Vector3(-c, 0.15, c), 0.0)
	place("traffic_light_mast", Vector3(c, 0.15, c), 90.0)
	place("traffic_light_mast", Vector3(-c, 0.15, -c), -90.0)
	place("sign_street_name", Vector3(c + 1.6, 0.15, c + 1.6), 180.0)
	place("sign_crossing", Vector3(k, 0.15, 17), 180.0)
	place("sign_speed_50", Vector3(k, 0.15, 74), 180.0)
	place("sign_parking", Vector3(-k, 0.15, 60), 0.0)
	place("sign_direction", Vector3(k + 1.0, 0.15, 30), 180.0)
	place("sign_no_entry", Vector3(-k, 0.15, -17), 180.0)
	place("sign_stop", Vector3(-k, 0.15, 14), 0.0)
	for i in 4:
		place("tree_planter", Vector3(k + 0.5, 0.15, 25.0 + i * 28.0), 0.0)
		place("tree_planter", Vector3(-k - 0.5, 0.15, 39.0 + i * 14.0), 40.0 * i)
		place("tree_planter", Vector3(-k - 0.5, 0.15, -39.0 - i * 28.0), 40.0 * i)
	place("bus_stop", Vector3(-k - 1.0, 0.15, 75), -90.0)
	place("bench", Vector3(k + 1.0, 0.15, 58), 90.0)
	place("bin", Vector3(k + 0.4, 0.15, 61), 90.0)
	place("cabinet", Vector3(LINE - 0.5, 0.15, 70), 90.0)
	place("hydrant", Vector3(k, 0.15, 44), 90.0)
	place("shrub_planter", Vector3(k + 0.8, 0.15, 34), 0.0)
	place("shrub_planter", Vector3(-k - 0.8, 0.15, 21), 0.0)
	place("underpass", Vector3(-LINE + 1.8, 0.15, 46), 0.0)
	for i in 5: place("bollard", Vector3(ROAD + 0.5, 0.15, ROAD + 2.5 + i * 1.4), 0.0)
	place("neon_hotel", Vector3(LINE, 7.0, 47), 90.0)
	place("neon_bar", Vector3(LINE - 0.2, 5.6, 80), 90.0)
	place("neon_cinema", Vector3(-LINE, 6.0, 22), -90.0)
	place("neon_karaoke", Vector3(-LINE, 6.5, 52), -90.0)
	place("roof_billboard_a", Vector3(LINE + 5, 9.0, 46), 90.0)
	place("billboard_b", Vector3(-LINE - 4, 0.15, -120), 150.0)
	for i in 5: place("barrier_concrete", Vector3(-22.0 - i * 3.02, 0, -ROAD + 0.6), 180.0)
	for i in 4: place("fence_mesh", Vector3(LINE + 1.0, 0.15, -118 - i * 3.0), 90.0)
	for i in 5: place("fence_rail", Vector3(-ROAD - 0.5, 0.15, -20.0 - i * 3.0), 90.0)
	for i in 6: place("barrier_steel", Vector3(ROAD + 0.4, 0.15, -30.0 - i * 4.0), 90.0)

const GROUND := "shader_type spatial;
uniform vec4 lamp[64]; uniform int n = 0; uniform float night = 0.0; varying vec3 w;
float h(vec2 p){ vec3 q=fract(vec3(p.xyx)*.1031); q+=dot(q,q.yzx+33.33); return fract((q.x+q.y)*q.z); }
float ns(vec2 p){ vec2 i=floor(p),f=fract(p); f=f*f*(3.-2.*f); return mix(mix(h(i),h(i+vec2(1,0)),f.x),mix(h(i+vec2(0,1)),h(i+vec2(1,1)),f.x),f.y); }
void vertex(){ w=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz; }
void fragment(){
	vec2 p=w.xz; float fw=length(fwidth(p)); float walk=step(.05,w.y); vec2 a=abs(p);
	vec3 c=vec3(.21,.215,.23)*(.82+.2*ns(p*.35)+.16*ns(p*vec2(1.7,.3))+.12*ns(p*9.)*smoothstep(.5,.0,fw));
	bool cx=a.x<7.&&a.y<7.; vec2 q=a.x<7.?p:p.yx; vec2 aq=abs(q);
	float m=0.; float e=fw*.7+.01;
	if(!cx){ float d=aq.y;
		m=max(m,(1.-smoothstep(.06,.06+e,abs(aq.x-.12)))*step(12.5,d)*.0+(1.-smoothstep(.07,.07+e,aq.x))*step(14.,d)*step(fract(d/6.),.5));
		m=max(m,(1.-smoothstep(.06,.06+e,abs(aq.x-4.6)))*step(26.,d)); m=max(m,step(8.,d)*step(d,11.)*step(fract(q.x/1.2+.25),.5)*step(aq.x,6.4)); m=max(m,step(12.2,d)*step(d,12.65)*step(q.x*sign(q.y)*(a.x<7.?1.:-1.),0.)*0.+step(12.2,d)*step(d,12.65)*step(.1,q.x*sign(q.y)*(a.x<7.?1.:-1.))*step(aq.x,6.6)); }
	c=mix(c,vec3(.72,.72,.69)*(.75+.3*ns(p*3.)),m*(1.-walk)*.85);
	if(walk>.5){ vec2 s=fract(p/.9); float j=min(min(s.x,1.-s.x),min(s.y,1.-s.y)); c=vec3(.36,.355,.35)*(.8+.25*h(floor(p/.9))+.15*ns(p*2.))*mix(.80,1.,smoothstep(.01,.03+fw,j)); }
	if(w.y>.01&&w.y<.14) c=vec3(.5,.5,.48);
	vec3 l=vec3(.05,.055,.075)*1.6; vec3 V=normalize(w-CAMERA_POSITION_WORLD); vec3 R=reflect(V,vec3(0,1,0)); vec3 sp=vec3(0.);
	for(int i=0;i<n;i++){ vec2 d=p-lamp[i].xz; float r=dot(d,d); l+=vec3(1.,.80,.56)*.95*exp(-r/55.)+vec3(1.,.74,.45)*.10*exp(-r/420.); vec3 L=normalize(vec3(-d.x,8.8,-d.y)); float x=max(dot(normalize(L*vec3(1.,.55,1.)),normalize(R*vec3(1.,.55,1.))),0.); sp+=vec3(1.,.72,.42)*pow(x,90.)*.22*exp(-r/900.); }
	float edge=max(a.x<11.5?a.x:0., a.y<11.5?a.y:0.); l+=vec3(1.,.90,.76)*.20*smoothstep(7.,11.5,edge);
	ALBEDO=c; EMISSION=(c*l*1.25+sp*(1.-walk*.7))*night; ROUGHNESS=.9; SPECULAR=0.; }"
const SKY := "shader_type sky; uniform float night=0.; uniform vec3 sun=vec3(0.,1.,0.);
void sky(){ float y=clamp(EYEDIR.y,0.,1.); vec3 d=mix(vec3(.74,.82,.90),vec3(.25,.46,.76),pow(y,.55)); d+=vec3(1.,.9,.7)*pow(max(dot(EYEDIR,sun),0.),300.); vec3 n=mix(vec3(.20,.155,.165),vec3(.030,.036,.070),pow(y,.45)); COLOR=mix(d,n,night); }"

func _ground() -> void:
	var sh := Shader.new()
	sh.code = GROUND
	ground.shader = sh
	var add := func(pos: Vector3, size: Vector3) -> void:
		var b := BoxMesh.new(); b.size = size
		var mi := MeshInstance3D.new(); mi.mesh = b; mi.position = pos; mi.material_override = ground
		world.add_child(mi)
	add.call(Vector3(0, -0.5, 0), Vector3(700, 1, 700))
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]: add.call(Vector3(sx * (ROAD + 150), 0.0, sz * (ROAD + 150)), Vector3(300, 0.3, 300))

func _env() -> void:
	var s := Shader.new(); s.code = SKY
	sky_mat.shader = s
	var sky := Sky.new(); sky.sky_material = sky_mat; sky.radiance_size = Sky.RADIANCE_SIZE_64
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_white = 6.0
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	var we := WorldEnvironment.new(); we.environment = env
	world.add_child(we)
	sun.rotation_degrees = Vector3(-42, 62, 0)
	sun.light_color = Color(1.0, 0.95, 0.86)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 140.0
	world.add_child(sun)

func _tod(night: bool) -> void:
	for m: String in kit.materials.values():
		var sm: ShaderMaterial = load(m)
		sm.set_shader_parameter("lamps", 1.0 if night else 0.0)
	sky_mat.set_shader_parameter("night", 1.0 if night else 0.0)
	sky_mat.set_shader_parameter("sun", sun.basis.z)
	for m: String in ["facade", "facade_low"]:
		var sm: ShaderMaterial = load(kit.materials[m])
		sm.set_shader_parameter("sky_top", Vector3(0.035, 0.042, 0.08) if night else Vector3(0.25, 0.46, 0.76))
		sm.set_shader_parameter("sky_hor", Vector3(0.20, 0.155, 0.165) if night else Vector3(0.74, 0.82, 0.90))
	ground.set_shader_parameter("night", 1.0 if night else 0.0)
	sun.light_energy = 0.0 if night else 1.15
	sun.visible = not night
	env.ambient_light_color = Color(0.09, 0.10, 0.15) if night else Color(0.74, 0.80, 0.90)
	env.ambient_light_energy = 0.6 if night else 0.95
	env.fog_light_color = Color(0.16, 0.125, 0.135) if night else Color(0.72, 0.79, 0.87)
	env.fog_density = 0.0016 if night else 0.0009
	env.fog_sky_affect = 0.0
	env.glow_enabled = not low
	env.glow_intensity = 0.7 if night else 0.2
	env.glow_hdr_threshold = 0.9
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN

func _run() -> void:
	root.add_child(world)
	_env(); _ground(); _layout()
	if merged:
		var mi := MeshInstance3D.new()
		mi.mesh = (load(K + "kit_tools.gd") as GDScript).call("merge", _items)
		world.add_child(mi)
	var hm := MultiMesh.new()
	hm.transform_format = MultiMesh.TRANSFORM_3D
	hm.use_colors = true
	hm.mesh = load(kit.pieces.lamp_halo.lods[0])
	hm.instance_count = lamps.size()
	for i in lamps.size():
		hm.set_instance_transform(i, Transform3D(Basis.IDENTITY, lamps[i]))
		hm.set_instance_color(i, Color(1.0, 0.80, 0.52))
	var hi := MultiMeshInstance3D.new()
	hi.multimesh = hm
	world.add_child(hi)
	var pos := PackedVector4Array()
	for l in lamps:
		if pos.size() < 64: pos.append(Vector4(l.x, l.y, l.z, 0))
	ground.set_shader_parameter("lamp", pos)
	ground.set_shader_parameter("n", pos.size())
	var cam := Camera3D.new()
	cam.fov = 58; cam.near = 0.2; cam.far = 2500
	root.add_child(cam); cam.current = true
	for t: String in tods:
		_tod(t == "night")
		for v: String in VIEWS:
			if not want.is_empty() and not want.has(v): continue
			cam.look_at_from_position(VIEWS[v][0], VIEWS[v][1])
			for i in 4: await process_frame
			await RenderingServer.frame_post_draw
			var path := "%s/%s_%s%s%s.png" % [out, t, v, "_low" if low else "", ("_merged" if merged else "") + ("_lod%d" % force_lod if force_lod >= 0 else "")]
			root.get_texture().get_image().save_png(path)
			print("%s  %d triangles, %d draw calls" % [path, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)])
	quit()
