// Скример на весь экран: кадр атласа, сильное расслоение, рваные полосы,
// вспышки и «помехи» VHS.
shader_type canvas_item;

uniform sampler2D atlas : source_color, filter_linear, repeat_disable;
uniform int cols = 5;
uniform int rows = 4;
uniform int frame = 0;
uniform float intensity = 1.0;
uniform float flash = 0.0;
uniform vec4 flash_color : source_color = vec4(1.0, 0.1, 0.05, 1.0);

float hash(float n) { return fract(sin(n) * 43758.5453); }

vec4 cell(vec2 uv) {
	int n = cols * rows;
	int fi = clamp(frame, 0, n - 1);
	vec2 c = vec2(float(fi % cols), float(fi / cols));
	uv = clamp(uv, vec2(0.002), vec2(0.998));
	return texture(atlas, (c + uv) / vec2(float(cols), float(rows)));
}

void fragment() {
	vec2 uv = UV;
	float t = TIME;
	float band = floor(uv.y * 40.0);
	float tick = floor(t * 24.0);
	float on = step(0.75, hash(band * 3.1 + tick));
	uv.x += (hash(band + tick) - 0.5) * 0.05 * intensity * on;
	uv.y += (hash(tick * 1.7) - 0.5) * 0.02 * intensity;
	float ch = 0.004 + 0.012 * intensity;
	vec4 c = cell(uv);
	float r = cell(uv + vec2(ch, ch * 0.3)).r;
	float b = cell(uv - vec2(ch, 0.0)).b;
	vec3 col = vec3(r, c.g, b) * c.a;
	// Шум и строки развёртки.
	col += (hash(uv.x * 913.0 + uv.y * 7193.0 + t * 61.0) - 0.5) * 0.15 * intensity;
	col *= 0.85 + 0.15 * sin(uv.y * 900.0 + t * 30.0);
	col = mix(col, flash_color.rgb, flash);
	// Виньетка.
	vec2 d = UV - 0.5;
	col *= 1.0 - dot(d, d) * 1.4;
	COLOR = vec4(col, 1.0);
}
