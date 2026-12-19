extends Node
## Настройки игры: язык, графика, звук, управление. Хранятся в user://settings.cfg.
## Пресеты качества подстраивают рендер под слабые и мощные ПК.
## Любой экран, где есть 3D-мир, вызывает register_environment(), чтобы
## изменения применялись сразу, без перезапуска.

signal changed

const PATH := "user://settings.cfg"
const OVERRIDE_PATH := "user://override.cfg"

enum Quality { LOW, MEDIUM, HIGH, ULTRA }
const QUALITY_KEYS := ["Q_LOW", "Q_MEDIUM", "Q_HIGH", "Q_ULTRA"]
const LANGUAGES := ["en", "ru"]
const LANGUAGE_NAMES := ["English", "Русский"]
## Разрешения кадра 4:3. Индекс сохраняется в настройках, поэтому старые
## значения 0..3 не трогаем, новые — только в конец.
const RESOLUTIONS := [Vector2i(640, 480), Vector2i(960, 720), Vector2i(1440, 1080), Vector2i(1920, 1440), Vector2i(2880, 2160)]
## Те же ступени по высоте для широкого кадра 16:9 (индекс общий).
const RESOLUTIONS_WIDE := [Vector2i(854, 480), Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(2560, 1440), Vector2i(3840, 2160)]
## Подписи ступеней: под какой монитор они.
const RES_TAGS := ["", "", "Full HD", "2K", "4K"]
const RES_TAGS_WIDE := ["", "HD", "Full HD", "2K", "4K"]
const FRAMES := ["4:3", "16:9"]
## Ступень разрешения в пресете: «не выше этой», NATIVE — по монитору.
const NATIVE := 99
const FPS_LIMITS := [0, 30, 60, 75, 120, 144, 165, 240]
const BASE_SIZE := Vector2i(960, 720)

## Значения по каждому пресету. Ключи совпадают с ключами data.
const PRESETS := {
	Quality.LOW: {"render_scale": 0.6, "upscaler": 1, "shadows": false, "fog": false, "ssao": false,
		"ssil": false, "aa": 1, "light_density": 0.5, "resolution": 1, "glow": true},
	Quality.MEDIUM: {"render_scale": 0.8, "upscaler": 1, "shadows": true, "fog": false, "ssao": true,
		"ssil": false, "aa": 1, "light_density": 0.75, "resolution": 1, "glow": true},
	Quality.HIGH: {"render_scale": 1.0, "upscaler": 1, "shadows": true, "fog": true, "ssao": true,
		"ssil": true, "aa": 2, "light_density": 1.0, "resolution": NATIVE, "glow": true},
	Quality.ULTRA: {"render_scale": 1.0, "upscaler": 2, "shadows": true, "fog": true, "ssao": true,
		"ssil": true, "aa": 2, "light_density": 1.0, "resolution": NATIVE, "glow": true},
}

var data := {
	"language": "",
	"quality": -1,
	"render_scale": 1.0,
	"upscaler": 1,
	"resolution": 1,
	"frame": "4:3",
	"display_detected": false,
	"shadows": true,
	"fog": true,
	"ssao": true,
	"ssil": true,
	"glow": true,
	"aa": 2,
	"light_density": 1.0,
	"vsync": true,
	"fps_limit": 0,
	"fullscreen": true,
	"show_fps": false,
	"vhs": true,
	"vhs_strength": 1.0,
	"brightness": 1.0,
	"renderer": "forward_plus",
	"master": 0.85,
	"music": 0.7,
	"ambience": 0.8,
	"sfx": 0.9,
	"ui": 0.8,
	"sensitivity": 1.0,
	"invert_y": false,
	"fov": 72.0,
	"head_bob": true,
	# щадящий режим: меньше вспышек и мерцания (для светочувствительных игроков)
	"reduce_flashing": false,
	# админ-панель по Insert (строка в настройках видна только при допуске, см. AdminAccess)
	"admin_panel": false,
}

var _environments: Array[Environment] = []
var _window_frame := ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	load_settings()
	if str(data["language"]) == "":
		data["language"] = "ru" if OS.get_locale_language() in ["ru", "uk", "be", "kk"] else "en"
	if int(data["quality"]) < 0:
		apply_preset(detect_quality(), false)
	elif not bool(data["display_detected"]):
		# Старые настройки: разрешение раньше не влияло на картинку, теперь
		# влияет — пересобираем выбранный пресет под этот монитор.
		if int(data["quality"]) >= 0:
			apply_preset(int(data["quality"]), false)
		elif int(data["resolution"]) == 0:
			data["resolution"] = 1
	if str(data["frame"]) not in FRAMES:
		data["frame"] = "4:3"
	data["display_detected"] = true
	data["renderer"] = _read_renderer_override()
	apply_all()
	save_settings()


