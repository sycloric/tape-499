class_name JumpscareLayer
extends CanvasLayer
## Скример на весь экран: монстр бросается в камеру (кадры отрендерены
## в Blender), рваные помехи, расслоение цвета, вспышка и тряска.

signal finished

const SHADER := preload("res://shaders/monsters/jumpscare.gdshader")

var monster_id := "draft"
var fps := 26.0
var _rect: TextureRect
var _mat: ShaderMaterial
var _t := 0.0
var _frames := 1
var _shake := 1.0
var _done := false
var _calm_atlas: AtlasTexture   # щадящий режим: кадры без шейдера помех
var _cols := 1
var _rows := 1


func _ready() -> void:
	layer = 96
	process_mode = Node.PROCESS_MODE_ALWAYS
	var bg := ColorRect.new()
	bg.color = Color.BLACK
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	_rect = TextureRect.new()
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_rect.stretch_mode = TextureRect.STRETCH_SCALE
	_rect.texture = PlaceholderTexture2D.new()
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
	var info := MonsterAtlas.clip(monster_id, "jumpscare")
	if not info.is_empty():
		_mat.set_shader_parameter("atlas", load(info["path"]))
		_mat.set_shader_parameter("cols", info["cols"])
		_mat.set_shader_parameter("rows", info["rows"])
		_frames = int(info["frames"])
	_mat.set_shader_parameter("flash_color", Monster.COLORS.get(monster_id, Color.RED))
	_rect.material = _mat
	add_child(_rect)
	# щадящий режим: тот же монстр и звук, но без вспышки, помех и тряски
	if Settings.calm() and not info.is_empty():
		var tex: Texture2D = load(info["path"])
		_cols = int(info["cols"])
		_rows = int(info["rows"])
		_calm_atlas = AtlasTexture.new()
		_calm_atlas.atlas = tex
		_rect.material = null
		_rect.texture = _calm_atlas
		_set_calm_frame(0)
	var snd := "res://assets/audio/sfx/mon_jumpscare_%s.ogg" % monster_id
	if ResourceLoader.exists(snd):
		Audio.play_2d(snd, 4.0, 1.0, &"Scare")
	else:
		Audio.play_2d("el_jumpscare", 2.0, 1.0, &"Scare")
	Audio.play_2d("res://assets/audio/sfx/mon_sting.ogg", 0.0, 1.0, &"Scare")


## Щадящий режим: кадр атласа в AtlasTexture.
func _set_calm_frame(f: int) -> void:
	var tex := _calm_atlas.atlas
	var cw := float(tex.get_width()) / _cols
	var ch := float(tex.get_height()) / _rows
	f = clampi(f, 0, _frames - 1)
	_calm_atlas.region = Rect2((f % _cols) * cw, (f / _cols) * ch, cw, ch)


func _process(delta: float) -> void:
	_t += delta
	if _calm_atlas != null:  # щадящий режим: один плавный наезд камеры
		_set_calm_frame(int(_t * fps))
		var k := clampf(_t / (float(_frames) / fps + 0.35), 0.0, 1.0)
		_rect.pivot_offset = _rect.size * 0.5
		_rect.scale = Vector2.ONE * (1.0 + 0.08 * ease(k, 0.5))
		if not _done and _t > float(_frames) / fps + 0.35:
			_done = true
			finished.emit()
		return
	var f := int(_t * fps)
	_mat.set_shader_parameter("frame", mini(f, _frames - 1))
	_mat.set_shader_parameter("flash", clampf(1.0 - _t * 8.0, 0.0, 1.0) * 0.6 + (0.2 if f % 9 == 4 else 0.0))
	_mat.set_shader_parameter("intensity", clampf(0.6 + _t * 0.8, 0.0, 1.4))
	_shake = 1.0 if _t < 1.1 else move_toward(_shake, 0.0, delta * 3.0)
	_rect.position = Vector2(randf_range(-1, 1), randf_range(-1, 1)) * 22.0 * _shake
	_rect.scale = Vector2.ONE * (1.0 + 0.04 * _shake)
	if not _done and _t > float(_frames) / fps + 0.35:
		_done = true
		finished.emit()
