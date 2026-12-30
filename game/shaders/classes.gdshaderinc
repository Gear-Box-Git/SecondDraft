// Material classes shared by hulls, outside parts, bases and rooms. The class number sits in vertex colour R
// (see art/lib/geo.py). Vertex colour: R class, G edge wear, B ambient light, A random tone per plate.
uniform sampler2D tone_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D orm_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D window_tex : hint_default_black, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise_tex : hint_default_white, filter_linear_mipmap, repeat_enable;

const int C_PAINT = 0; const int C_PAINT2 = 1; const int C_ACCENT = 2; const int C_STRUCT = 3; const int C_STEEL = 4;
const int C_BELL = 6; const int C_WINDOW = 7; const int C_LAMP = 8; const int C_ENGINE = 9; const int C_GLASS = 10;
const int C_WINWALL = 23;

// rgb, roughness
const vec4 K_COOL[32] = {
	vec4(0.520, 0.535, 0.550, 0.50), vec4(0.255, 0.272, 0.295, 0.53), vec4(0.022, 0.110, 0.290, 0.42), vec4(0.040, 0.044, 0.050, 0.70),
	vec4(0.420, 0.420, 0.420, 0.36), vec4(0.105, 0.110, 0.118, 0.40), vec4(0.330, 0.290, 0.250, 0.38), vec4(0.050, 0.045, 0.040, 0.20),
	vec4(0.020, 0.040, 0.060, 0.20), vec4(0.020, 0.020, 0.030, 0.60), vec4(0.010, 0.016, 0.024, 0.08), vec4(0.640, 0.330, 0.045, 0.50),
	vec4(0.020, 0.060, 0.080, 0.25), vec4(0.010, 0.050, 0.040, 0.25), vec4(0.080, 0.120, 0.350, 0.25), vec4(0.200, 0.100, 0.020, 0.30),
	vec4(0.560, 0.200, 0.040, 0.34), vec4(0.028, 0.032, 0.034, 0.42), vec4(0.030, 0.140, 0.360, 0.42), vec4(0.230, 0.235, 0.245, 0.62),
	vec4(0.400, 0.405, 0.415, 0.62), vec4(0.100, 0.010, 0.010, 0.30), vec4(0.480, 0.210, 0.100, 0.32), vec4(0.300, 0.315, 0.335, 0.58),
	vec4(0.200, 0.180, 0.160, 0.90), vec4(0.560, 0.170, 0.030, 0.55), vec4(0.620, 0.600, 0.540, 0.60), vec4(0.018, 0.018, 0.020, 0.80),
	vec4(0.300, 0.295, 0.285, 0.85), vec4(0.500, 0.650, 0.750, 0.20), vec4(0.012, 0.011, 0.010, 0.90), vec4(0.400, 0.390, 0.350, 0.30)};
const float K_METAL[32] = {
	0.05, 0.10, 0.05, 0.35, 0.90, 0.75, 0.90, 0.0, 0.0, 0.0, 0.4, 0.05, 0.0, 0.0, 0.0, 0.0,
	0.90, 0.35, 0.10, 0.30, 0.15, 0.0, 0.95, 0.10, 0.0, 0.05, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0};
// how much worn paint shows metal, and how strongly plating relief shows
const float K_WEAR[32] = {
	1.0, 1.0, 1.0, 0.3, 0.2, 0.5, 0.2, 0.0, 0.0, 0.0, 0.0, 0.8, 0.0, 0.0, 0.0, 0.0,
	0.2, 0.5, 0.8, 0.6, 0.6, 0.0, 0.1, 0.8, 0.0, 0.7, 0.3, 0.0, 0.1, 0.0, 0.0, 0.0};
const float K_PLATE[32] = {
	1.0, 0.9, 0.8, 0.5, 0.25, 0.35, 0.3, 0.0, 0.0, 0.0, 0.0, 0.3, 0.0, 0.0, 0.0, 0.0,
	0.15, 0.35, 0.6, 0.9, 1.0, 0.0, 0.1, 0.0, 0.0, 0.5, 0.2, 0.0, 0.6, 0.3, 0.3, 0.0};
const vec3 K_GLOW[32] = {
	vec3(0.0), vec3(0.0), vec3(0.0), vec3(0.0), vec3(0.0), vec3(0.0), vec3(0.0), vec3(2.6, 1.75, 0.85),
	vec3(0.45, 1.75, 3.0), vec3(1.2, 2.8, 6.0), vec3(0.0), vec3(0.0), vec3(0.42, 1.75, 2.4), vec3(0.20, 2.5, 1.65), vec3(0.75, 1.15, 3.6), vec3(4.2, 1.9, 0.38),
	vec3(0.0), vec3(0.0), vec3(0.0), vec3(0.0), vec3(0.0), vec3(3.0, 0.12, 0.06), vec3(0.0), vec3(0.0),
	vec3(0.0), vec3(0.0), vec3(0.0), vec3(0.0), vec3(0.0), vec3(0.0), vec3(0.0), vec3(2.2, 2.05, 1.6)};

vec3 bump(vec3 n, vec3 pos, vec2 uv, vec2 slope) {
	// tangent frame from screen derivatives: the meshes carry no tangents
	vec3 dp1 = dFdx(pos), dp2 = dFdy(pos);
	vec2 du1 = dFdx(uv), du2 = dFdy(uv);
	vec3 a = cross(dp2, n), b = cross(n, dp1);
	vec3 t = a * du1.x + b * du2.x;
	vec3 s = a * du1.y + b * du2.y;
	float m = max(dot(t, t), dot(s, s));
	if (m < 1e-20) { return n; }
	float k = inversesqrt(m);
	return normalize(n + (t * slope.x + s * slope.y) * k);
}

vec2 slope_of(vec3 tex) {
	vec2 s = tex.xy * 2.0 - 1.0;
	return s;
}
