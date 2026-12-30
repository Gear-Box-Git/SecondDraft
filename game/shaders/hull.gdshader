// Ship plating: hulls, outside parts, small craft and bases. One mesh serves both sides; `ember` swaps the livery.
shader_type spatial;
render_mode cull_disabled;
#include "classes.gdshaderinc"

/** 0 = Halyard white, 1 = Ember black. */
uniform float ember : hint_range(0.0, 1.0) = 0.0;
uniform vec3 accent : source_color = vec3(0.0, 0.0, 0.0); // black = the livery's own accent
uniform float plate_size = 8.0;
uniform float relief : hint_range(0.0, 2.0) = 1.0;

// Per ship or per part, no need for a new material:
instance uniform float power : hint_range(0.0, 1.0) = 1.0;
instance uniform float thrust : hint_range(0.0, 1.0) = 0.7;
instance uniform float wear : hint_range(0.0, 1.0) = 0.4;
instance uniform float scorch : hint_range(0.0, 1.0) = 0.0;
instance uniform float fade : hint_range(0.0, 1.0) = 0.0;
instance uniform vec4 mark = vec4(0.0); // rgb glow, a amount: selection, fits / does not fit

// Breaches, ship-local: xyz centre, w radius. heat: 1 just torn, 0 cold.
uniform int hole_count : hint_range(0, 12) = 0;
uniform vec4 holes[12];
uniform float hole_heat[12];

// Cutaway: everything with dot(p, cut_normal) > cut_offset is removed.
uniform vec3 cut_normal = vec3(0.0, 0.0, 0.0);
uniform float cut_offset = 100.0;
uniform vec3 cut_edge : source_color = vec3(1.0, 0.62, 0.18);

varying vec3 lp;
varying vec3 ln;
varying flat int cls;

void vertex() {
	cls = int(COLOR.r * 32.0);
	vec3 p = VERTEX;
	for (int i = 0; i < hole_count; i++) {
		vec3 d = p - holes[i].xyz;
		float r = holes[i].w;
		float q = length(d) / max(r, 0.01);
		if (q < 1.7) {
			// plates near a breach are blown open, each by its own amount
			float k = (1.0 - smoothstep(0.75, 1.7, q)) * r;
			float a = fract(COLOR.a * 7.3 + 0.13);
			p += NORMAL * k * (0.03 + 0.34 * a * a) + normalize(d + 1e-4) * k * 0.10 * a;
		}
	}
	VERTEX = p;
	lp = p;
	ln = NORMAL;
}