# ---------------------------------------------------------------- доступ

func get_value(key: String) -> Variant:
	return data.get(key)


func set_value(key: String, value: Variant, save := true) -> void:
	data[key] = value
	if key == "frame" and str(value) not in FRAMES:
		data[key] = "4:3"
	if key in ["render_scale", "upscaler", "resolution", "shadows", "fog", "ssao", "ssil", "glow", "aa", "light_density"]:
		data["quality"] = _matching_preset()
	if key == "renderer":
		_write_renderer_override(str(value))
	apply_all()
	if save:
		save_settings()


func apply_preset(q: int, save := true) -> void:
	data["quality"] = q
	var vals := preset_values(q)
	for k in vals:
		data[k] = vals[k]
	apply_all()
	if save:
		save_settings()


## Подбор пресета по видеокарте: встроенная — среднее, программный рендер — низкое.
func detect_quality() -> int:
	var t := RenderingServer.get_video_adapter_type()
	var name := RenderingServer.get_video_adapter_name().to_lower()
	if t == RenderingDevice.DEVICE_TYPE_CPU or "llvmpipe" in name or "swiftshader" in name or "software" in name:
		return Quality.LOW
	if RenderingServer.get_current_rendering_method() == "gl_compatibility":
		return Quality.LOW
	if t == RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU:
		return Quality.MEDIUM
	if t == RenderingDevice.DEVICE_TYPE_DISCRETE_GPU:
		var mem_hint := "rtx 40" in name or "rtx 50" in name or "rx 7" in name or "rx 9" in name
		return Quality.ULTRA if mem_hint else Quality.HIGH
	return Quality.MEDIUM


func gpu_name() -> String:
	return RenderingServer.get_video_adapter_name()


func is_compatibility() -> bool:
	return RenderingServer.get_current_rendering_method() == "gl_compatibility"


## Значения пресета для этого монитора: ступень разрешения не выше той,
## что заполняет экран по высоте; на 2K/4K «Высокое» рисует 3D чуть
## меньше (FSR), а интерфейс остаётся чётким в родном разрешении.
func preset_values(q: int) -> Dictionary:
	var vals: Dictionary = (PRESETS[q] as Dictionary).duplicate()
	var native := native_tier()
	vals["resolution"] = mini(int(vals["resolution"]), native)
	if q == Quality.HIGH and int(vals["resolution"]) >= 3:
		vals["render_scale"] = 0.75 if int(vals["resolution"]) == 3 else 0.5
	return vals


func _matching_preset() -> int:
	for q in PRESETS:
		var ok := true
		var vals := preset_values(q)
		for k in vals:
			if not is_equal_approx(float(data[k]), float(vals[k])):
				ok = false
				break
		if ok:
			return q
	return -2 # «своё»


# ------------------------------------------------------------- кадр и разрешение

func is_wide() -> bool:
	return str(data.get("frame", "4:3")) == "16:9"


## Список разрешений текущего кадра.
func resolution_list(wide := is_wide()) -> Array:
	return RESOLUTIONS_WIDE if wide else RESOLUTIONS


func resolution_label(i: int, wide := is_wide()) -> String:
	var r: Vector2i = resolution_list(wide)[i]
	var tag: String = (RES_TAGS_WIDE if wide else RES_TAGS)[i]
	return "%d × %d" % [r.x, r.y] + ("  (%s)" % tag if tag != "" else "")


func current_resolution() -> Vector2i:
	var list := resolution_list()
	return list[clampi(int(data["resolution"]), 0, list.size() - 1)]


func screen_size() -> Vector2i:
	if DisplayServer.get_name() == "headless":
		return Vector2i(1920, 1080)
	var s := DisplayServer.screen_get_size(DisplayServer.window_get_current_screen())
	return s if s.x > 0 and s.y > 0 else Vector2i(1920, 1080)


## Самая большая ступень, которая целиком влезает в монитор (заполняет высоту).
func native_tier(wide := is_wide()) -> int:
	var s := screen_size()
	var list := resolution_list(wide)
	var best := 0
	for i in list.size():
		var r: Vector2i = list[i]
		if r.x <= s.x and r.y <= s.y:
			best = i
	return best


## Подогнать разрешение под монитор (кнопка «Авто» и первый запуск).
func fit_to_screen(save := true) -> void:
	data["resolution"] = native_tier()
	data["quality"] = _matching_preset()
	apply_all()
	if save:
		save_settings()


