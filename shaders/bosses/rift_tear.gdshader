shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
// Прореха: рваный разрыв в пространстве. Внутри — глубина и глаза,
// по краю — раскалённая кромка, вокруг — трещины.
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform float open = 1.0;
uniform float hurt = 0.0;
uniform float calm = 0.0;
uniform vec2 look = vec2(0.0);
uniform float seed = 0.0;

varying vec2 par;

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
		vec4(normalize(cross(vec3(0.0, 1.0, 0.0), INV_VIEW_MATRIX[2].xyz)), 0.0),
		vec4(0.0, 1.0, 0.0, 0.0),
		vec4(normalize(cross(INV_VIEW_MATRIX[0].xyz, vec3(0.0, 1.0, 0.0))), 0.0),
		MODEL_MATRIX[3]);
	vec3 v = normalize(INV_VIEW_MATRIX[3].xyz - MODEL_MATRIX[3].xyz);
	par = vec2(v.x - v.z, v.y);
}

float n(vec2 p) { return texture(noise_tex, p).r; }
float hash(float x) { return fract(sin(x * 91.7 + 3.1) * 43758.5); }

void fragment() {
	vec2 p = (UV - 0.5) * vec2(2.0, -2.0);
	float t = TIME * 0.12 + seed;
	float shape = pow(max(1.0 - pow(abs(p.y) * 1.06, 2.3), 0.0), 0.75);
	float jag = (n(vec2(p.y * 0.55 + seed, t * 0.35)) - 0.5) * 0.34 + (n(vec2(p.y * 2.3, t * 0.9 + 0.4)) - 0.5) * 0.13;
	float mid = (n(vec2(p.y * 0.30 + 0.7, seed + t * 0.2)) - 0.5) * 0.36;
	float w = open * shape * (0.30 + jag * (0.6 + hurt)) - 0.004;
	float d = abs(p.x - mid * shape) - w;

	float inside = smoothstep(0.004, -0.006, d);
	// глубина: слои дымки, сдвинутые взглядом
	vec3 c = vec3(0.006, 0.002, 0.012);
	for (int i = 1; i <= 3; i++) {
		float fi = float(i);
		vec2 q = p * (0.35 + 0.22 * fi) + par * 0.10 * fi + vec2(t * 0.15 * fi, -t * 0.3);
		float f = smoothstep(0.52, 0.95, n(q));
		c += vec3(0.15, 0.05, 0.28) * f / fi;
	}
	// глаза
	for (int i = 0; i < 11; i++) {
		float fi = float(i);
		vec2 e = vec2((hash(fi) - 0.5) * 0.36, (hash(fi + 20.0) - 0.5) * 1.55) + par * 0.03;
		float s = mix(0.028, 0.062, hash(fi + 40.0));
		float bl = smoothstep(0.0, 0.12, abs(fract(TIME * mix(0.07, 0.2, hash(fi + 60.0)) + hash(fi)) - 0.5) - 0.03);
		for (int k = -1; k <= 1; k += 2) {
			vec2 q = (p - e - vec2(float(k) * s * 1.35, 0.0)) / vec2(s, s * 0.62 * bl + 0.0001);
			float r = length(q);
			vec3 iris = mix(vec3(1.0, 0.96, 1.0), vec3(1.0, 0.25, 0.35), hurt);
			c += iris * smoothstep(1.0, 0.72, r) * (1.0 - smoothstep(0.42, 0.30, length(q - look * 0.35)));
		}
	}
	// кромка
	float rim = exp(-abs(d) * mix(34.0, 18.0, hurt)) * step(0.001, open);
	vec3 edge = mix(vec3(0.62, 0.36, 1.0), vec3(1.0, 0.93, 1.0), exp(-abs(d) * 90.0));
	edge = mix(edge, vec3(1.0, 0.30, 0.30), hurt * 0.6);
	float flick = mix(0.82 + 0.18 * sin(TIME * 17.0 + p.y * 9.0), 1.0, calm);
	// трещины вокруг
	float vein = 1.0 - abs(n(p * 0.42 + seed) - 0.5) * 2.0;
	float vein2 = 1.0 - abs(n(p.yx * 0.9 + 0.3) - 0.5) * 2.0;
	float cracks = pow(max(vein, vein2 * 0.97), 26.0) * exp(-max(d, 0.0) * 5.5) * step(0.0, d) * open;
	float halo = exp(-max(d, 0.0) * 7.0) * 0.35 * open;
	float border = smoothstep(1.0, 0.75, max(abs(p.x), abs(p.y)));

	vec3 outc = edge * (rim * 2.2 * flick + cracks * 1.5) + vec3(0.35, 0.16, 0.7) * halo;
	ALBEDO = mix(outc, c + edge * rim * 2.0 * flick, inside);
	ALPHA = clamp(max(inside, max(rim, max(cracks, halo * 0.8))) * border, 0.0, 1.0);
}
