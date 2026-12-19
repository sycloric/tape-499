// Рисованный 2D-монстр в 3D-мире: кадр из атласа анимации, всегда к камере,
// глитч-полосы, цветовое расслоение, дымное растворение краёв, дрожь.
shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_opaque, shadows_disabled, fog_disabled;

uniform sampler2D atlas : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D noise_tex : filter_linear, repeat_enable;
uniform int cols = 6;
uniform int rows = 4;
uniform int frame = 0;
uniform bool fixed_y = false;          // вращаться только вокруг вертикали
uniform vec4 tint : source_color = vec4(1.0);
uniform float brightness = 1.15;
uniform float alpha_mul = 1.0;
uniform float glitch = 0.0;            // 0..1 сила глитча
uniform float chroma = 0.004;          // расслоение каналов
uniform float dissolve = 0.0;          // 0 — целый, 1 — растворился в дым
uniform vec4 edge_color : source_color = vec4(1.0, 0.3, 0.1, 1.0);
uniform float smear = 0.0;             // размазывание при быстром движении
uniform float seed = 0.0;
uniform float drops = 1.0;            // 0 — без «пропаданий» кадра (лавочник)

float hash(float n) { return fract(sin(n) * 43758.5453); }

void vertex() {
	vec3 pos = MODEL_MATRIX[3].xyz;
	vec3 cam = INV_VIEW_MATRIX[3].xyz;
	vec3 sx = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	mat4 bb;
	if (fixed_y) {
		vec3 f = cam - pos; f.y = 0.0; f = normalize(f + vec3(0.00001));
		vec3 x = normalize(cross(vec3(0.0, 1.0, 0.0), f));
		bb = mat4(vec4(x * sx.x, 0.0), vec4(vec3(0.0, 1.0, 0.0) * sx.y, 0.0), vec4(f * sx.z, 0.0), vec4(pos, 1.0));
	} else {
		bb = mat4(vec4(INV_VIEW_MATRIX[0].xyz * sx.x, 0.0), vec4(INV_VIEW_MATRIX[1].xyz * sx.y, 0.0),
			vec4(INV_VIEW_MATRIX[2].xyz * sx.z, 0.0), vec4(pos, 1.0));
	}
	MODELVIEW_MATRIX = VIEW_MATRIX * bb;
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}

vec4 cell(vec2 uv) {
	int n = max(cols * rows, 1);
	int fi = ((frame % n) + n) % n;
	vec2 c = vec2(float(fi % cols), float(fi / cols));
	vec2 pad = max(vec2(0.002), min(vec2(0.12), fwidth(uv)*1.4));
	uv = clamp(uv, pad, vec2(1.0)-pad);
	return texture(atlas, (c + uv) / vec2(float(cols), float(rows)));
}

void fragment() {
	vec2 uv = UV;
	float t = TIME + seed * 13.0;
	// Глитч: горизонтальные полосы сдвигаются рывками.
	float band = floor(uv.y * 28.0);
	float tick = floor(t * 14.0);
	float on = step(1.0 - glitch * 0.45, hash(band * 7.13 + tick));
	uv.x += (hash(band + tick * 3.7) - 0.5) * 0.12 * glitch * on;
	// Мелкая дрожь контура.
	uv += (texture(noise_tex, uv * 1.5 + vec2(t * 0.7, -t * 0.4)).rg - 0.5) * 0.012 * (0.3 + glitch);
	float ch = chroma*0.38 + glitch * 0.012 + smear * 0.009;
	vec4 c = cell(uv);
	float r = cell(uv + vec2(ch, 0.0)).r;
	float b = cell(uv - vec2(ch, 0.0)).b;
	vec3 col = vec3(r, c.g, b);
	float a = c.a;
	// Шлейф при движении — несколько смещённых копий.
	if (smear > 0.01) {
		for (int i = 1; i <= 3; i++) {
			vec4 s = cell(uv + vec2(smear * 0.06 * float(i), 0.0));
			col = mix(col, s.rgb, s.a * (0.35 / float(i)) * (1.0 - a * 0.6));
			a = max(a, s.a * (0.55 - 0.1 * float(i)));
		}
	}
	// Растворение в дым: шум режет альфу, по краю — светящаяся кайма.
	if (dissolve > 0.001) {
	float nz = texture(noise_tex, uv * 2.3 + vec2(0.0, -t * 0.25)).r;
	float cut = smoothstep(dissolve - 0.08, dissolve + 0.02, nz * 0.98 + 0.02 - (1.0 - uv.y) * dissolve * 0.3);
	float edge = (1.0 - smoothstep(0.0, 0.12, abs(nz - dissolve))) * step(0.001, dissolve);
	a *= mix(1.0, cut, step(0.001, dissolve));
	col += edge_color.rgb * edge * 2.0 * c.a;
	}
	// Редкие «пропадания» кадра.
	float drop = step(1.0 - glitch * 0.073, hash(floor(t * 20.0) + seed));
	a *= 1.0 - drop * 0.6 * drops;
	ALBEDO = col * tint.rgb * brightness;
	ALPHA = clamp(a * alpha_mul * tint.a, 0.0, 1.0);
}
