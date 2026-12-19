shader_type spatial;
// Подвесной потолок «Армстронг»: плитки 60x60 см, металлический профиль,
// точечная перфорация, жёлтые разводы от протечек. UV = мировые метры (X, Z).

uniform vec3 tile_color : source_color = vec3(0.74, 0.70, 0.56);
uniform vec3 grid_color : source_color = vec3(0.52, 0.49, 0.40);
uniform vec3 leak_color : source_color = vec3(0.50, 0.38, 0.17);
uniform float tile_size = 0.6;
uniform float grid_width = 0.022;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D paper_normal : filter_linear_mipmap, repeat_enable;

void fragment() {
	vec2 uv = UV;
	vec2 cell = floor(uv / tile_size);
	vec2 f = fract(uv / tile_size) * tile_size;
	vec2 d = min(f, tile_size - f);
	float edge = min(d.x, d.y);
	float grid = 1.0 - smoothstep(grid_width * 0.5, grid_width * 0.5 + 0.004, edge);
	float bevel = smoothstep(grid_width * 0.5, grid_width * 2.4, edge);

	float tile_var = fract(sin(dot(cell, vec2(12.9898, 78.233))) * 43758.5453);
	vec3 col = tile_color * (0.92 + tile_var * 0.1);
	// Перфорация.
	float pin = texture(noise_tex, uv * 2.7).b;
	col *= 1.0 - smoothstep(0.78, 0.9, pin) * 0.35;
	// Разводы протечек с тёмной каймой.
	float leak_n = texture(noise_tex, uv * 0.09 + vec2(0.2, 0.6)).r;
	float leak = smoothstep(0.6, 0.72, leak_n);
	float leak_rim = smoothstep(0.03, 0.0, abs(leak_n - 0.62));
	col = mix(col, leak_color, leak * 0.6);
	col = mix(col, leak_color * 0.6, leak_rim * 0.5);
	col *= mix(0.78, 1.0, bevel);
	col = mix(col, grid_color, grid);

	ALBEDO = col;
	ROUGHNESS = mix(0.95, 0.5, grid);
	METALLIC = grid * 0.6;
	NORMAL_MAP = texture(paper_normal, uv * 1.4).rgb;
	NORMAL_MAP_DEPTH = 0.9 * (1.0 - grid);
	AO = mix(0.7, 1.0, bevel);
}
