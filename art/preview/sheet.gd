extends Node3D
## Renders contact sheets: godot --path art/preview -- shots.json
## shots.json: [{out, sky, cam:[x,y,z], at:[x,y,z], fov, ortho, items:[{m, p, r, s, ember, inst:{}, mat:{}}], key, fill, ambient}]

var hal: ShaderMaterial = load("res://assets/models/materials/hull_halyard.tres")
var emb: ShaderMaterial = load("res://assets/models/materials/hull_ember.tres")

func v3(a) -> Vector3: return Vector3(a[0], a[1], a[2])

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var shots: Array = JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	for s in shots:
		await shot(s)
	get_tree().quit()

func each_mesh(n: Node, f: Callable) -> void:
	if n is MeshInstance3D: f.call(n)
	for c in n.get_children(): each_mesh(c, f)

func shot(s: Dictionary) -> void:
	var root := Node3D.new(); add_child(root)
	var cam := Camera3D.new(); root.add_child(cam)
	cam.position = v3(s.cam); cam.look_at(v3(s.get("at", [0, 0, 0])))
	cam.fov = s.get("fov", 30.0); cam.far = 8000.0; cam.near = 0.1
	if s.has("ortho"):
		cam.projection = Camera3D.PROJECTION_ORTHOGONAL; cam.size = s.ortho
	cam.current = true
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.012, 0.014, 0.02)
	if s.has("bg"): env.background_color = Color(s.bg[0], s.bg[1], s.bg[2])
	if s.has("sky"):
		var sm: ShaderMaterial = load("res://shaders/skies/sky_%s.tres" % s.sky).duplicate()
		for k in s.get("sky_p", {}):
			var val: Variant = s.sky_p[k]
			if val is Array: val = v3(val) if val.size() == 3 else val
			sm.set_shader_parameter(k, val)
		var sky := Sky.new(); sky.sky_material = sm; sky.radiance_size = Sky.RADIANCE_SIZE_256
		sky.process_mode = Sky.PROCESS_MODE_QUALITY
		env.sky = sky; env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.45, 0.58, 0.85)
	env.ambient_light_energy = s.get("ambient", 0.22)
	if s.get("sky_ambient", false):
		env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY; env.ambient_light_energy = s.get("ambient", 1.0)
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = s.get("exposure", 1.15)
	env.glow_enabled = true; env.glow_intensity = 0.55; env.glow_bloom = 0.02; env.glow_hdr_threshold = 1.2
	env.ssao_enabled = true; env.ssao_radius = 0.6; env.ssao_intensity = 2.2; env.ssao_light_affect = 0.15
	var we := WorldEnvironment.new(); we.environment = env; root.add_child(we)
	for l in s.get("lights", [{"d": [-0.45, -0.75, -0.55], "c": [0.92, 0.96, 1.0], "e": 2.6, "sh": true}, {"d": [-0.9, 0.25, 0.25], "c": [1.0, 0.42, 0.12], "e": 1.3}, {"d": [0.8, 0.3, 0.4], "c": [0.35, 0.55, 1.0], "e": 0.35}]):
		if l.has("p"):
			var o := OmniLight3D.new(); o.position = v3(l.p); o.light_color = Color(l.c[0], l.c[1], l.c[2]); o.light_energy = l.e; o.omni_range = l.get("r", 6.0); o.shadow_enabled = l.get("sh", false)
			root.add_child(o); continue
		var d := DirectionalLight3D.new(); d.light_color = Color(l.c[0], l.c[1], l.c[2]); d.light_energy = l.e
		d.look_at_from_position(Vector3.ZERO, v3(l.d), Vector3.UP if absf(v3(l.d).normalized().y) < 0.98 else Vector3.RIGHT)
		d.shadow_enabled = l.get("sh", false); d.directional_shadow_max_distance = s.get("shadow_dist", 160.0)
		d.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS; d.shadow_bias = 0.05; d.shadow_normal_bias = 1.0
		root.add_child(d)
	for it in s.items:
		if it.has("label"):
			var lb := Label3D.new(); lb.text = it.label; lb.pixel_size = it.get("s", 0.01); lb.font_size = 48; lb.position = v3(it.p); lb.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			lb.outline_size = 0; root.add_child(lb); continue
		if it.has("shader"):
			var mi := MeshInstance3D.new(); var pm := SphereMesh.new() if it.get("shape", "") == "sphere" else QuadMesh.new()
			mi.mesh = pm; var sm2 := ShaderMaterial.new(); sm2.shader = load("res://shaders/%s.gdshader" % it.shader); sm2.set_shader_parameter("noise_tex", load("res://assets/textures/noise.png"))
			mi.material_override = sm2; mi.position = v3(it.get("p", [0, 0, 0])); mi.scale = v3(it.get("s3", [1, 1, 1])); root.add_child(mi); continue
		var ps: PackedScene = load("res://assets/models/%s.glb" % it.m)
		if ps == null: push_error("missing " + it.m); continue
		var n: Node3D = ps.instantiate(); root.add_child(n)
		n.position = v3(it.get("p", [0, 0, 0]))
		var r: Array = it.get("r", [0, 0, 0]); n.rotation_degrees = v3(r)
		n.scale = Vector3.ONE * it.get("s", 1.0)
		if it.has("b"): # basis: 9 numbers, columns
			n.basis = Basis(v3(it.b.slice(0, 3)), v3(it.b.slice(3, 6)), v3(it.b.slice(6, 9)))
		var ember: bool = it.get("ember", false)
		var mp: Dictionary = it.get("mat", {})
		each_mesh(n, func(m: MeshInstance3D):
			for i: int in m.mesh.get_surface_count():
				var base: ShaderMaterial = m.mesh.surface_get_material(i)
				if base == hal and ember: base = emb
				if not mp.is_empty() and (base == hal or base == emb):
					base = base.duplicate()
					for k in mp:
						if k == "holes":
							var h := PackedVector4Array(); var ht := PackedFloat32Array()
							for q: Array in mp.holes: h.append(Vector4(q[0], q[1], q[2], q[3])); ht.append(q[4])
							while h.size() < 12: h.append(Vector4.ZERO); ht.append(0.0)
							base.set_shader_parameter("holes", h); base.set_shader_parameter("hole_heat", ht); base.set_shader_parameter("hole_count", mp.holes.size())
						elif mp[k] is Array: base.set_shader_parameter(k, v3(mp[k]))
						else: base.set_shader_parameter(k, mp[k])
				if it.has("matres"): base = load("res://assets/models/materials/%s.tres" % it.matres)
				m.set_surface_override_material(i, base)
			for k in it.get("inst", {}):
				var x: Variant = it.inst[k]
				if x is Array: x = Color(x[0], x[1], x[2], x[3])
				m.set_instance_shader_parameter(k, x))
		if it.has("nodes"):
			for nn in it.nodes:
				var c := n.find_child(nn, true, false)
				if c: for k in it.nodes[nn]: c.set(k, v3(it.nodes[nn][k]))
	for i in 4: await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(s.out)
	print("wrote ", s.out)
	root.queue_free()
	await get_tree().process_frame
