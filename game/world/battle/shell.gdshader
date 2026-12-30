// A flash on a shield: a patch that lies on the ship's shield ellipsoid round the place that was struck.
// Colour alpha = how wide (radians); INSTANCE_CUSTOM = where on the unit sphere, and age 0..1.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform float flash : hint_range(0.0, 1.0) = 1.0;
varying vec2 at;
varying flat vec4 tint;
varying flat float age;
varying flat float wide;

void vertex() {
	vec3 n = normalize(INSTANCE_CUSTOM.xyz + vec3(1e-4, 0.0, 0.0));
	age = INSTANCE_CUSTOM.w;
	wide = COLOR.a;
	tint = COLOR;
	vec3 t1 = normalize(cross(n, abs(n.y) < 0.9 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0)));
	vec3 t2 = cross(n, t1);
	vec2 q = UV * 2.0 - 1.0;
	float r = length(q);
	float g = r * wide;
	vec2 d = r > 1e-4 ? q / r : vec2(1.0, 0.0);
	VERTEX = n * cos(g) + (t1 * d.x + t2 * d.y) * sin(g);
	NORMAL = VERTEX;
	at = q;
}
float hexes(vec2 p) {
	vec2 s = vec2(1.0, 1.7320508);
	vec2 a = mod(p, s) - s * 0.5, b = mod(p - s * 0.5, s) - s * 0.5;
	vec2 g = dot(a, a) < dot(b, b) ? a : b;
	g = abs(g);
	return 0.5 - max(g.x, dot(g, normalize(s)));
}
void fragment() {
	float r = length(at);
	if (r > 1.0) { discard; }
	float a = clamp(age, 0.0, 1.0);
	float edge = smoothstep(1.0, 0.55, r);
	float h = hexes(at * wide * 13.0);
	float line = smoothstep(0.075, 0.02, h);
	float wave = exp(-pow((r - a * 1.1) / 0.16, 2.0));
	float spot = exp(-r * r * 9.0) * pow(1.0 - a, 3.0);
	float face = 1.0 - abs(dot(normalize(NORMAL + vec3(1e-5)), normalize(VIEW)));
	float k = (line * (0.35 + 1.3 * wave) + wave * 0.35 + spot * 1.7 + 0.10) * edge * pow(1.0 - a, 1.6) * (0.65 + 0.9 * face);
	ALBEDO = tint.rgb * k * 1.7;
	if (flash < 0.5) { ALBEDO *= 0.3; ALBEDO *= 0.05 / (0.05 + dot(ALBEDO, vec3(0.2126, 0.7152, 0.0722))); }
}