float hash12(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

vec4 noise3(vec3 p, vec3 n) {
	vec3 a = abs(n);
	vec2 q = a.x > a.y && a.x > a.z ? p.zy : (a.y > a.z ? p.xz : p.xy);
	return texture(noise_tex, q);
}

float tear_wave(float a, float k, float id) {
	// sharp teeth of uneven length round the hole, 0..1
	float x = fract(a) * k; float i = floor(x), f = fract(x);
	float h0 = fract(sin(mod(i, k) * 12.99 + id * 7.1) * 43758.5), h1 = fract(sin(mod(i + 1.0, k) * 12.99 + id * 7.1) * 43758.5);
	return mix(h0, h1, f);
}

void fragment() {
	float rnd = COLOR.a;
	vec3 lnn = normalize(ln);
	if (fade > 0.001 && hash12(floor(FRAGCOORD.xy)) < fade) { discard; }
	float cd = -1e3;
	if (dot(cut_normal, cut_normal) > 0.01) {
		cd = dot(lp, cut_normal) - cut_offset;
		if (cd > 0.0) { discard; }
	}
	// ---- breaches
	float rim = 0.0, burn = 0.0, hot = 0.0;
	if (hole_count > 0) {
		bool skin = cls == C_STRUCT || cls == C_STEEL;
		float grit = noise3(lp * 0.55, lnn).g - 0.5;
		for (int i = 0; i < hole_count; i++) {
			float r = max(holes[i].w, 0.01);
			vec3 o = lp - holes[i].xyz;
			if (dot(o, o) > r * r * 7.0) { continue; }
			// the shot came in along `ax`: every layer tears along the same ragged star, inner layers a little less
			vec3 ax = normalize(vec3(0.0, holes[i].y, holes[i].z) + vec3(1e-3, 1e-3, 0.0));
			float along = dot(o, ax);
			vec3 q = o - ax * along;
			vec3 s1 = normalize(cross(ax, vec3(1.0, 0.02, 0.01))), s2 = cross(ax, s1);
			float an = atan(dot(q, s1), dot(q, s2)) / TAU + float(i) * 0.317 + holes[i].x * 0.1;
			float j1 = tear_wave(an, 9.0, float(i)), j2 = tear_wave(an, 23.0, float(i) + 5.0);
			float edge_r = 0.62 + 0.72 * j1 * j1 + 0.26 * j2 + grit * 0.10 + (skin ? -0.09 : (rnd - 0.5) * 0.22);
			float e = max(length(q) / r, abs(along) / (r * 1.6 + 0.8)) / edge_r;
			if (e < 1.0) { discard; }
			float w = (e - 1.0) * r;
			rim = max(rim, 1.0 - smoothstep(0.03, 0.11, w));
			// only parts of the lip still glow, and unevenly: a line all the way round would look drawn
			float ember_lip = smoothstep(0.30, 0.80, tear_wave(an + 0.13, 7.0, float(i) + 9.0) + grit * 0.7);
			hot = max(hot, exp(-w / (0.035 + 0.11 * ember_lip)) * hole_heat[i] * (0.25 + 0.85 * ember_lip));
			// soot, thick at the lip and thrown out in streaks
			float streak = tear_wave(an + 0.4, 31.0, float(i) + 3.0) * 0.6 + tear_wave(an, 13.0, float(i) + 2.0) * 0.4;
			burn = max(burn, 1.0 - smoothstep(0.0, (0.5 + 0.7 * r) * (0.45 + 0.9 * streak), w + grit * 0.4));
		}
	}
	bool inside = !FRONT_FACING;
	int c = inside ? C_STRUCT : cls;
	vec2 uv = UV / plate_size;
	float tone = texture(tone_tex, uv).r;
	vec4 orm = texture(orm_tex, uv);
	vec4 big = noise3(lp * 0.037 + vec3(rnd * 0.05), lnn);
	vec4 mid = noise3(lp * 0.31, lnn);
	vec4 k0 = K_COOL[c];
	vec3 alb = k0.rgb;
	float rough = k0.a;
	float metal = K_METAL[c];
	float plate = K_PLATE[c];
	bool paint = c == C_PAINT || c == C_PAINT2 || c == C_WINWALL;
	// Halyard: chipped paint shows pale primer, not mirror-bright metal, which would pick up the orange of the dust
	vec3 metal_col = vec3(0.36, 0.375, 0.40);
	float bright = 0.22;
	if (ember < 0.5) {
		if (c == C_PAINT) { alb = vec3(0.560, 0.585, 0.620); }
		else if (c == C_PAINT2) { alb = vec3(0.215, 0.238, 0.275); }
		else if (c == C_STRUCT) { alb = vec3(0.020, 0.023, 0.029); metal = 0.1; }
		else if (c == C_STEEL) { alb = vec3(0.30, 0.315, 0.34); metal = 0.35; }
		else if (c == 5) { alb = vec3(0.070, 0.077, 0.090); metal = 0.3; }
	}
	if (ember > 0.5) {
		bright = 0.55;
		if (paint) {
			alb = (c == C_PAINT ? vec3(0.052, 0.047, 0.045) : (c == C_PAINT2 ? vec3(0.090, 0.078, 0.070) : vec3(0.050, 0.044, 0.041)));
			rough = c == C_PAINT ? 0.46 : 0.52;
			metal = 0.35;
			metal_col = vec3(0.17, 0.125, 0.092);
		} else if (c == C_ACCENT) {
			alb = vec3(0.42, 0.085, 0.012);
		} else if (c == 18) {
			alb = vec3(0.30, 0.060, 0.012);
		} else if (c == C_STEEL) {
			alb = vec3(0.17, 0.145, 0.125);
		} else if (c == 5) {
			alb = vec3(0.075, 0.066, 0.060);
		} else if (c == C_STRUCT) {
			alb = vec3(0.026, 0.020, 0.017);
		}
	}
	if (c == C_ACCENT && dot(accent, accent) > 0.0001) { alb = accent; }
	float ao = COLOR.b;
	// ---- the belly is painted darker, so a ship reads long and low and top from bottom is plain
	if (paint) { alb *= mix(0.42, 1.0, smoothstep(-0.95, -0.15, lnn.y)) * mix(1.0, 1.10, smoothstep(0.3, 0.9, lnn.y)); }
	// ---- tone, plate to plate and in broad weathered clouds
	float t = mix(1.0, 0.18 + 1.64 * tone, plate);
	t *= mix(1.0, 0.80 + 0.40 * rnd, min(1.0, plate + 0.2));
	t *= 0.80 + 0.40 * big.r;
	alb *= t;
	// ---- grime: in corners, under seams, in runs
	float grime = clamp((1.0 - ao) * 0.75 + orm.a * 0.55 + (big.g - 0.55) * 0.8, 0.0, 1.0) * (0.35 + 0.9 * wear) * min(1.0, plate + 0.3);
	vec3 dirt = ember > 0.5 ? vec3(0.030, 0.020, 0.014) : vec3(0.085, 0.088, 0.095);
	alb = mix(alb, dirt, grime * 0.62);
	rough = clamp(rough + (orm.g - 0.5) * 0.55 * max(plate, 0.4) + grime * 0.18, 0.05, 1.0);
	// ---- bare metal on edges and in chips
	float edge = COLOR.g * K_WEAR[c];
	float worn = smoothstep(0.78 - wear * 0.62, 1.0 - wear * 0.45, edge * (0.45 + 0.75 * mid.b) + 0.12 * (mid.g - 0.5) * edge);
	float chip = orm.b * K_WEAR[c] * plate * smoothstep(0.15, 0.9, wear + big.g * 0.35);
	worn = clamp(max(worn, chip * 0.8), 0.0, 1.0) * (inside ? 0.0 : 1.0);
	alb = mix(alb, metal_col, worn * 0.85);
	metal = mix(metal, bright, worn);
	rough = mix(rough, 0.34, worn * 0.8);
	alb += alb * edge * 0.22; // a chamfer always catches a little more light
	// ---- engine bells take heat colours towards the lip
	if (c == C_BELL) {
		alb *= mix(vec3(0.80, 0.68, 0.60), vec3(0.58, 0.66, 0.86), mid.g);
		if (ember < 0.5) { metal = 0.45; alb *= vec3(0.80, 0.90, 1.05); }
	}
	// ---- lights
	vec3 glow = inside ? vec3(0.0) : K_GLOW[c];
	float flick = power < 0.98 && power > 0.02 ? 0.55 + 0.45 * step(0.35, fract(sin(floor(TIME * 13.0) + rnd * 91.0) * 437.5)) : 1.0;
	float pw = power * flick;
	if (c == C_WINWALL && !inside) {
		vec4 win = texture(window_tex, UV / 4.0);
		alb *= mix(0.12, 1.0, win.b);
		rough = mix(0.15, rough, win.b);
		glow = win.r * win.g * (ember > 0.5 ? vec3(4.2, 1.35, 0.22) : vec3(2.7, 1.80, 0.90)) * 2.0;
	}
	if (ember > 0.5) {
		if (c == C_WINDOW) { glow = vec3(5.0, 1.55, 0.25); }
		else if (c == C_LAMP || c == 12) { glow = vec3(4.6, 1.75, 0.35); }
		else if (c == C_ENGINE) { glow = vec3(7.0, 2.7, 0.55); }
		else if (c == 14) { glow = vec3(4.4, 1.5, 0.3); }
		// furnace light leaking through the deepest seams
		else if (c == C_STRUCT && !inside) {
			float f = smoothstep(0.52, 0.74, big.r + (mid.r - 0.5) * 0.35);
			glow = vec3(2.6, 0.62, 0.07) * f * (0.45 + 0.55 * mid.g);
		}
	}
	if (c == C_WINDOW) { glow *= 0.55 + 0.75 * rnd; }
	if (c == C_ENGINE) { pw = thrust * mix(0.12, 1.9, COLOR.b * COLOR.b); }
	if (c == C_BELL || c == 30) {
		glow = (ember > 0.5 ? vec3(2.4, 0.7, 0.10) : vec3(0.35, 0.75, 1.9)) * thrust * (c == 30 ? COLOR.g * COLOR.g * 1.6 : 0.0);
		pw = 1.0;
	}
	// ---- scorch marks and breach heat
	float sc = clamp(max(burn, smoothstep(1.0 - scorch, 1.35 - scorch * 0.6, big.g + mid.r * 0.35) * step(0.001, scorch)), 0.0, 1.0);
	alb = mix(alb, vec3(0.014, 0.012, 0.011), sc * 0.90);
	rough = mix(rough, 0.92, sc * 0.8);
	metal = mix(metal, 0.1, sc);
	glow *= 1.0 - sc * 0.8;
	// the torn lip itself: bare, bright, bent metal
	float lip = rim * (inside ? 0.4 : 1.0);
	alb = mix(alb, vec3(0.30, 0.295, 0.29) * (0.5 + mid.b), lip * 0.8);
	rough = mix(rough, 0.38, lip * 0.7);
	vec3 heatc = mix(vec3(0.9, 0.06, 0.0), mix(vec3(3.0, 0.50, 0.035), vec3(6.0, 2.2, 0.45), smoothstep(0.65, 1.0, hot)), smoothstep(0.12, 0.6, hot));
	vec3 em = glow * pw + heatc * smoothstep(0.03, 0.5, hot) * hot * 1.4;
	if (inside && (hole_count > 0 || cd > -1e2)) {
		// the back of the plating catches the light of the rooms, so a hole looks into a ship and not into the dark
		// frames every half square, stringers between them, lagging and shadow in the bays
		float fr = abs(fract(lp.x * 2.0) - 0.5) * 2.0, st = abs(fract((abs(lnn.y) > 0.7 ? lp.z : lp.y) * 3.0) - 0.5) * 2.0;
		float frame_ = smoothstep(0.74, 0.80, fr), bay = max(frame_, smoothstep(0.80, 0.88, st) * 0.6);
		alb = mix(vec3(0.050, 0.046, 0.044) * (0.4 + 1.2 * mid.g), vec3(0.19, 0.175, 0.16), bay) * (1.0 - 0.75 * burn) * (0.6 + 0.8 * tone);
		em += alb * vec3(1.0, 0.62, 0.32) * (0.06 + 0.50 * power) * (0.3 + 0.7 * ao) * (0.35 + 0.9 * big.r);
	}
	if (cd > -0.05) { em += cut_edge * 2.0; }
	em += mark.rgb * mark.a * (0.25 + 1.6 * pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0));
	ALBEDO = alb;
	METALLIC = metal;
	ROUGHNESS = rough;
	SPECULAR = 0.5;
	EMISSION = em;
	AO = mix(1.0, ao, 0.9) * mix(1.0, orm.r, plate * 0.7);
	AO_LIGHT_AFFECT = 0.35;
	vec2 sl = slope_of(texture(normal_tex, uv).xyz) * plate * relief * (inside ? 0.4 : 1.0);
	sl += (vec2(mid.b, noise3(lp * 0.31 + vec3(0.37), lnn).b) - 0.5) * (0.05 + 0.25 * sc);
	NORMAL = bump(NORMAL, VERTEX, UV, sl);
}

