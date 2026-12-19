shader_type spatial;
// Влажный ковролин: ворс на двух масштабах (без повторяемости),
// тёмные мокрые пятна с бликом, следы у стен. UV = мировые метры (X, Z).

uniform vec3 carpet_color : source_color = vec3(0.50, 0.42, 0.24);
uniform vec3 carpet_dark : source_color = vec3(0.30, 0.24, 0.12);
uniform vec3 wet_color : source_color = vec3(0.19, 0.15, 0.08);
uniform float wet_amount : hint_range(0.0, 1.0) = 0.55;
uniform float fiber_scale = 1.6;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D fiber_height : filter_linear_mipmap, repeat_enable;
uniform sampler2D fiber_normal : filter_linear_mipmap, repeat_enable;

void fragment() {
	vec2 uv = UV;
	float f1 = texture(fiber_height, uv * fiber_scale).r;
	float f2 = texture(fiber_height, uv * fiber_scale * 0.37 + vec2(0.4, 0.13)).r;
	float fiber = mix(f1, f2, 0.4);
	vec4 big = texture(noise_tex, uv * 0.06);
	vec4 mid = texture(noise_tex, uv * 0.23 + vec2(0.7, 0.2));

	vec3 col = mix(carpet_dark, carpet_color, smoothstep(0.15, 0.85, fiber));
	col *= 0.85 + big.g * 0.3;
	// Мокрые пятна: тёмные, с мягкой каймой и солевым ободком.
	float wet_n = big.r * 0.7 + mid.g * 0.3;
	float wet = smoothstep(0.62 - wet_amount * 0.25, 0.75 - wet_amount * 0.2, wet_n) * wet_amount;
	float rim = smoothstep(0.02, 0.0, abs(wet_n - (0.62 - wet_amount * 0.25))) * wet_amount;
	col = mix(col, wet_color * (0.8 + fiber * 0.4), wet);
	col += rim * vec3(0.06, 0.05, 0.02);
	col *= 1.0 - mid.a * 0.35;

	ALBEDO = col;
	ROUGHNESS = mix(0.97, 0.35, wet);
	SPECULAR = mix(0.2, 0.55, wet);
	vec3 n1 = texture(fiber_normal, uv * fiber_scale).rgb;
	vec3 n2 = texture(fiber_normal, uv * fiber_scale * 0.37 + vec2(0.4, 0.13)).rgb;
	NORMAL_MAP = normalize(mix(n1, n2, 0.4) * 2.0 - 1.0) * 0.5 + 0.5;
	NORMAL_MAP_DEPTH = mix(1.4, 0.5, wet);
	AO = 0.75 + fiber * 0.25;
	AO_LIGHT_AFFECT = 0.25;
}
