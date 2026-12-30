// Rooms, decks, walls and the lift. `wreck` turns a working room into a burnt-out one.
shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
#include "classes.gdshaderinc"

uniform float plate_size = 5.0;
uniform float relief : hint_range(0.0, 2.0) = 1.0;
uniform float ember : hint_range(0.0, 1.0) = 0.0;

instance uniform float power : hint_range(0.0, 1.0) = 1.0;
instance uniform float wreck : hint_range(0.0, 1.0) = 0.0;
instance uniform float heat : hint_range(0.0, 1.0) = 0.0; // embers and fire glow while it burns
instance uniform float fade : hint_range(0.0, 1.0) = 0.0;
instance uniform float level : hint_range(0.0, 1.0) = 1.0; // how full: shells left in a store, cells lit in a battery
instance uniform float lamplight : hint_range(0.0, 2.0) = 0.0; // the room's own lamps, for rooms seen inside a dark hull
instance uniform vec4 mark = vec4(0.0);

varying vec3 lp;
varying vec3 ln;
varying flat int cls;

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

void vertex() {
	cls = int(COLOR.r * 32.0);
	vec3 p = VERTEX;
	ln = NORMAL;
	if (wreck > 0.0) {
		// machinery sags, twists and slumps; the floor stays where it is
		float h = smoothstep(0.08, 1.4, p.y);
		vec3 a = textureLod(noise_tex, p.xz * 0.11 + p.y * 0.05 + 0.2, 0.0).rgb - 0.5;
		vec3 b = textureLod(noise_tex, p.xz * 0.43 + p.yy * 0.31, 0.0).rgb - 0.5;
		p.xz += (a.xy * 0.62 + b.xy * 0.07) * h * wreck;
		float tip = fract(COLOR.a * 13.7) - 0.5; // each piece slips a little on its own
		p.xz += vec2(tip, fract(COLOR.a * 29.1) - 0.5) * 0.16 * h * wreck;
		p.y -= h * wreck * (0.25 + 1.1 * max(a.z + 0.12, 0.0) + 0.25 * abs(tip)) * p.y * 0.62;
		p.y += b.z * 0.05 * h * wreck;
	}
	VERTEX = p;
	lp = VERTEX;
}

void fragment() {
	float rnd = COLOR.a;
	vec3 lnn = normalize(ln);
	if (fade > 0.001 && hash12(floor(FRAGCOORD.xy)) < fade) { discard; }
	int c = cls;
	bool spent = level < 0.999 && fract(rnd * 7.77) > level;
	if (spent && (c == 16 || c == 18)) { discard; }
	vec2 uv = UV / plate_size;
	float tone = texture(tone_tex, uv).r;
	vec4 orm = texture(orm_tex, uv);
	vec4 big = noise3(lp * 0.09 + rnd * 0.01, lnn);
	vec4 mid = noise3(lp * 0.47, lnn);
	float torn = 0.0;
	if (wreck > 0.0 && lp.y > 0.16) {
		// whole pieces go missing, and a few big bites are torn out of what is left
		if (fract(rnd * 47.3) < wreck * 0.30) { discard; }
		float e = noise3(lp * 0.075 + 0.31, lnn).g + 0.10 * (mid.g - 0.5) - wreck * (0.33 + 0.05 * clamp(lp.y, 0.0, 1.5));
		if (e < 0.0) { discard; }
		torn = 1.0 - smoothstep(0.0, 0.02, e);
	}
	vec4 k0 = K_COOL[c];
	vec3 alb = k0.rgb;
	float rough = k0.a;
	float metal = K_METAL[c];
	float plate = K_PLATE[c];
	if (ember > 0.5 && (c == 18)) { alb = vec3(0.30, 0.060, 0.012); }
	alb *= mix(1.0, 0.45 + 1.10 * tone, plate) * (0.84 + 0.32 * rnd * min(1.0, plate + 0.3)) * (0.9 + 0.2 * big.r);
	float ao = COLOR.b;
	float grime = clamp((1.0 - ao) * 0.7 + orm.a * 0.5 + (big.g - 0.6) * 0.7, 0.0, 1.0) * min(1.0, plate + 0.35);
	alb = mix(alb, vec3(0.050, 0.043, 0.038), grime * 0.45);
	rough = clamp(rough + (orm.g - 0.5) * 0.5 * max(plate, 0.4) + grime * 0.15, 0.05, 1.0);
	float edge = COLOR.g * K_WEAR[c];
	float worn = smoothstep(0.50, 0.85, edge * (0.45 + 0.75 * mid.b));
	worn = max(worn, orm.b * K_WEAR[c] * plate * 0.35);
	alb = mix(alb, vec3(0.44, 0.43, 0.41), worn * 0.7);
	metal = mix(metal, 0.8, worn);
	alb += alb * edge * 0.25;
	float flick = power < 0.98 && power > 0.02 ? 0.55 + 0.45 * step(0.35, fract(sin(floor(TIME * 13.0) + rnd * 91.0) * 437.5)) : 1.0;
	vec3 glow = K_GLOW[c] * power * flick;
	// small lights in computers and batteries are not all alike
	if (c == 13 || c == 12) { glow *= 0.72 + 0.5 * rnd; }
	if (c == 12 && spent) { glow *= 0.04; }
	if (c == 9) { glow = vec3(5.0, 2.3, 0.50) * power * mix(0.35, 1.25, COLOR.b); ao = 1.0; }
	// ---- wrecked
	float char_ = clamp(wreck * (0.90 + 0.3 * big.r), 0.0, 1.0);
	alb = mix(alb, mix(vec3(0.012, 0.011, 0.010), vec3(0.090, 0.050, 0.030), mid.g * mid.g * mid.g), char_ * (0.97 - 0.13 * step(0.78, rnd)));
	rough = mix(rough, 0.9, char_);
	metal = mix(metal, 0.2, char_);
	glow *= 1.0 - smoothstep(0.0, 0.5, wreck);
	// embers: thin hot seams in a few places, and a dull red in the deepest corners
	float where = smoothstep(0.60, 0.76, big.b + (1.0 - ao) * 0.10);
	float seam = 1.0 - smoothstep(0.004, 0.030, abs(noise3(lp * 0.17 + 0.6, lnn).g - 0.5));
	float breathe = 0.8 + 0.2 * sin(TIME * 2.3 + lp.x * 3.0 + lp.z * 2.0);
	float em = where * (seam + 0.10 * smoothstep(0.45, 0.9, 1.0 - ao)) * breathe;
	glow += vec3(3.0, 0.46, 0.030) * heat * (em * (0.35 + 0.65 * wreck) + torn * 0.35 * where * wreck);
	glow += alb * vec3(1.0, 0.76, 0.50) * lamplight * mix(0.12, 1.0, power * flick) * (0.35 + 0.65 * ao) * (0.75 + 0.25 * lnn.y) * (1.0 - 0.75 * wreck);
	ALBEDO = alb;
	METALLIC = metal;
	ROUGHNESS = rough;
	EMISSION = glow + mark.rgb * mark.a * (0.25 + 1.6 * pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0));
	AO = mix(1.0, ao, 0.9) * mix(1.0, orm.r, plate * 0.7);
	AO_LIGHT_AFFECT = 0.4;
	vec2 sl = slope_of(texture(normal_tex, uv).xyz) * plate * relief;
	sl += (vec2(mid.b, mid.g) - 0.5) * (0.04 + 0.35 * char_);
	NORMAL = bump(NORMAL, VERTEX, UV, sl);
}
