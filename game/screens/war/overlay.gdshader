// Drawn over the whole picture: everything nobody of ours can see is hatched, and the edge of sight glows.
// Works out where each pixel meets the belt's plane, so the edge is sharp at any zoom.
shader_type canvas_item;
uniform mat4 cam;
uniform vec2 tan_half = vec2(0.5, 0.3);
/** x, z, radius of every circle of sight. */
uniform vec4 circles[64];
uniform int count = 0;
/** 0 never seen, 1 seen before. */
uniform sampler2D seen : filter_linear, repeat_disable;
uniform vec2 size = vec2(400.0, 300.0);
uniform vec3 edge : source_color = vec3(0.70, 0.84, 1.0);
uniform float strength = 1.0;
/** Pixels, x y w h: the columns of panels. Rocks sink into the dark round them, so nothing bright pokes out from behind words. */
uniform vec4 columns[2];
uniform vec2 view = vec2(1600.0, 900.0);

void fragment() {
	vec2 ndc = vec2(UV.x * 2.0 - 1.0, 1.0 - UV.y * 2.0);
	vec3 d = (cam * vec4(ndc * tan_half, -1.0, 0.0)).xyz;
	vec3 o = cam[3].xyz;
	float t = d.y < -0.001 ? -o.y / d.y : 1e5;
	vec2 p = (o + d * t).xz;
	float sd = 1e6;
	vec2 dir = vec2(1.0, 0.0);
	for (int i = 0; i < count; i++) {
		vec2 q = p - circles[i].xy;
		float l = length(q);
		if (l - circles[i].z < sd) { sd = l - circles[i].z; dir = q / max(l, 0.001); }
	}
	// How far one step across the screen moves along the way out of the circle: turns map units into pixels.
	float k = max(length(vec2(dot(dir, dFdx(p)), dot(dir, dFdy(p)))), 1e-4);
	float px = sd / k;
	float out_ = smoothstep(-1.0, 1.0, px);
	vec2 uv = p / size;
	float inside = step(0.0, uv.x) * step(uv.x, 1.0) * step(0.0, uv.y) * step(uv.y, 1.0);
	float known = texture(seen, clamp(uv, 0.0, 1.0)).r * inside;
	float s = fract((FRAGCOORD.x - FRAGCOORD.y) / 8.0);
	float stripe = smoothstep(0.0, 0.14, s) * smoothstep(0.62, 0.48, s);
	// Every line covers as much as the gap beside it, so the hatch lies as lightly over a pale rock as over black.
	float a = mix(0.50, 0.34, known) * out_ * strength;
	vec3 col = mix(vec3(0.004, 0.005, 0.010), vec3(0.105, 0.118, 0.145), stripe);
	// Inside, the plotting plane has a breath of blue.
	col = mix(vec3(0.03, 0.07, 0.17), col, out_);
	a = max(a, 0.07 * (1.0 - out_));
	for (int i = 0; i < 2; i++) {
		vec2 mid = columns[i].xy + columns[i].zw * 0.5;
		float off = length(max(abs(UV * view - mid) - columns[i].zw * 0.5, vec2(0.0)));
		float shade = 0.52 * smoothstep(110.0, 0.0, off) * step(1.0, columns[i].z);
		col = mix(col, vec3(0.004, 0.005, 0.010), shade * 0.8);
		a = max(a, shade);
	}
	// The line itself, with light spilling to both sides.
	float line = smoothstep(2.2, 0.8, abs(px));
	float glow = 0.42 * exp(-abs(px) / 6.0) + 0.10 * exp(-abs(px) / 26.0);
	float g = clamp(line + glow, 0.0, 1.0) * step(0.5, float(count));
	vec3 lc = mix(edge * 0.85, vec3(0.93, 0.97, 1.0), line * 0.6);
	COLOR = vec4(mix(col, lc, g / max(g + a * (1.0 - g), 0.001)), g + a * (1.0 - g));
}
