// A soft bank of dust on a quad that turns to the camera. A few of these near the action give the nebula depth.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, blend_mix;
uniform sampler2D noise_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform vec3 hot : source_color = vec3(1.0, 0.42, 0.09);
uniform vec3 dark : source_color = vec3(0.16, 0.026, 0.006);
uniform float density : hint_range(0.0, 1.0) = 0.5;
uniform float soft = 6.0;
instance uniform float seed = 0.0;

void vertex() {
	mat4 m = mat4(INV_VIEW_MATRIX[0] * length(MODEL_MATRIX[0].xyz), INV_VIEW_MATRIX[1] * length(MODEL_MATRIX[1].xyz), INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = VIEW_MATRIX * m;
}
void fragment() {
	vec2 u = UV - 0.5;
	vec2 s = UV * 0.55 + vec2(seed * 0.37, seed * 0.71) + TIME * 0.0015;
	float w = texture(noise_tex, s * 0.6).g - 0.5;
	float a = texture(noise_tex, s + w * 0.22).r, b = texture(noise_tex, s * 2.3 + w * 0.3).g;
	float d = smoothstep(0.50, 0.12, length(u) + (a - 0.5) * 0.30) * smoothstep(0.25, 0.85, a * 0.65 + b * 0.45);
	float z = texture(depth_tex, SCREEN_UV).r;
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, z, 1.0);
	float gap = -v.z / v.w + VERTEX.z;
	d *= clamp(gap / soft, 0.0, 1.0) * clamp((-VERTEX.z - 2.0) / 12.0, 0.0, 1.0);
	ALBEDO = mix(dark, hot, smoothstep(0.35, 0.85, a * 0.5 + b * 0.55));
	ALPHA = d * density;
}
