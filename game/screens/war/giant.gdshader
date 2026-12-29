// The limb of the gas giant under the edge of the belt.
shader_type spatial;
render_mode unshaded, shadows_disabled;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
varying vec3 n;
void vertex() { n = NORMAL; }
void fragment() {
	float w = texture(noise_tex, n.xz * 0.6).r - 0.5, w2 = texture(noise_tex, n.xz * 2.1 + w).g - 0.5;
	float l = n.z * 1.0 + n.x * 0.25 + w * 0.06 + w2 * 0.02;
	float k = texture(noise_tex, vec2(l * 1.3, 0.31)).r, k2 = texture(noise_tex, vec2(l * 4.0, 0.7)).g;
	vec3 c = mix(vec3(0.33, 0.24, 0.16), vec3(0.13, 0.085, 0.055), smoothstep(0.35, 0.65, k));
	c = mix(c, vec3(0.50, 0.42, 0.31), smoothstep(0.55, 0.8, k2) * 0.6) * (0.85 + w2 * 0.7);
	float f = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float day = clamp(dot(n, normalize(vec3(-0.5, 0.7, -0.4))) * 0.9 + 0.12, 0.0, 1.0);
	ALBEDO = c * day * 0.62 + vec3(0.30, 0.42, 0.60) * pow(f, 4.0) * day;
}
