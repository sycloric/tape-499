shader_type canvas_item;
// Объектив видеокамеры во вступлении: грязь и пыль после падения, трещина
// в углу, помехи; clean (0..1) — рукав стирает грязь слева направо.

uniform float dirt : hint_range(0.0, 1.0) = 0.0;
uniform float crack : hint_range(0.0, 1.0) = 0.0;
uniform float clean : hint_range(0.0, 1.0) = 0.0;
uniform float noise_amount : hint_range(0.0, 1.0) = 0.0;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), u.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), u.x), u.y);
}
float fbm(vec2 p) {
	float v = 0.0; float a = 0.5;
	for (int i = 0; i < 5; i++) { v += a * vnoise(p); p *= 2.07; a *= 0.5; }
	return v;
}
// Расстояние от точки до отрезка.
float seg(vec2 p, vec2 a, vec2 b) {
	vec2 pa = p - a; vec2 ba = b - a;
	float h = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
	return length(pa - ba * h);
}

void fragment() {
	vec2 uv = UV;
	vec2 p = uv * vec2(4.0 / 3.0, 1.0);
	// Где рукав уже прошёл: фронт идёт слева направо с рваным краем.
	float front = clean * 1.35 - 0.15 + (fbm(vec2(uv.y * 6.0, 3.0)) - 0.5) * 0.25;
	float wiped = 1.0 - smoothstep(front - 0.05, front + 0.05, uv.x);
	// Грязь: пятна земли и пыль, сильнее к краям.
	float blot = smoothstep(0.45, 0.8, fbm(p * 3.2 + 11.0));
	float dust = step(0.985, hash(floor(uv * vec2(320.0, 240.0)))) * 0.8;
	float edge = smoothstep(0.25, 0.75, length(uv - 0.5) * 1.4);
	float d = dirt * clamp(blot * 0.85 + dust + edge * 0.35, 0.0, 1.0);
	// После протирки остаются жирные разводы по горизонтали.
	float streak = smoothstep(0.6, 0.9, fbm(vec2(p.x * 1.5, p.y * 22.0))) * 0.18 * dirt;
	float a = mix(d, streak, wiped);
	vec3 col = mix(vec3(0.16, 0.11, 0.07), vec3(0.5, 0.45, 0.38), streak / 0.18 * wiped);
	// Трещина: ломаная из нижнего левого угла.
	float cr = 1.0;
	vec2 c0 = vec2(0.02, 0.98);
	vec2 c1 = vec2(0.16, 0.8);
	vec2 c2 = vec2(0.22, 0.62);
	vec2 c3 = vec2(0.31, 0.55);
	vec2 c4 = vec2(0.12, 0.66);
	cr = min(cr, seg(uv, c0, c1));
	cr = min(cr, seg(uv, c1, c2));
	cr = min(cr, seg(uv, c2, c3));
	cr = min(cr, seg(uv, c1, c4));
	cr = min(cr, seg(uv, c4, vec2(0.04, 0.6)));
	float crack_line = (1.0 - smoothstep(0.0, 0.0025, cr)) * crack;
	float crack_glow = (1.0 - smoothstep(0.0, 0.02, cr)) * crack * 0.25;
	// Помехи: полосы и снег.
	float t = TIME;
	float band = step(0.7, vnoise(vec2(uv.y * 12.0, t * 9.0))) * noise_amount;
	float snow = hash(uv * 600.0 + t * 37.0) * noise_amount;
	vec3 out_col = col;
	float out_a = a;
	out_col = mix(out_col, vec3(0.85), crack_glow);
	out_a = max(out_a, crack_glow);
	out_col = mix(out_col, vec3(0.95), crack_line);
	out_a = max(out_a, crack_line * 0.9);
	out_col = mix(out_col, vec3(snow), clamp(noise_amount * 0.85 + band * 0.5, 0.0, 1.0));
	out_a = max(out_a, clamp(noise_amount * 0.8 + band * 0.4, 0.0, 1.0));
	COLOR = vec4(out_col, out_a);
}
