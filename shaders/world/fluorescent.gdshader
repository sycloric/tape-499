shader_type spatial;
// Люминесцентная панель: рассеиватель с призматической решёткой.
// power 0..1 включает свет, flicker — дрожание лампы.

uniform vec3 light_color : source_color = vec3(1.0, 0.97, 0.86);
uniform float power : hint_range(0.0, 1.0) = 1.0;
uniform float flicker : hint_range(0.0, 1.0) = 0.0;
uniform float emission_energy = 6.0;
uniform float seed = 0.0;

float hash(float x) { return fract(sin(x * 91.3458 + seed * 7.13) * 47453.5453); }

void fragment() {
	vec2 uv = UV;
	// Призматическая решётка рассеивателя.
	vec2 g = abs(fract(uv * vec2(18.0, 36.0)) - 0.5);
	float prism = 0.86 + 0.14 * smoothstep(0.0, 0.5, g.x + g.y);
	// Тёмные концы трубок.
	float ends = smoothstep(0.0, 0.08, uv.y) * smoothstep(1.0, 0.92, uv.y);
	float t = TIME * 23.0;
	float fl = mix(1.0, step(0.35, hash(floor(t))) * (0.6 + 0.4 * hash(floor(t * 1.7))), flicker);
	float e = power * fl;
	ALBEDO = mix(vec3(0.55), light_color, 0.5) * prism;
	ROUGHNESS = 0.4;
	EMISSION = light_color * emission_energy * e * prism * mix(0.55, 1.0, ends);
}
