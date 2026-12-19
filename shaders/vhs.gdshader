shader_type canvas_item;
render_mode unshaded;
// VHS-эффект поверх всего экрана: изгиб кинескопа, «плавание» картинки,
// джиттер строк, полоса трекинга, шум переключения головок внизу,
// расслоение цвета (хроматическая аберрация), размытие цветности,
// выпадения плёнки, зерно, сканлайны и виньетка.

uniform sampler2D screen_tex : hint_screen_texture, filter_linear, repeat_disable;

group_uniforms general;
uniform float effect_strength : hint_range(0.0, 1.0) = 1.0;
// «Разрешение плёнки»: количество строк для сканлайнов и шума.
uniform vec2 tape_resolution = vec2(640.0, 360.0);
// Меняется из кода: усталость/стресс усиливают искажения.
uniform float stress : hint_range(0.0, 1.0) = 0.0;
// Эффект перемотки кассеты (неверная дверь), меняется из кода.
uniform float rewind : hint_range(0.0, 1.0) = 0.0;
// Щадящий режим (1 — без вспышек): нет белых выпадений и мерцающих полос.
uniform float calm : hint_range(0.0, 1.0) = 0.0;

group_uniforms geometry;
uniform float curvature : hint_range(0.0, 0.4) = 0.07;
uniform float wobble : hint_range(0.0, 0.01) = 0.0012;
uniform float line_jitter : hint_range(0.0, 0.01) = 0.0011;

group_uniforms color;
uniform float chroma_shift : hint_range(0.0, 0.02) = 0.0028;
uniform float color_bleed : hint_range(0.0, 1.0) = 0.7;
uniform float saturation : hint_range(0.0, 2.0) = 0.8;
uniform float contrast : hint_range(0.5, 2.0) = 1.08;
uniform float black_lift : hint_range(0.0, 0.2) = 0.028;
uniform vec3 tint : source_color = vec3(1.0, 0.965, 0.9);

group_uniforms noise;
uniform float grain : hint_range(0.0, 0.5) = 0.065;
uniform float scanlines : hint_range(0.0, 1.0) = 0.26;
uniform float tracking_amount : hint_range(0.0, 1.0) = 0.55;
uniform float tracking_speed : hint_range(-1.0, 1.0) = 0.06;
uniform float head_switch_height : hint_range(0.0, 0.15) = 0.03;
uniform float dropouts : hint_range(0.0, 1.0) = 0.4;

group_uniforms vignette;
uniform float vignette : hint_range(0.0, 2.0) = 0.9;
group_uniforms;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float vnoise(float x) {
	float i = floor(x);
	float f = fract(x);
	return mix(hash12(vec2(i, 1.7)), hash12(vec2(i + 1.0, 1.7)), smoothstep(0.0, 1.0, f));
}

vec3 rgb2yiq(vec3 c) {
	return vec3(dot(c, vec3(0.299, 0.587, 0.114)),
				dot(c, vec3(0.596, -0.274, -0.322)),
				dot(c, vec3(0.211, -0.523, 0.312)));
}

vec3 yiq2rgb(vec3 c) {
	return vec3(c.x + 0.956 * c.y + 0.621 * c.z,
				c.x - 0.272 * c.y - 0.647 * c.z,
				c.x - 1.106 * c.y + 1.703 * c.z);
}

vec3 tap(vec2 uv) {
	return texture(screen_tex, clamp(uv, vec2(0.0005), vec2(0.9995))).rgb;
}

