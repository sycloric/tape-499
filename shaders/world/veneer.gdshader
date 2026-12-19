// Старый шпон, координаты привязаны к самой детали (включая выдвижные ящики).
shader_type spatial;
render_mode specular_schlick_ggx;
uniform sampler2D fibers : repeat_enable, filter_linear_mipmap;
uniform vec4 stain : source_color;
uniform float sheen = 0.53;
varying vec3 local;
varying vec3 face;
void vertex(){
	local = VERTEX;
	face = NORMAL;
}
void fragment(){
	vec3 axis=abs(face);
	vec2 uv = (axis.y>0.72) ? local.xz : vec2(axis.x>axis.z ? local.z : local.x,local.y);
	vec3 pattern = texture(fibers,uv*vec2(0.42,0.24)).rgb;
	float phase = uv.x+0.018*pattern.r+0.006*sin(uv.y*8.0+uv.x*18.0);
	float detail = texture(fibers,vec2(phase*2.65,uv.y*0.145)).g;
	float line = sin(phase*365.0+pattern.b*11.0+detail*4.0);
	float aa = 1.0-smoothstep(0.002,0.009,fwidth(phase));
	float wood = 0.74 + detail*0.32 + aa*(0.115*line+0.055*sin(phase*625.0));
	float wear = smoothstep(0.54,0.85,pattern.r*0.45+pattern.g*0.55);
	ALBEDO = stain.rgb*wood*mix(0.79,1.14,pattern.b) + wear*vec3(0.026,0.019,0.012);
	ROUGHNESS = clamp(sheen+wear*0.26+(detail-0.5)*0.22,0.26,0.95);
}
