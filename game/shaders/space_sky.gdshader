// Deep space: stars, burning dust with depth, the front line between them, and a banded giant with its ring.
// Directions are world directions. The dust is a painted panorama, so this is cheap.
shader_type sky;

uniform sampler2D noise_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
group_uniforms stars;
uniform float star_amount : hint_range(0.0, 3.0) = 1.0;
uniform vec3 space_col : source_color = vec3(0.012, 0.016, 0.030);
group_uniforms dust;
/** A panorama from art/textures.py: colour (half strength) and cover. */
uniform sampler2D dust_tex : source_color, hint_default_transparent, filter_linear, repeat_enable;
uniform float dust_energy : hint_range(0.0, 4.0) = 1.0;
uniform float dust_cover : hint_range(0.0, 2.0) = 1.0;
uniform float dust_turn = 0.0; // radians round the vertical
uniform vec3 dust_tint = vec3(1.0); // pushes the brown towards red where a scene wants fire
uniform vec3 seed = vec3(3.1, 7.7, 1.3);
group_uniforms planet;
/** Angular radius in radians; 0 = no planet. */
uniform float planet_size : hint_range(0.0, 1.5) = 0.0;
uniform vec3 planet_dir = vec3(-0.5, -0.5, -1.0);
uniform vec3 planet_axis = vec3(0.25, 1.0, 0.15);
uniform vec3 sun_dir = vec3(0.4, 0.75, 0.5);
uniform vec3 band_a : source_color = vec3(0.50, 0.40, 0.29);
uniform vec3 band_b : source_color = vec3(0.22, 0.155, 0.105);
uniform vec3 band_c : source_color = vec3(0.66, 0.58, 0.46);
uniform float ring_inner = 1.45;
uniform float ring_outer = 2.35;
uniform float ring_alpha : hint_range(0.0, 1.0) = 0.75;

float h13(vec3 p) { p = fract(p * 0.1031); p += dot(p, p.zyx + 31.32); return fract((p.x + p.y) * p.z); }
vec3 h33(vec3 p) { p = fract(p * vec3(0.1031, 0.1030, 0.0973)); p += dot(p, p.yxz + 33.33); return fract((p.xxy + p.yxx) * p.zyx); }

