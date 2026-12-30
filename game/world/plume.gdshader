shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
// An engine's exhaust: a bright core that thins out behind. UV.y runs from the nozzle (0) to the tip (1).
instance uniform float thrust : hint_range(0.0, 1.5) = 0.7;
instance uniform float ember : hint_range(0.0, 1.0) = 0.0;
instance uniform float seed = 0.0;
varying float along;

void vertex() {
	along = UV.y;
	// Longer when it pushes harder, and never quite steady.
	float shiver = 1.0 + 0.05 * sin(TIME * 31.0 + seed * 7.0) + 0.04 * sin(TIME * 53.0 + seed * 3.0);
	VERTEX.x *= (0.25 + 0.75 * thrust) * shiver;
}
void fragment() {
	float face = clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0);
	float core = pow(face, 2.2);
	float fade = pow(max(1.0 - along, 0.0), 2.4) * smoothstep(0.0, 0.03, along);
	vec3 cool = mix(vec3(0.10, 0.32, 1.0), vec3(0.75, 0.9, 1.0), core * fade);
	vec3 warm = mix(vec3(1.0, 0.24, 0.03), vec3(1.0, 0.82, 0.5), core * fade);
	ALBEDO = mix(cool, warm, ember) * core * fade * thrust * 1.7;
}
