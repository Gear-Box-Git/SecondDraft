// Asteroids and ice. Object-space projection, so any scale works; set `rock_scale` to match.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform sampler2D detail_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform vec3 light_col : source_color = vec3(0.50, 0.46, 0.42);
uniform vec3 dark_col : source_color = vec3(0.20, 0.175, 0.155);
uniform float rock_scale = 1.6;
uniform float rough_base = 0.93;
uniform float ice : hint_range(0.0, 1.0) = 0.0;
instance uniform float shade : hint_range(0.0, 2.0) = 1.0;
varying vec3 lp;
varying vec3 ln;
varying vec3 tint;

void vertex() {
	lp = VERTEX * rock_scale;
	ln = NORMAL;
	tint = COLOR.rgb;
}

void fragment() {
	vec3 n = normalize(ln);
	vec3 w = pow(abs(n), vec3(5.0));
	w /= w.x + w.y + w.z;
	vec2 a = lp.zy * 0.25, b = lp.xz * 0.25, c = lp.xy * 0.25;
	vec3 d = texture(detail_tex, a).rgb * w.x + texture(detail_tex, b).rgb * w.y + texture(detail_tex, c).rgb * w.z;
	vec3 d2 = texture(detail_tex, a * 4.3).rgb * w.x + texture(detail_tex, b * 4.3).rgb * w.y + texture(detail_tex, c * 4.3).rgb * w.z;
	vec2 na = texture(normal_tex, a).xy * 2.0 - 1.0, nb = texture(normal_tex, b).xy * 2.0 - 1.0, nc = texture(normal_tex, c).xy * 2.0 - 1.0;
	vec2 ma = texture(normal_tex, a * 4.3).xy * 2.0 - 1.0, mb = texture(normal_tex, b * 4.3).xy * 2.0 - 1.0, mc = texture(normal_tex, c * 4.3).xy * 2.0 - 1.0;
	na += ma * 0.6; nb += mb * 0.6; nc += mc * 0.6;
	// texture v runs up the image, so the y slope is negated for the projections below
	vec3 g = vec3(0.0, -na.y, na.x) * w.x + vec3(nb.x, 0.0, -nb.y) * w.y + vec3(nc.x, -nc.y, 0.0) * w.z;
	vec3 nn = normalize(n + g * mix(0.95, 0.4, ice));
	float broad = texture(noise_tex, lp.xz * 0.05 + lp.y * 0.03).r;
	float t = clamp(d.r * 0.75 + d2.r * 0.35 - 0.05 + (broad - 0.5) * 0.5 + (tint.b - 0.6) * 0.5, 0.0, 1.0);
	vec3 alb = mix(dark_col, light_col, t) * shade * (0.75 + 0.35 * tint.g);
	float r = rough_base;
	if (ice > 0.5) {
		float vein = smoothstep(0.55, 0.9, d.b + d2.b * 0.3);
		alb = mix(alb, vec3(0.05, 0.13, 0.19), vein * 0.6);
		r = mix(0.16, 0.7, clamp(d.r * 0.9 + d2.r * 0.3, 0.0, 1.0));
		float f = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
		EMISSION = vec3(0.02, 0.07, 0.11) * (0.25 + f) * tint.b;
	}
	ALBEDO = alb;
	ROUGHNESS = r;
	SPECULAR = mix(0.25, 0.6, ice);
	AO = clamp(tint.b * mix(1.0, d.g, 0.8), 0.0, 1.0);
	AO_LIGHT_AFFECT = 0.4;
	NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(nn, 0.0)).xyz);
}