float vnoise(vec3 p) {
	vec3 i = floor(p), f = fract(p);
	f = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	return mix(mix(mix(h13(i), h13(i + vec3(1, 0, 0)), f.x), mix(h13(i + vec3(0, 1, 0)), h13(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(h13(i + vec3(0, 0, 1)), h13(i + vec3(1, 0, 1)), f.x), mix(h13(i + vec3(0, 1, 1)), h13(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}
float fbm(vec3 p, int oct) {
	float a = 0.5, s = 0.0, n = 0.0;
	for (int i = 0; i < oct; i++) {
		s += a * vnoise(p); n += a; a *= 0.52;
		p = mat3(vec3(0.0, 1.6, 1.2), vec3(-1.6, 0.72, -0.96), vec3(-1.2, -0.96, 1.28)) * p + 7.1;
	}
	return s / n;
}

vec3 around(vec3 d, float s) {
	// the noise from all three sides, each only where it faces us, so nothing is ever stretched into streaks
	vec3 w = d * d; w *= w; w /= w.x + w.y + w.z;
	return texture(noise_tex, d.zy * s).rgb * w.x + texture(noise_tex, d.xz * s + 0.37).rgb * w.y + texture(noise_tex, d.xy * s + 0.71).rgb * w.z;
}

vec4 dust(vec3 d) {
	// the panorama is soft close to: torn wisps at two finer sizes carry the detail when a camera zooms in
	vec3 broad = around(d, 1.3) - 0.5, wisp = around(d.zxy, 6.1) - 0.5;
	d = normalize(d + broad.ggr * vec3(0.05, -0.05, 0.05) + wisp.grg * 0.011);
	float u = atan(d.x, -d.z) + dust_turn;
	vec4 t = textureLod(dust_tex, vec2(u / TAU + 0.5, acos(clamp(d.y, -1.0, 1.0)) / PI), 0.0);
	float g = 1.0 + 0.40 * (wisp.g + 0.6 * broad.g) + 0.14 * wisp.b;
	return vec4(t.rgb * dust_tint * 1.75 * dust_energy * g * g, clamp(t.a * dust_cover, 0.0, 1.0));
}

vec3 stars(vec3 d, float scale, float dens, float px) {
	vec3 a = abs(d);
	float mx = max(a.x, max(a.y, a.z));
	vec3 q = d / mx;
	vec2 uv; float face;
	if (mx == a.x) { uv = q.yz; face = d.x > 0.0 ? 0.0 : 1.0; }
	else if (mx == a.y) { uv = q.xz; face = d.y > 0.0 ? 2.0 : 3.0; }
	else { uv = q.xy; face = d.z > 0.0 ? 4.0 : 5.0; }
	vec2 g = uv * scale; vec2 i = floor(g), f = fract(g);
	vec3 r = h33(vec3(i, face * 17.0 + scale));
	if (r.z > dens) { return vec3(0.0); }
	vec2 c = 0.2 + 0.6 * r.xy;
	float b = pow(h13(vec3(i, face + 3.0)), 9.0);
	float dd = length(f - c) / scale / px; // stars keep their size on screen at any zoom
	float s = exp(-dd * dd / (0.55 + b * 2.6));
	vec3 tint = mix(vec3(1.0, 0.80, 0.62), vec3(0.68, 0.82, 1.0), h13(vec3(i, face + 9.0)));
	return tint * s * (0.10 + 3.2 * b);
}

vec4 planet(vec3 d) {
	// returns premultiplied colour and cover of ball and ring
	vec3 pd = normalize(planet_dir), ax = normalize(planet_axis), sun = normalize(sun_dir);
	float dist = 1.0 / sin(planet_size);
	vec3 o = -pd * dist;
	float b = dot(o, d), c = dot(o, o) - 1.0, disc = b * b - c;
	vec3 col = vec3(0.0); float al = 0.0; float t_ball = 1e9;
	float px = 0.0016 * dist;
	if (b < 0.0) {
		float miss = sqrt(max(dot(o, o) - b * b, 0.0));
		float cover = clamp((1.0 - miss) / px + 0.5, 0.0, 1.0);
		if (cover > 0.0) {
			t_ball = -b - sqrt(max(disc, 0.0));
			vec3 n = normalize(o + d * t_ball);
			float lat = dot(n, ax);
			vec3 e1 = normalize(cross(ax, vec3(0.31, 0.2, 0.9))), e2 = cross(ax, e1);
			vec3 np = vec3(dot(n, e1), lat, dot(n, e2));
			float w = fbm(np * vec3(2.2, 7.0, 2.2) + seed, 4) - 0.5;
			float w2 = fbm(np * vec3(5.0, 16.0, 5.0) + w * 3.0 + 9.0, 4) - 0.5;
			float l = lat + w * 0.075 + w2 * 0.028;
			float k1 = 0.5 + 0.5 * sin(l * 21.0 + 1.2 * sin(l * 9.0)), k2 = fbm(vec3(l * 13.0, 2.0, 5.0), 3), k3 = fbm(vec3(l * 44.0, 7.0, 1.0), 2);
			vec3 s = mix(band_a, band_b, smoothstep(0.38, 0.62, k2) * 0.9 + 0.1 * k1);
			s = mix(s, band_c, smoothstep(0.50, 0.72, k1 * 0.5 + k3 * 0.55) * 0.75);
			s *= 0.86 + 0.5 * w2 + 0.25 * k3;
			// one great oval storm
			vec2 st = (vec2(dot(n, e1) - 0.35, l + 0.28)) / vec2(0.22, 0.085);
			float q = length(st + vec2(w, w2) * 0.9);
			s = mix(s, mix(band_c, band_b, 0.5 + 0.5 * sin(q * 9.0)), smoothstep(1.15, 0.7, q) * 0.7 * step(0.0, dot(n, e2) * sign(dot(-pd, e2))));
			float nl = dot(n, sun);
			float day = smoothstep(-0.12, 0.55, nl) * (0.35 + 0.65 * clamp(nl, 0.0, 1.0));
			// the ring's shadow
			float den = dot(sun, ax);
			if (abs(den) > 0.02 && ring_alpha > 0.0) {
				float tr = -dot(n, ax) / den;
				if (tr > 0.0) { float rr = length(n + sun * tr); day *= 1.0 - 0.7 * ring_alpha * smoothstep(ring_inner - 0.03, ring_inner + 0.03, rr) * smoothstep(ring_outer + 0.05, ring_outer - 0.05, rr); }
			}
			float rim = pow(1.0 - clamp(dot(n, -d), 0.0, 1.0), 3.0);
			col = s * day * 1.15 + mix(band_c, vec3(0.6, 0.75, 1.0), 0.4) * rim * smoothstep(-0.15, 0.6, nl) * 0.55;
			col *= cover; al = cover;
		}
		if (cover < 1.0) { // the air's glow carries on under the soft rim
			float halo = (1.0 - cover) * exp(-max(miss - 1.0, 0.0) * 38.0) * smoothstep(-0.2, 0.8, dot(normalize(o - d * b), sun));
			col += mix(band_c, vec3(0.6, 0.75, 1.0), 0.5) * halo * 0.22;
		}
	}
	float dn = dot(d, ax);
	if (ring_alpha > 0.0 && abs(dn) > 1e-4) {
		float t = -dot(o, ax) / dn;
		if (t > 0.0 && (al < 0.5 || t < t_ball)) {
			vec3 h = o + d * t; float r = length(h);
			float x = (r - ring_inner) / (ring_outer - ring_inner);
			if (x > 0.0 && x < 1.0) {
				float n1 = texture(noise_tex, vec2(x * 1.7, 0.31)).r, n2 = texture(noise_tex, vec2(x * 7.0, 0.77)).g;
				float dens = smoothstep(0.0, 0.05, x) * smoothstep(1.0, 0.94, x) * (0.35 + 0.9 * n1) * (0.55 + 0.75 * n2);
				dens *= 1.0 - 0.92 * smoothstep(0.018, 0.008, abs(x - 0.63)) - 0.6 * smoothstep(0.010, 0.004, abs(x - 0.33));
				float sh = 1.0;
				float bb = dot(h, sun); if (bb < 0.0) { sh = smoothstep(0.97, 1.04, length(h - sun * bb)); }
				float a2 = clamp(dens * ring_alpha, 0.0, 1.0);
				vec3 rc = mix(band_b, band_c, 0.35 + 0.6 * n2) * (0.25 + 0.75 * abs(dot(sun, ax))) * mix(0.03, 1.0, sh) * 1.15;
				col = mix(col, rc, a2); al = max(al, a2);
			}
		}
	}
	return vec4(col, al);
}

void sky() {
	vec4 du = dust(EYEDIR);
	vec3 m = abs(EYEDIR);
	float milky = dot(vec3(texture(noise_tex, EYEDIR.zy * 0.23).r, texture(noise_tex, EYEDIR.xz * 0.23).r, texture(noise_tex, EYEDIR.xy * 0.23).r), m * m);
	vec3 c = space_col * (0.35 + 1.2 * smoothstep(0.35, 0.8, milky));
	if (star_amount > 0.0 && !AT_CUBEMAP_PASS) {
		float px = max(length(dFdx(EYEDIR)), 1e-5);
		vec3 s = stars(EYEDIR, 30.0, 0.34, px) + stars(EYEDIR, 67.0, 0.36, px) * 0.7 + stars(EYEDIR, 150.0, 0.45 * smoothstep(0.3, 0.75, milky), px) * 0.5;
		c += s * star_amount * (1.0 - du.a * 0.92);
	}
	c = mix(c, du.rgb, du.a);
	if (planet_size > 0.0) {
		vec4 p = planet(EYEDIR);
		// the front line's dust drifts across the planet too
		vec3 over = mix(p.rgb, p.rgb * 0.35 + du.rgb * 0.75 * p.a, du.a * 0.55);
		c = c * (1.0 - p.a) + over;
	}
	COLOR = c;
}
