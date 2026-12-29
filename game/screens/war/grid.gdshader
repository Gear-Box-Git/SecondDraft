// The plane ships are plotted on: thin lines, a little brighter inside the chart, with the chart's own border.
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never, blend_add;
uniform vec2 size = vec2(400.0, 300.0);
uniform vec3 tint : source_color = vec3(0.42, 0.56, 0.78);
uniform float cell = 25.0;
varying vec2 at;

void vertex() { at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz; }

float lines(vec2 p, float w) {
	vec2 f = fwidth(p);
	vec2 g = abs(fract(p - 0.5) - 0.5) / max(f, vec2(1e-5));
	vec2 l = smoothstep(vec2(w + 0.6), vec2(w - 0.4), g) * clamp(0.30 / max(f, vec2(1e-5)), 0.0, 1.0);
	return max(l.x, l.y);
}

void fragment() {
	vec2 q = min(at, size - at);
	float inside = smoothstep(-0.5, 0.5, min(q.x, q.y));
	vec2 over = max(-min(q, vec2(0.0)), vec2(0.0));
	float far = exp(-length(over) / 90.0);
	float g = lines(at / cell, 0.55) * mix(0.10 * far, 0.24, inside);
	float e = abs(min(q.x, q.y)) / max(fwidth(min(q.x, q.y)), 1e-5);
	float along = step(-1.0, max(q.x, q.y) - max(-min(q.x, q.y), 0.0));
	g += smoothstep(1.8, 0.6, e) * 0.35 * along * step(-2.0, min(q.x, q.y));
	ALBEDO = tint;
	ALPHA = g;
}