## Ставит контрол с раскладкой «под 960×720» в центр экрана: в 4:3 это весь
## кадр, в 16:9 — кадр 4:3 посередине. Затемнения пусть остаются на весь экран.
func center_43(c: Control) -> void:
	c.set_anchors_preset(Control.PRESET_CENTER)
	c.offset_left = -BASE_SIZE.x * 0.5
	c.offset_right = BASE_SIZE.x * 0.5
	c.offset_top = -BASE_SIZE.y * 0.5
	c.offset_bottom = BASE_SIZE.y * 0.5
	c.grow_horizontal = Control.GROW_DIRECTION_BOTH
	c.grow_vertical = Control.GROW_DIRECTION_BOTH


## Новый пустой контрол-кадр 960×720 по центру экрана, добавленный в parent.
## В него кладут элементы, расставленные абсолютными координатами кадра 4:3.
func frame_43(parent: Node) -> Control:
	var c := Control.new()
	c.name = "Frame43"
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(c)
	center_43(c)
	return c


# ------------------------------------------------------------- применение

func apply_all() -> void:
	TranslationServer.set_locale(str(data["language"]))
	_apply_window()
	_apply_viewport()
	_apply_audio()
	for env in _environments:
		if is_instance_valid(env):
			configure_environment(env)
	changed.emit()


func _apply_window() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var fs := bool(data["fullscreen"])
	var mode := DisplayServer.window_get_mode()
	var is_fs := mode == DisplayServer.WINDOW_MODE_FULLSCREEN or mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN
	if fs != is_fs:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if fs else DisplayServer.WINDOW_MODE_WINDOWED)
	if not fs and str(data["frame"]) != _window_frame:
		_fit_window_to_frame()
	_window_frame = str(data["frame"])
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if data["vsync"] else DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = int(data["fps_limit"])


## Высота картинки в пикселях окна (без чёрных полей в 4:3).
func content_pixel_height() -> float:
	var win := Vector2(get_tree().root.size)
	if win.y <= 0.0:
		return float(BASE_SIZE.y)
	if is_wide():
		return win.y
	return minf(win.y, win.x * float(BASE_SIZE.y) / float(BASE_SIZE.x))


## Масштаб 3D: высота выбранного разрешения к высоте картинки, умноженная
## на «масштаб рендера». Больше окна не рисуем (без суперсэмплинга).
func render_3d_scale() -> float:
	var res := current_resolution()
	var k := minf(float(res.y) / content_pixel_height(), 1.0)
	return clampf(k * float(data["render_scale"]), 0.1, 1.0)


func _on_window_resized() -> void:
	get_tree().root.scaling_3d_scale = render_3d_scale()


## Окно (не во весь экран) под пропорции кадра: та же высота, ширина по кадру.
func _fit_window_to_frame() -> void:
	if _window_frame == "":
		return # первый запуск: размер окна задаёт проект
	var aspect := 16.0 / 9.0 if is_wide() else 4.0 / 3.0
	var usable := DisplayServer.screen_get_usable_rect(DisplayServer.window_get_current_screen()).size
	var sz := DisplayServer.window_get_size()
	var h := mini(sz.y, int(usable.y * 0.92))
	var w := mini(roundi(h * aspect), int(usable.x * 0.96))
	h = roundi(w / aspect)
	DisplayServer.window_set_size(Vector2i(w, h))


