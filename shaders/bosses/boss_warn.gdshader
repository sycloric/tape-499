shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
// Метка удара на полу: контур и заливка, которая растёт до момента удара.
uniform vec4 col : source_color = vec4(1.0, 0.16, 0.07, 1.0);
uniform bool round_shape = true;
uniform vec2 size = vec2(3.0, 3.0);
uniform float progress = 0.0;
uniform float fade = 1.0;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float edge;
	float fill;
	if (round_shape) {
		float r = length(p);
		edge = smoothstep(0.90, 0.94, r) * (1.0 - smoothstep(0.97, 1.0, r));
		fill = (1.0 - step(progress, r)) * step(r, 0.95) * (0.35 + 0.65 * r);
	} else {
		vec2 m = (1.0 - abs(p)) * size * 0.5;
		float d = min(m.x, m.y);
		edge = 1.0 - smoothstep(0.03, 0.10, d);
		float stripes = step(0.5, fract((UV.x * size.x + UV.y * size.y) * 0.9 - progress * 2.0));
		fill = step(1.0 - UV.y, 1.0) * (0.25 + 0.55 * stripes) * progress;
	}
	float grain = 0.75 + 0.25 * hash(floor(UV * size * 18.0));
	ALBEDO = col.rgb * (edge * 1.3 + fill * 0.55) * grain * fade;
}
