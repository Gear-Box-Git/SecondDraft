// Flashes, fireballs, flames, smoke and blast rings: squares that face the camera, all in one draw.
// Colour alpha = strength; INSTANCE_CUSTOM = kind, seed, age 0..1. Fire adds light, smoke covers.
shader_type spatial;
render_mode unshaded, blend_premul_alpha, cull_disabled, depth_draw_never, shadows_disabled, skip_vertex_transform, fog_disabled;
uniform sampler2D noise_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
/** Smoke picks up a little of the light of the place. */
uniform vec3 air : source_color = vec3(0.10, 0.07, 0.06);
/** 0 with "Less flashing" on: fire is an ember glow, and nothing goes white. */
uniform float flash : hint_range(0.0, 1.0) = 1.0;
varying flat vec4 tint;
varying flat vec3 cus;

void vertex() {
	vec3 o = (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0)).xyz;
	float size = length(MODEL_MATRIX[0].xyz);
	cus = INSTANCE_CUSTOM.xyz;
	tint = COLOR;
	float w = cus.y * TAU + (cus.x > 2.5 && cus.x < 3.5 ? cus.z * (cus.y - 0.5) * 1.6 : 0.0);
	vec2 q = UV * 2.0 - 1.0;
	q = mat2(vec2(cos(w), sin(w)), vec2(-sin(w), cos(w))) * q;
	// Brought forward a little, so the hull behind it does not cut it flat.
	vec3 f = normalize(-o);
	float room = cus.x < 0.5 ? 1.9 : 1.25;
	o += f * min(size * 0.7, max(length(o) - 1.0, 0.0));
	VERTEX = o + vec3(q * size * room, 0.0);
	NORMAL = vec3(0.0, 0.0, 1.0);
	UV = (UV * 2.0 - 1.0) * room;
	// Too close to see past: let it go.
	tint.a *= smoothstep(0.4, 2.5, -o.z / max(size, 0.5) * 1.2);
	// Smoke thins out from close by, or it would hide the very ship one came to look at.
	if (cus.x > 2.5 && cus.x < 3.5) { tint.a *= mix(0.3, 1.0, smoothstep(5.0, 24.0, -o.z / max(size, 0.5))); }
}

void fragment() {
	float kind = cus.x, seed = cus.y, age = cus.z;
	float r = length(UV);
	vec3 c = vec3(0.0);
	float cover = 0.0;
	if (kind < 0.5) { // soft light
		float g = exp(-r * r * 3.2) * smoothstep(1.9, 1.1, r);
		c = tint.rgb * (g + 1.4 * exp(-r * r * 30.0)) * tint.a;
	} else if (kind < 1.5) { // a flash with ragged rays
		float an = atan(UV.y, UV.x + 1e-5) / TAU + 0.5; // the exact middle has no angle, and showed as a black dot
		float n1 = texture(noise_tex, vec2(an * 2.0 + seed * 3.0, seed)).g;
		float n2 = texture(noise_tex, vec2(an * 5.0 + seed * 5.0, seed + 0.37)).r;
		float ray = pow(clamp(n1 * 0.6 + n2 * 0.75, 0.0, 1.3), 4.0) * 1.5;
		float edge = min(0.16 + 0.85 * ray, 1.15);
		float body = smoothstep(edge, edge * 0.15, r) * smoothstep(1.15, 0.35, r);
		float core = exp(-r * r * 34.0);
		c = (tint.rgb * body + mix(tint.rgb, vec3(max(tint.r, tint.g)), 0.75) * core * 1.6) * tint.a;
	} else if (kind < 2.5) { // burning gas: white, then yellow, orange, red, gone
		vec2 u = UV * 0.16 + vec2(seed * 7.13, seed * 3.7);
		float w = texture(noise_tex, u * 0.8 - vec2(0.0, age * 0.03)).g - 0.5;
		float n = texture(noise_tex, u + w * 0.18).r * 0.6 + texture(noise_tex, u * 2.7 + w * 0.2).g * 0.4;
		float d = 1.0 - r * (0.92 + 0.25 * age) + (n - 0.5) * 1.7;
		float heat = d - age * 0.95;
		float body = smoothstep(0.0, 0.30, heat) * smoothstep(1.24, 0.75, r);
		vec3 k = mix(vec3(0.62, 0.05, 0.004), vec3(1.0, 0.34, 0.035), smoothstep(0.05, 0.38, heat));
		k = mix(k, vec3(1.0, 0.78, 0.36), smoothstep(0.38, 0.95, heat));
		c = k * dot(tint.rgb, vec3(0.45)) * body * tint.a * (1.25 - 0.8 * age);
		cover = body * 0.35 * tint.a;
	} else if (kind < 3.5) { // smoke
		vec2 u = UV * 0.13 + vec2(seed * 5.3, seed * 9.1);
		float w = texture(noise_tex, u * 0.7 + age * 0.02).g - 0.5;
		float n = texture(noise_tex, u + w * 0.25).r * 0.65 + texture(noise_tex, u * 2.3 + w * 0.2).g * 0.35;
		float d = smoothstep(0.02, 0.62, 1.0 - r + (n - 0.5) * 1.5) * smoothstep(1.24, 0.8, r);
		cover = d * tint.a * mix(0.6, 1.0, flash); // a dark cloud that opens over bright dust is a flash too
		c = (tint.rgb * (0.55 + 0.9 * n) + air * (0.4 + 0.6 * UV.y * 0.5)) * cover;
	} else { // a ring of pressure
		float n = texture(noise_tex, vec2(atan(UV.y, UV.x + 1e-5) / TAU * 2.0 + seed, 0.3 + seed)).g;
		float w = 0.025 + 0.06 * age;
		float g = exp(-pow((r - 0.86) / w, 2.0)) * (0.5 + 0.9 * n);
		c = tint.rgb * g * tint.a;
	}
	// Dimmed and held to a low ceiling: a blast is so far above white that a tenth of it is still white, and several lie on one another.
	if (flash < 0.5 && (kind < 2.5 || kind > 3.5)) {
		bool fire = kind > 1.5 && kind < 2.5;
		float most = fire ? 0.07 : 0.025;
		c *= fire ? 0.3 : 0.12;
		c *= most / (most + dot(c, vec3(0.2126, 0.7152, 0.0722)));
	}
	ALBEDO = c;
	ALPHA = clamp(cover, 0.0, 1.0);
	PREMUL_ALPHA_FACTOR = 1.0;
}
