class_name Space
extends Node3D
## The place behind a screen: black sky with stars, a bank of burning dust, cold key light, warm rim light.
## `Space.make({...})` then add it. `look` keys: sky (clear, dust, rocks, ice, giant, wrecks, front), dust_energy (0..4),
## dust_cover (0..2), dust_turn (radians), planet_size, planet_dir, key, rim, ambient, glow, sun_dir, rim_dir, shadow_far,
## shadows (false: never here, whatever the player chose).

var sun: DirectionalLight3D
var rim: DirectionalLight3D
var env: Environment
var sky_mat: ShaderMaterial
var _shadows := true


static func make(look := {}) -> Space:
	var s := Space.new()
	s._build(look)
	return s


func _build(look: Dictionary) -> void:
	sky_mat = load("res://shaders/skies/sky_%s.tres" % look.get("sky", "dust")).duplicate()
	for k in ["dust_energy", "dust_cover", "dust_turn", "dust_tint", "star_amount", "planet_size", "planet_dir"]:
		if look.has(k):
			sky_mat.set_shader_parameter(k, look[k])
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.process_mode = Sky.PROCESS_MODE_QUALITY
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("5a6c8c")
	env.ambient_light_energy = look.get("ambient", 0.35)
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.15 * Settings.get_v("video/brightness")
	env.glow_enabled = Settings.get_v("video/glow")
	env.glow_intensity = look.get("glow", 0.55)
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 1.0
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	env.ssao_enabled = Settings.get_v("video/shadows") == "full"
	env.ssao_radius = 0.7
	env.ssao_intensity = 2.4
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.light_color = Color("dfeaff")
	sun.light_energy = look.get("key", 1.7)
	_shadows = look.get("shadows", true)
	sun.shadow_enabled = _shadows and Settings.get_v("video/shadows") != "off"
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = look.get("shadow_far", 60.0)
	sun.shadow_blur = 1.2
	sun.basis = Basis.looking_at(look.get("sun_dir", Vector3(0.55, -0.75, 0.35)))
	add_child(sun)
	rim = DirectionalLight3D.new()
	rim.light_color = Color("ff7a24")
	rim.light_energy = look.get("rim", 1.1)
	rim.basis = Basis.looking_at(look.get("rim_dir", Vector3(-0.85, -0.05, 0.5)))
	add_child(rim)
	Settings.changed.connect(_on_setting)


func _on_setting(k: String) -> void:
	if k == "video/brightness":
		env.tonemap_exposure = 1.15 * Settings.get_v(k)
	elif k == "video/glow":
		env.glow_enabled = Settings.get_v(k)
	elif k == "video/shadows":
		env.ssao_enabled = Settings.get_v(k) == "full"
		sun.shadow_enabled = _shadows and Settings.get_v(k) != "off"