void fragment() {
	float s = effect_strength;
	float st = stress;
	float t = TIME;
	vec2 cc = SCREEN_UV * 2.0 - 1.0;

	// Изгиб кинескопа.
	vec2 cuv = cc * (1.0 + curvature * s * dot(cc, cc) * 0.5);
	cuv /= (1.0 + curvature * s * 0.5);
	vec2 uv = cuv * 0.5 + 0.5;
	vec2 edge = smoothstep(vec2(1.0), vec2(0.985), abs(cuv));
	float inside = edge.x * edge.y;

	float line = floor(uv.y * tape_resolution.y);
	float frame = floor(t * 30.0);

	// Плавание и джиттер строк.
	uv.x += sin(uv.y * 8.0 + t * 1.6) * wobble * s * (1.0 + st * 2.0);
	uv.x += (vnoise(t * 5.0) - 0.5) * wobble * s;
	uv.x += (hash12(vec2(line, frame)) - 0.5) * line_jitter * s * (0.5 + st * 1.5);

	// Полоса трекинга, медленно ползущая по экрану.
	float band_pos = fract(t * tracking_speed);
	float bd = abs(fract(uv.y - band_pos + 0.5) - 0.5);
	float band = exp(-pow(bd / 0.02, 2.0)) * tracking_amount * s;
	float band_noise = hash12(vec2(line, frame * 1.37));
	uv.x += band * (band_noise - 0.35) * 0.018;

	// Шум переключения головок внизу кадра.
	float hs = smoothstep(1.0 - head_switch_height, 1.0, uv.y) * s;
	uv.x += hs * hs * (0.025 + 0.02 * hash12(vec2(line, frame)));

	// Перемотка: разрывы строк и бегущая картинка.
	if (rewind > 0.001) {
		float rl = floor(uv.y * 90.0);
		uv.x += (hash12(vec2(rl, frame)) - 0.5) * 0.09 * rewind * (1.0 - 0.85 * calm);  // щадящий режим
		uv.y = fract(uv.y + t * mix(2.6, 0.35, calm) * rewind);  // щадящий режим: медленнее
	}

	// Хроматическая аберрация.
	float px = 1.0 / tape_resolution.x;
	float ca = chroma_shift * s * (1.0 + st * 1.5);
	vec3 col = vec3(tap(uv + vec2(ca, 0.0)).r, tap(uv).g, tap(uv - vec2(ca, 0.0)).b);

	// Яркость слегка размыта, цветность сильно размазана вправо.
	vec3 soft = (tap(uv - vec2(px, 0.0)) + col * 2.0 + tap(uv + vec2(px, 0.0))) * 0.25;
	float Y = rgb2yiq(mix(col, soft, 0.55 * s)).x;
	vec2 chroma = vec2(0.0);
	float wsum = 0.0;
	for (int i = 0; i < 7; i++) {
		float o = (float(i) - 1.0) * px * 2.2;
		float w = 1.0 - float(i) / 8.0;
		chroma += rgb2yiq(tap(uv - vec2(o, 0.0))).yz * w;
		wsum += w;
	}
	chroma /= wsum;
	vec2 iq = mix(rgb2yiq(col).yz, chroma, color_bleed * s);
	iq *= mix(1.0, saturation * (1.0 - st * 0.35), s);
	vec3 rgb = yiq2rgb(vec3(Y, iq));

	// Тон: контраст, тёплый оттенок, приподнятый чёрный.
	rgb = (rgb - 0.5) * mix(1.0, contrast, s) + 0.5;
	rgb *= mix(vec3(1.0), tint, s);
	rgb = mix(rgb, rgb * (1.0 - black_lift) + black_lift, s);

	// Шум в полосе трекинга и внизу.
	rgb += vec3(band * step(0.55, band_noise) * band_noise * 0.35);
	float hs_noise = hash12(vec2(floor(uv.x * 220.0), line + frame * 3.0));
	rgb = mix(rgb, vec3(hs_noise * 0.55), hs * 0.6);

	// Выпадения плёнки: короткие белые штрихи. Только когда рядом опасность
	// (в спокойной комнате их принимали за ошибку картинки).
	float dr = hash12(vec2(line * 0.37, frame));
	if (calm < 0.5 && st > 0.15 && dr > 1.0 - 0.003 * dropouts * s * st * 4.0) {  // щадящий режим: выкл
		float start = hash12(vec2(line, frame + 7.0));
		float len = 0.03 + 0.18 * hash12(vec2(frame, line));
		float m = step(start, uv.x) * step(uv.x, start + len);
		rgb = mix(rgb, vec3(0.92), m * 0.75);
	}

	// Шумовые полосы перемотки.
	float rw_band = step(0.72, fract(uv.y * 5.0 + t * 7.0));
	rgb = mix(rgb, vec3(hash12(vec2(floor(uv.x * 320.0), line + frame))), rewind * rw_band * 0.45 * (1.0 - calm));  // щадящий режим

	// Зерно.
	float g = hash12(floor(uv * tape_resolution * 1.5) + fract(t * 7.13) * 431.0) - 0.5;
	rgb += g * grain * s * (1.0 + st * 1.2) * (0.6 + 0.4 * (1.0 - Y));

	// Сканлайны.
	float sl = sin(uv.y * tape_resolution.y * PI);
	rgb *= mix(1.0 - scanlines * s, 1.0, sl * sl);

	// Виньетка.
	float v = dot(cc, cc);
	rgb *= clamp(1.0 - vignette * s * (1.0 + st * 0.8) * 0.32 * pow(v, 1.35), 0.0, 1.0);

	COLOR = vec4(clamp(rgb, 0.0, 1.0) * inside, 1.0);
}
