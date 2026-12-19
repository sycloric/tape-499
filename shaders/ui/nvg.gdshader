shader_type canvas_item;
// Прибор ночного видения: усиливает тёмную картинку, красит в зелёный,
// добавляет зерно и круглую виньетку окуляров.

uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform float strength : hint_range(0.0, 1.0) = 1.0;
uniform float gain = 5.0;
uniform float noise_amount = 0.12;

float rand(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }

void fragment() {
	vec3 src = texture(screen_tex, SCREEN_UV).rgb;
	float l = dot(src, vec3(0.3, 0.59, 0.11));
	l = 1.0 - exp(-l * gain);
	float n = rand(SCREEN_UV * vec2(960.0, 720.0) + fract(TIME * 13.0) * 100.0);
	l += (n - 0.5) * noise_amount;
	l *= 0.92 + 0.08 * sin(SCREEN_UV.y * 720.0 * 1.4);
	vec3 col = vec3(0.12, 1.0, 0.28) * l + vec3(0.02, 0.06, 0.02);
	vec2 d = (SCREEN_UV - 0.5) * vec2(1.333, 1.0);
	float vig = smoothstep(0.62, 0.38, length(d));
	col *= vig;
	COLOR = vec4(mix(src, col, strength), 1.0);
}
