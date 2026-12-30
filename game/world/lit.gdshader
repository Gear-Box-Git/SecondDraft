shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
// A lit square on the deck. The shape changes as well as the colour: fits = plain with a thin edge, does not fit = crossed bars.
instance uniform vec4 tint : source_color = vec4(0.3, 0.65, 1.0, 1.0);
instance uniform float cross_bars = 0.0;
instance uniform float strength = 0.6;
void fragment() {
	vec2 e = min(UV, 1.0 - UV);
	float edge = 1.0 - smoothstep(0.02, 0.045, min(e.x, e.y));
	float bars = smoothstep(0.42, 0.5, abs(fract((UV.x + UV.y) * 2.5) - 0.5) * 2.0 * 0.9);
	float a = strength * mix(0.75, 0.28 + 0.6 * bars, cross_bars) + edge * 0.5 * strength;
	ALBEDO = pow(tint.rgb, vec3(1.9)) * 1.1; // the tone mapper pales it again
	ALPHA = clamp(a, 0.0, 0.95) * tint.a;
}
