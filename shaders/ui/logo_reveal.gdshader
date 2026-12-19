shader_type canvas_item;
// Появление пиксельного логотипа: крупные «пиксели» собираются в чёткую
// картинку, сдвиг RGB, глитч-полосы, блик, пробегающий по буквам.

uniform float pixel_size = 1.0;        // в пикселях текстуры
uniform vec2 tex_size = vec2(1776.0, 705.0);
uniform float rgb_split = 0.0;          // в долях ширины
uniform float glitch = 0.0;             // 0..1
uniform float shine = -1.0;             // позиция блика 0..1, вне диапазона — нет
uniform float shine_width = 0.12;
uniform float fade = 1.0;
uniform float dissolve = 0.0;           // 0 — всё видно, 1 — всё рассыпано

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

vec2 pix(vec2 uv) {
	vec2 px = max(pixel_size, 1.0) / tex_size;
	vec2 q = (floor(uv / px) + 0.5) * px;
	return pixel_size > 1.01 ? q : uv;
}

void fragment() {
	vec2 uv = UV;
	float t = TIME;
	// Глитч: горизонтальные полосы со сдвигом.
	float band = floor(uv.y * 24.0);
	float g = step(1.0 - glitch * 0.6, hash(vec2(band, floor(t * 18.0))));
	uv.x += (hash(vec2(band, floor(t * 31.0))) - 0.5) * 0.12 * g * glitch;

	vec4 c = texture(TEXTURE, pix(uv));
	float r = texture(TEXTURE, pix(uv + vec2(rgb_split, 0.0))).r;
	float b = texture(TEXTURE, pix(uv - vec2(rgb_split, 0.0))).b;
	float a = max(c.a, max(texture(TEXTURE, pix(uv + vec2(rgb_split, 0.0))).a, texture(TEXTURE, pix(uv - vec2(rgb_split, 0.0))).a) * step(0.0001, rgb_split));
	vec3 col = vec3(r, c.g, b);

	// Блик по диагонали.
	float d = uv.x + uv.y * 0.35 - shine * 1.35;
	float s = exp(-pow(d / shine_width, 2.0));
	col += vec3(1.0, 0.95, 0.8) * s * 0.85 * c.a;

	// Рассыпание по «пикселям».
	vec2 cellp = floor(uv * tex_size / 16.0);
	float keep = step(dissolve, hash(cellp) * 0.98 + 0.01);
	COLOR = vec4(col, a * fade * keep);
}
