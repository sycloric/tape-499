class_name ReturnCue
extends Node3D
## Знак «он вернётся» — без единого слова. Пока пролетевший монстр
## может развернуться:
##  • там, где он исчез, висит его застывший силуэт и мерцает;
##  • от этого места к игроку раз в полсекунды бегут кольца-волны;
##  • лампы на его пути горят его цветом и пульсируют;
##  • по краям экрана пульсирует цветная рамка, и пульс ускоряется
##    к моменту возвращения.
## Когда опасность прошла — всё гаснет, свет возвращается обычный.

var color := Color(0.3, 0.95, 0.9)
var duration := 3.0               ## Через сколько секунд он вернётся.
var lamps: Array = []             ## Lamp на его пути.
var source: MonsterVisual         ## Чтобы оставить застывший силуэт.
var _t := 0.0
var _ring_t := 0.0
var _orig := {}
var _edge: CanvasLayer
var _edge_mat: ShaderMaterial
var _ring_tex: Texture2D

const EDGE_SHADER := """
shader_type canvas_item;
uniform vec4 col : source_color = vec4(0.3, 0.95, 0.9, 1.0);
uniform float amount = 0.0;
void fragment() {
	vec2 d = abs(UV - 0.5) * 2.0;
	float e = max(d.x, d.y);
	float v = smoothstep(0.72, 1.0, e) + smoothstep(0.55, 1.0, length(UV - 0.5) * 1.3) * 0.5;
	COLOR = vec4(col.rgb, clamp(v * amount, 0.0, 0.85));
}
"""


func _ready() -> void:
	_ring_tex = _make_ring()
	if source:
		source.make_afterimage(self, 0.55, duration, Color(color.r, color.g, color.b, 1.0))
	for l in lamps:
		if is_instance_valid(l) and l.light:
			_orig[l] = l.light.light_color
	_edge = CanvasLayer.new()
	_edge.layer = 8
	var r := ColorRect.new()
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = EDGE_SHADER
	_edge_mat = ShaderMaterial.new()
	_edge_mat.shader = sh
	_edge_mat.set_shader_parameter("col", color)
	r.material = _edge_mat
	_edge.add_child(r)
	add_child(_edge)


func _process(delta: float) -> void:
	_t += delta
	var k := clampf(_t / maxf(duration, 0.1), 0.0, 1.0)
	# Пульс ускоряется: от ~1,3 до ~5 вспышек в секунду.
	var freq := lerpf(1.3, 5.0, k * k)
	if Settings.calm():  # щадящий режим: не чаще одной вспышки в секунду
		freq = minf(freq, 1.0)
	var pulse := 0.5 + 0.5 * sin(_t * TAU * freq)
	_edge_mat.set_shader_parameter("amount", 0.25 + 0.6 * pulse * (0.4 + 0.6 * k))
	for l in _orig:
		if is_instance_valid(l) and l.light:
			l.light.light_color = (_orig[l] as Color).lerp(color, 0.55 + 0.35 * pulse)
	_ring_t -= delta
	if _ring_t <= 0.0:
		_ring_t = lerpf(0.55, 0.2, k)
		_spawn_ring()


func _spawn_ring() -> void:
	var m := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(1.0, 1.0)
	m.mesh = q
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_texture = _ring_tex
	mat.albedo_color = color
	mat.no_depth_test = false
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(m)
	m.scale = Vector3.ONE * 0.4
	var tw := m.create_tween()
	tw.tween_property(m, "scale", Vector3.ONE * 6.0, 1.1).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(mat, "albedo_color:a", 0.0, 1.1)
	tw.tween_callback(m.queue_free)


func _exit_tree() -> void:
	for l in _orig:
		if is_instance_valid(l) and l.light:
			l.light.light_color = _orig[l]


static func _make_ring() -> Texture2D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.78, 0.86, 0.94, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 0.2), Color(1, 1, 1, 0)])
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = 256
	t.height = 256
	return t
