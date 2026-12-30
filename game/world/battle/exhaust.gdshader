// All exhausts of a battle in one draw. INSTANCE_CUSTOM = thrust, ember, seed. UV.y runs from the nozzle to the tip.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
varying float along;
varying flat vec3 cus;

void vertex() {
	along = UV.y;
	cus = INSTANCE_CUSTOM.xyz;
	float shiver = 1.0 + 0.05 * sin(TIME * 31.0 + cus.z * 40.0) + 0.04 * sin(TIME * 53.0 + cus.z * 17.0);
	VERTEX.x *= (0.12 + 0.95 * cus.x) * shiver;
	VERTEX.yz *= 0.8 + 0.25 * cus.x;
}
void fragment() {
	float face = clamp(abs(dot(normalize(NORMAL + vec3(1e-5)), normalize(VIEW))), 0.0, 1.0);
	float core = pow(face, 2.0);
	float fade = pow(max(1.0 - along, 0.0), 2.0) * smoothstep(0.0, 0.02, along);
	float hot = core * pow(max(1.0 - along, 0.0), 3.5);
	vec3 cool = mix(vec3(0.07, 0.26, 1.0), vec3(0.80, 0.93, 1.0), hot);
	vec3 warm = mix(vec3(1.0, 0.24, 0.02), vec3(1.0, 0.84, 0.48), hot);
	ALBEDO = mix(cool, warm, cus.y) * (core * fade * 1.5 + hot * 1.6) * smoothstep(0.0, 0.25, cus.x);
}
