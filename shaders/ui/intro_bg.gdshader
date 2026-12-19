shader_type canvas_item;
// Фон заставки: глубокий тёмно-синий с мягким светом в центре,
// едва заметной пиксельной сеткой и зерном.

uniform vec3 top : source_color = vec3(0.035, 0.045, 0.09);
uniform vec3 center : source_color = vec3(0.09, 0.12, 0.22);
uniform float glow = 1.0;
uniform float grid = 0.06;
uniform vec2 resolution = vec2(960.0, 720.0);

float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }

void fragment() {
	vec2 uv = UV;
	vec2 c = uv - vec2(0.5, 0.47);
	c.x *= resolution.x / resolution.y;
	float r = length(c);
	vec3 col = mix(center, top, smoothstep(0.0, 0.75, r)) * mix(0.6, 1.0, glow);
	col += center * 0.5 * exp(-r * r * 9.0) * glow;
	vec2 cell = fract(uv * resolution / 6.0);
	float gl = step(0.84, max(cell.x, cell.y));
	col *= 1.0 - gl * grid;
	col += (hash(floor(uv * resolution) + fract(TIME) * 97.0) - 0.5) * 0.025;
	COLOR = vec4(col, 1.0);
}
