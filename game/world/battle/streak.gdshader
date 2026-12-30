// Every bright line in a battle in one draw: dashes, beams, missile trails, sparks. Each copy is a segment, not a transform:
// origin = where it starts, first column = to where it ends, second column = half width at each end and the kind of line.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, skip_vertex_transform, fog_disabled;
/** 0 with "Less flashing" on. */
uniform float flash : hint_range(0.0, 1.0) = 1.0;
varying vec2 at;
varying flat float kind;
varying flat float slim;
varying float along;
varying flat float len;
varying flat vec4 tint;

void vertex() {
	vec3 a = (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0)).xyz;
	vec3 d = (VIEW_MATRIX * vec4(MODEL_MATRIX[0].xyz, 0.0)).xyz;
	vec3 b = a + d;
	// A line may start behind the camera.
	const float near = -0.3;
	if (a.z > near && b.z < near) { a = mix(a, b, (a.z - near) / (a.z - b.z)); }
	else if (b.z > near && a.z < near) { b = mix(b, a, (b.z - near) / (b.z - a.z)); }
	kind = MODEL_MATRIX[1].z;
	// Close to the lens a dash stays a thin dash: never longer or wider than its share of the picture.
	float high = 2.0 / abs(PROJECTION_MATRIX[1][1]); // how much of the world fits in the picture's height, at one unit away
	if (kind < 0.5) {
		float far = max(-b.z, 0.5);
		a = b + (a - b) * min(1.0, 0.055 * high * far / max(length(b - a), 1e-4));
	}
	vec3 p = mix(a, b, UV.x);
	vec3 dir = b - a;
	len = length(dir);
	vec3 side = cross(dir, p);
	side = length(side) > 1e-5 ? normalize(side) : vec3(1.0, 0.0, 0.0);
	float w = mix(MODEL_MATRIX[1].x, MODEL_MATRIX[1].y, UV.x);
	float most = kind < 0.5 ? 0.0013 : (kind < 1.5 ? 0.0022 : (kind < 2.5 ? (w > 0.5 ? 0.009 : 0.0009) : 0.0016));
	w = min(w, most * high * max(-p.z, 0.1));
	// The soft edge needs room beyond the hard core.
	float room = kind < 0.5 ? 3.2 : (kind < 1.5 ? 4.5 : (kind < 2.5 ? 1.4 : 2.0));
	// Far lines keep a width of about a pixel and grow fainter instead of breaking up.
	float px = max(-p.z, 0.1) * 2.0 / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y);
	float least = px * (kind < 1.5 ? 1.15 : 0.65);
	float full = max(w, least);
	slim = clamp(w / full, 0.0, 1.0);
	slim = kind < 1.5 ? sqrt(slim) : slim;
	vec3 end = len > 1e-4 ? dir / len * full * (UV.x * 2.0 - 1.0) * (kind < 0.5 ? 1.5 : 0.0) : vec3(0.0);
	VERTEX = p + side * (UV.y * 2.0 - 1.0) * full * room + end;
	at = vec2(UV.x, (UV.y * 2.0 - 1.0) * room);
	along = UV.x * len / full;
	len = len / full;
	NORMAL = vec3(0.0, 0.0, 1.0);
	tint = COLOR;
	// A shot right past the lens would be a white plank across the picture.
	if (kind < 0.5) { tint.a *= smoothstep(4.0, 26.0, -p.z); }
}

void fragment() {
	float x = abs(at.y);
	vec3 c = tint.rgb;
	float a = tint.a * slim;
	if (kind < 0.5) { // a dash: hard white-hot bar with a tight halo
		float e = max(0.0, max(1.2 - along, along - len + 1.2)) ;
		float r = length(vec2(x, e));
		float core = 1.0 - smoothstep(0.75, 1.15, r);
		float halo = exp(-r * 1.25) * smoothstep(3.2, 2.0, r);
		c = mix(c, vec3(max(c.r, max(c.g, c.b))), 0.42 * core) * (core + halo * 0.55);
	} else if (kind < 1.5) { // a beam
		float core = 1.0 - smoothstep(0.35, 0.95, x);
		float halo = exp(-x * 1.15) * smoothstep(4.5, 2.5, x);
		c = mix(c, vec3(max(c.r, max(c.g, c.b))), 0.38 * core) * (core + halo * 0.6);
	} else if (kind < 2.5) { // a thin trail or a wide glow
		c *= smoothstep(1.4, 0.2, x);
	} else { // a spark
		c *= (exp(-x * x * 1.6)) * smoothstep(0.0, 0.5, at.x);
	}
	c *= a;
	// Dimmed and held low. Sparks and trails lie many deep over a blast, so each may add less than a shot, which must still be seen.
	if (flash < 0.5) {
		float most = kind < 1.5 ? 0.05 : 0.015;
		c *= 0.25;
		c *= most / (most + dot(c, vec3(0.2126, 0.7152, 0.0722)));
	}
	ALBEDO = c;
}
