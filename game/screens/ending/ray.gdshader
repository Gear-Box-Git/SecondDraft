// The searchlight's ray: thin, brighter at the lamp, soft at its edges.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec3 tint : source_color = vec3(0.55, 0.72, 1.0);
void fragment() {
	float edge = pow(abs(dot(normalize(NORMAL), normalize(VIEW))), 2.2);
	float along = pow(1.0 - UV.y * 2.0 * step(UV.y, 0.5), 1.4);
	ALBEDO = tint * edge * along * 0.16;
}
