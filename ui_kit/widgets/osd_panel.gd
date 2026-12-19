class_name OsdPanel
extends PanelContainer
## Панель «экрана камеры»: тёмное стекло, тонкая рамка, янтарные уголки
## видоискателя и полоска-шапка: слева код главы «CH-02 ▸ НАСТРОЙКИ»,
## справа бегущий таймкод. open()/close() — анимация включения кинескопа.

signal opened
signal closed_anim_done

## Код главы в шапке (CH-01…).
@export var chapter := "CH-01"
## Ключ перевода или текст заголовка шапки. Пусто — без шапки.
@export var header := ""
## Цвет уголков.
@export var bracket_color := UIStyle.AMBER
## Показывать таймкод справа в шапке.
@export var show_timecode := true

const HEADER_H := 26.0

var _t := 0.0
var _bk := 1.0   ## 0..1 — уголки разъехались по углам


func _init(chapter_code := "CH-01", header_key := "") -> void:
	chapter = chapter_code
	header = header_key


func _ready() -> void:
	UIStyle.ensure_strings()
	var sb := UIStyle.panel_box(UIStyle.PANEL_FILL, 0.16, 20.0)
	if header != "":
		sb.content_margin_top = 20.0 + HEADER_H
	add_theme_stylebox_override("panel", sb)
	mouse_filter = Control.MOUSE_FILTER_STOP


func open() -> void:
	visible = true
	_bk = 0.0
	await get_tree().process_frame
	UIStyle.sfx("open")
	var tw := UIStyle.crt_open(self)
	tw.chain().tween_property(self, "_bk", 1.0, 0.22).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tw.finished.connect(func(): opened.emit())


func close() -> void:
	UIStyle.sfx("close")
	var tw := UIStyle.crt_close(self)
	tw.finished.connect(func():
		visible = false
		scale = Vector2.ONE
		modulate.a = 1.0
		closed_anim_done.emit())


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	UIStyle.draw_scanlines(self, r.grow(-1), 0.06, 3.0)
	# Уголки: стартуют от центра и разъезжаются.
	var c := r.get_center()
	var e := ease(_bk, -2.4)
	var br := Rect2(c.lerp(r.position, e) - Vector2(4, 4) * e, (r.size + Vector2(8, 8)) * e)
	UIStyle.draw_brackets(self, br, 16.0, 2.0, bracket_color)
	if header == "":
		return
	# Шапка.
	var hr := Rect2(1, 1, size.x - 2, HEADER_H)
	draw_rect(hr, Color(UIStyle.BONE, 0.06))
	draw_rect(Rect2(1, HEADER_H + 1, size.x - 2, 1), Color(UIStyle.BONE, 0.14))
	var f := UIStyle.mono(true)
	var fs := 13
	var y := HEADER_H * 0.5 + fs * 0.38 + 1
	# Мигающая точка записи перед кодом главы.
	if fmod(_t, 1.2) < 0.75:
		draw_circle(Vector2(16, HEADER_H * 0.5 + 1), 3.5, UIStyle.SIGNAL_RED)
	var left := "%s  ›  %s" % [chapter, tr(header).to_upper()]
	var right := UIStyle.timecode(_t, true) if show_timecode else ""
	var rw := f.get_string_size(right, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	draw_string(f, Vector2(28, y), left, HORIZONTAL_ALIGNMENT_LEFT, size.x - rw - 60, fs, UIStyle.BONE_DIM)
	if right != "":
		draw_string(f, Vector2(size.x - rw - 14, y), right, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(UIStyle.BONE_DIM, 0.8))
