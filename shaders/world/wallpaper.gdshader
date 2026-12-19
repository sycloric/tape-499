shader_type spatial;
// Обои «бесконечных комнат»: вертикальные полосы и мелкий ромбовидный узор,
// сырые разводы, грязь у пола и под потолком, плинтус, рельеф бумаги.
// UV стен — мировые метры (горизонталь, высота), их строит генератор уровня.

uniform vec3 base_color : source_color = vec3(0.78, 0.70, 0.42);
uniform vec3 stripe_color : source_color = vec3(0.70, 0.62, 0.36);
uniform vec3 motif_color : source_color = vec3(0.62, 0.55, 0.32);
uniform vec3 stain_color : source_color = vec3(0.42, 0.33, 0.17);
uniform vec3 baseboard_color : source_color = vec3(0.30, 0.24, 0.16);
uniform float stripe_width = 0.18;
uniform float motif_scale = 0.09;
uniform float stain_amount : hint_range(0.0, 1.5) = 0.75;
uniform float baseboard_height = 0.11;
uniform float wall_height = 2.9;
uniform float wetness : hint_range(0.0, 1.0) = 0.35;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D paper_normal : filter_linear_mipmap, repeat_enable;

varying float v_height;

void vertex() {
	v_height = UV.y;
}

float diamond(vec2 p) {
	vec2 q = abs(fract(p) - 0.5);
	return 1.0 - smoothstep(0.16, 0.2, q.x + q.y);
}

void fragment() {
	vec2 uv = UV;
	float h = v_height;
	vec4 n_big = texture(noise_tex, uv * 0.11);
	vec4 n_mid = texture(noise_tex, uv * 0.47 + vec2(0.31, 0.77));
	float grain = texture(noise_tex, uv * 3.1).b;

	// Полосы: широкая светлая, узкая тёмная с мягкими краями.
	float s = fract(uv.x / stripe_width);
	float stripe = smoothstep(0.0, 0.02, s) * (1.0 - smoothstep(0.32, 0.34, s));
	vec3 col = mix(base_color, stripe_color, stripe * 0.85);
	// Мелкий узор в светлых полосах (шахматный ромб).
	vec2 mp = vec2(uv.x / motif_scale, uv.y / motif_scale * 0.8);
	mp.x += step(1.0, mod(floor(mp.y), 2.0)) * 0.5;
	float motif = diamond(mp) * (1.0 - stripe);
	col = mix(col, motif_color, motif * 0.55);

	// Выцветание и пятна сырости: сильнее у пола и под потолком.
	float edge_dirt = smoothstep(0.9, 0.0, h) * 0.6 + smoothstep(wall_height - 0.7, wall_height, h) * 0.55;
	float drips = n_mid.g * smoothstep(wall_height, wall_height - 1.6, h) * smoothstep(0.55, 0.9, texture(noise_tex, vec2(uv.x * 0.9, uv.y * 0.12)).r);
	float stain = clamp(smoothstep(0.45, 0.85, n_big.r) * 0.8 + edge_dirt * n_mid.g + drips * 0.8, 0.0, 1.0) * stain_amount;
	col = mix(col, col * stain_color * 1.6, clamp(stain, 0.0, 0.85));
	col *= 0.9 + grain * 0.14;
	col = mix(col, col * vec3(0.55, 0.6, 0.42), n_mid.a * 0.7); // плесень

	// Плинтус.
	float bb = 1.0 - smoothstep(baseboard_height - 0.004, baseboard_height, h);
	float bb_lip = smoothstep(baseboard_height - 0.02, baseboard_height - 0.004, h) * bb;
	col = mix(col, baseboard_color * (0.85 + grain * 0.25), bb);
	col += bb_lip * 0.05;

	ALBEDO = col;
	float damp = clamp(stain * 0.8 + edge_dirt * 0.3, 0.0, 1.0) * wetness;
	ROUGHNESS = mix(mix(0.86, 0.55, bb), 0.42, damp);
	SPECULAR = 0.35;
	NORMAL_MAP = mix(texture(paper_normal, uv * 0.75).rgb, vec3(0.5, 0.5, 1.0), bb * 0.7);
	NORMAL_MAP_DEPTH = 0.7 + stripe * 0.2;
	AO = 1.0 - edge_dirt * 0.25;
	AO_LIGHT_AFFECT = 0.3;
}