func _apply_viewport() -> void:
	var root := get_tree().root
	# Интерфейс рисуется в родном разрешении окна (canvas_items) — шрифты чёткие
	# на 2K/4K. Координаты UI — кадр 960×720: в 4:3 с полями по бокам, в 16:9
	# кадр расширяется до краёв монитора (1280×720 в единицах UI; 16:10 и 21:9 тоже).
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.content_scale_size = BASE_SIZE
	root.content_scale_factor = 1.0
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND if is_wide() else Window.CONTENT_SCALE_ASPECT_KEEP
	if not root.size_changed.is_connected(_on_window_resized):
		root.size_changed.connect(_on_window_resized)
	var compat := is_compatibility()
	var up := int(data["upscaler"])
	if compat:
		root.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	else:
		root.scaling_3d_mode = [Viewport.SCALING_3D_MODE_BILINEAR, Viewport.SCALING_3D_MODE_FSR, Viewport.SCALING_3D_MODE_FSR2][up]
	root.scaling_3d_scale = render_3d_scale()
	root.fsr_sharpness = 0.35
	var aa := int(data["aa"])
	root.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if aa == 1 else Viewport.SCREEN_SPACE_AA_DISABLED
	root.use_taa = aa == 2 and not compat and up != 2
	root.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_DISABLED, Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X][clampi(aa, 0, 4)]
	root.positional_shadow_atlas_size = 2048 if int(data["quality"]) <= Quality.MEDIUM and int(data["quality"]) >= 0 else 4096
	root.mesh_lod_threshold = 2.0 if int(data["quality"]) == Quality.LOW else 1.0
	root.use_debanding = int(data["quality"]) >= Quality.HIGH
	var soft := RenderingServer.SHADOW_QUALITY_SOFT_LOW
	match int(data["quality"]):
		Quality.LOW: soft = RenderingServer.SHADOW_QUALITY_HARD
		Quality.HIGH: soft = RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM
		Quality.ULTRA: soft = RenderingServer.SHADOW_QUALITY_SOFT_HIGH
	RenderingServer.positional_soft_shadow_filter_set_quality(soft)
	var high := int(data["quality"]) >= Quality.HIGH or int(data["quality"]) == -2
	RenderingServer.environment_set_ssao_quality(
		RenderingServer.ENV_SSAO_QUALITY_HIGH if high else RenderingServer.ENV_SSAO_QUALITY_LOW, not high, 0.5, 2, 50.0, 300.0)
	RenderingServer.environment_set_ssil_quality(
		RenderingServer.ENV_SSIL_QUALITY_MEDIUM if high else RenderingServer.ENV_SSIL_QUALITY_LOW, true, 0.5, 4, 50.0, 300.0)
	RenderingServer.environment_set_volumetric_fog_volume_size(96 if high else 64, 96 if high else 48)
	RenderingServer.environment_set_volumetric_fog_filter_active(high)


func _apply_audio() -> void:
	_set_bus("Master", float(data["master"]))
	_set_bus("Music", float(data.get("music", 0.7)))
	_set_bus("Ambience", float(data["ambience"]))
	_set_bus("SFX", float(data["sfx"]))
	_set_bus("UI", float(data["ui"]))


func _set_bus(bus_name: String, linear: float) -> void:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx < 0:
		return
	AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(linear, 0.0001)))
	AudioServer.set_bus_mute(idx, linear <= 0.001)


## Окружение мира: туман, свечение, SSAO/SSIL по текущим настройкам.
func register_environment(env: Environment) -> void:
	if env not in _environments:
		_environments.append(env)
	configure_environment(env)


func unregister_environment(env: Environment) -> void:
	_environments.erase(env)


func configure_environment(env: Environment) -> void:
	var compat := is_compatibility()
	env.ssao_enabled = bool(data["ssao"]) and not compat
	env.ssil_enabled = bool(data["ssil"]) and not compat
	env.volumetric_fog_enabled = bool(data["fog"]) and not compat
	env.glow_enabled = bool(data["glow"])
	env.tonemap_exposure = 1.0 * float(data["brightness"])
	env.adjustment_enabled = true
	env.adjustment_brightness = lerpf(0.92, 1.12, clampf((float(data["brightness"]) - 0.6) / 0.8, 0.0, 1.0))


func shadows_enabled() -> bool:
	return bool(data["shadows"])


func light_density() -> float:
	return float(data["light_density"])


## Щадящий режим: true — убрать вспышки, стробоскоп и резкое мерцание.
func calm() -> bool:
	return bool(data.get("reduce_flashing", false))


## Щадящий режим: плавно ведёт яркость к цели (сглаживание ~0.3 с), чтобы
## свет не менялся резче нескольких раз в секунду.
func calm_follow(current: float, target: float, delta: float, speed := 3.0) -> float:
	return lerpf(current, target, 1.0 - exp(-speed * delta))


# ------------------------------------------------------- рендерер (OpenGL)

func _read_renderer_override() -> String:
	var cfg := ConfigFile.new()
	if cfg.load(OVERRIDE_PATH) == OK:
		return str(cfg.get_value("rendering", "renderer/rendering_method", "forward_plus"))
	return "forward_plus"


func _write_renderer_override(method: String) -> void:
	var cfg := ConfigFile.new()
	cfg.load(OVERRIDE_PATH)
	cfg.set_value("rendering", "renderer/rendering_method", method)
	cfg.save(OVERRIDE_PATH)


# ------------------------------------------------------------ сохранение

func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK:
		return
	for k in data:
		data[k] = cfg.get_value("settings", k, data[k])


func save_settings() -> void:
	var cfg := ConfigFile.new()
	for k in data:
		cfg.set_value("settings", k, data[k])
	cfg.save(PATH)
