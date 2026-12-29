// What lies under the belt: black space on the cold side, burning dust on Ember's side and in every bank of dust.
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never, blend_mix;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform vec2 size = vec2(400.0, 300.0);
/** 1 when Ember holds the right, -1 when it holds the left. */
uniform float ember_side = 1.0;
/** x, z, radius, kind: 1 dust, 2 ice, 3 the planet's glow. */
uniform vec4 zones[16];
uniform int count = 0;
varying vec2 at;

void vertex() { at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz; }

float n(vec2 p, int c) { return c == 0 ? texture(noise_tex, p).r : texture(noise_tex, p).g; }

void fragment() {
	vec2 p = at / 400.0;
	vec2 w = vec2(n(p * 0.55 + TIME * 0.0004, 1), n(p * 0.55 + 0.37, 1)) - 0.5;
	float a = n(p * 0.42 + w * 0.22, 0);
	float b = n(p * 1.15 + w * 0.40 + 0.21, 1);
	float c = n(p * 3.6 + w * 0.8, 0);
	float cloud = a * 0.58 + b * 0.30 + c * 0.14;
	float x = (at.x / size.x - 0.5) * ember_side;
	float front = smoothstep(-0.02, 0.62, x + (a - 0.5) * 0.75 + (b - 0.5) * 0.28);
	float ice = 0.0, air = 0.0;
	for (int i = 0; i < count; i++) {
		float d = length(at - zones[i].xy) / zones[i].z;
		float m = smoothstep(1.12, 0.45, d + (b - 0.5) * 0.65 + (c - 0.5) * 0.2);
		if (zones[i].w < 1.5) { front = max(front, m); }
		else if (zones[i].w < 2.5) { ice = max(ice, m); }
		else { air = max(air, m); }
	}
	float d = clamp(front * smoothstep(0.30, 0.66, cloud + front * 0.13), 0.0, 1.0);
	float heat = smoothstep(0.44, 0.80, cloud + (b - 0.5) * 0.5) * d;
	vec3 col = mix(vec3(0.030, 0.006, 0.002), vec3(0.30, 0.055, 0.008), smoothstep(0.1, 0.8, d));
	col = mix(col, vec3(0.95, 0.26, 0.035), heat * heat);
	col += vec3(1.0, 0.50, 0.14) * pow(heat, 5.0) * 0.55;
	float cold = smoothstep(0.35, 0.8, a * 0.6 + b * 0.4) * (1.0 - front);
	vec3 blue = vec3(0.012, 0.022, 0.050) * (0.4 + cold);
	blue += vec3(0.05, 0.13, 0.20) * ice * (0.35 + cloud) + vec3(0.16, 0.12, 0.08) * air * cloud * 0.7;
	ALBEDO = mix(blue, col, d);
	ALPHA = clamp(d * 0.96 + (0.30 * cold + 0.55 * ice + 0.4 * air) * (1.0 - d), 0.0, 1.0);
}