void light() {
	// The usual rough-metal light, with one difference: far-off warm light (the dust) barely tints Halyard white and
	// never glints on it, so the two sides stay cold white and furnace orange. Fires and blasts close by light both alike.
	vec3 lc = LIGHT_COLOR;
	float glint = 1.0;
	if (ember < 0.5 && LIGHT_IS_DIRECTIONAL) {
		float warm = clamp((lc.r - lc.b) / max(max(lc.r, lc.b), 1e-4) * 1.4, 0.0, 1.0);
		float grey = dot(lc, vec3(0.30, 0.55, 0.15));
		lc = mix(lc, mix(vec3(0.92, 0.96, 1.05) * grey, lc, 0.26) * 0.55, warm);
		glint = 1.0 - warm;
	}
	float nl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	if (nl > 0.0) {
		vec3 h = normalize(LIGHT + VIEW);
		float nh = clamp(dot(NORMAL, h), 0.0, 1.0), nv = max(dot(NORMAL, VIEW), 1e-3), lh = clamp(dot(LIGHT, h), 0.0, 1.0);
		float a = max(ROUGHNESS * ROUGHNESS, 0.01), a2 = a * a;
		float d = nh * nh * (a2 - 1.0) + 1.0;
		float g = 0.5 / mix(2.0 * nl * nv, nl + nv, a);
		vec3 f0 = mix(vec3(0.04), ALBEDO, METALLIC);
		vec3 f = f0 + (1.0 - f0) * pow(1.0 - lh, 5.0);
		DIFFUSE_LIGHT += lc * (nl * ATTENUATION / PI);
		SPECULAR_LIGHT += min(a2 / (PI * d * d) * g * f * nl, vec3(8.0)) * lc * (ATTENUATION * SPECULAR_AMOUNT * glint);
	}
}
