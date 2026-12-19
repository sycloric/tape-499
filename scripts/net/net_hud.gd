class_name NetHud
extends CanvasLayer
## Интерфейс кооператива поверх игры: список напарников справа сверху
## (ник, здоровье, дверь, пинг, мёртв или в шкафу) и полоса наблюдения
## внизу, пока ты мёртв.

var session: Node
var spectating := false
var spectate_nick := ""
var spectate_color := Color.WHITE
var revive_room := -1
var _panel: _Team
var _banner: _Banner


func _ready() -> void:
	layer = 31
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	_panel = _Team.new()
	_panel.hud = self
	_panel.anchor_left = 1.0
	_panel.anchor_right = 1.0
	_panel.offset_left = -262
	_panel.offset_right = -36
	_panel.offset_top = 132
	_panel.offset_bottom = 132 + 4 * 32 + 30
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_panel)
	_banner = _Banner.new()
	_banner.hud = self
	_banner.anchor_left = 0.5
	_banner.anchor_right = 0.5
	_banner.anchor_top = 0.0
	_banner.anchor_bottom = 0.0
	_banner.offset_left = -300
	_banner.offset_right = 300
	_banner.offset_top = 34
	_banner.offset_bottom = 100
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner.visible = false
	root.add_child(_banner)


func _process(_delta: float) -> void:
	_banner.visible = spectating
	# Пока открыта подсказка управления, список не мешает ей.
	var game_hud = session.game.hud if session and session.game else null
	_panel.visible = not (game_hud and game_hud._help and game_hud._help.visible)
	_panel.queue_redraw()
	if spectating:
		_banner.queue_redraw()


## Строки списка: [{nick, color, hp, room, alive, hidden, ping, me}]
func rows() -> Array:
	return session.team_rows() if session else []


class _Team extends Control:
	var hud: NetHud

	func _draw() -> void:
		var rows: Array = hud.rows()
		if rows.size() <= 1:
			return
		var font := UIStyle.mono(true)
		var small := UIStyle.mono()
		var y := 0.0
		var w := size.x
		var head := tr("NET_HUD_TEAM").to_upper()
		draw_rect(Rect2(0, 0, w, 24 + rows.size() * 32 + 6), Color(0.043, 0.039, 0.031, 0.78))
		draw_rect(Rect2(0, 0, 2, 24 + rows.size() * 32 + 6), UIStyle.AMBER)
		draw_string(small, Vector2(10, 17), head, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, UIStyle.AMBER)
		y = 26.0
		for r in rows:
			var col: Color = r["color"]
			var dead: bool = not r["alive"]
			var name_col := UIStyle.BONE if not dead else UIStyle.BONE_DIM
			draw_rect(Rect2(10, y + 6, 9, 9), col if not dead else Color(col, 0.35))
			var name: String = r["nick"]
			if r.get("me", false):
				name += " " + tr("NET_HUD_YOU")
			draw_string(font, Vector2(26, y + 16), name, HORIZONTAL_ALIGNMENT_LEFT, 124, 16, name_col)
			var right := ""
			if dead:
				right = tr("NET_HUD_DEAD")
			elif r.get("hidden", false):
				right = tr("NET_HUD_HIDDEN")
			elif int(r.get("room", -1)) >= 0:
				right = "%03d" % int(r["room"])
			var rc := UIStyle.SIGNAL_RED if dead else UIStyle.BONE_DIM
			draw_string(small, Vector2(w - 94, y + 16), right, HORIZONTAL_ALIGNMENT_RIGHT, 84, 13, rc)
			# Здоровье тонкой полосой под ником.
			var hp := clampf(float(r.get("hp", 0)) / 100.0, 0.0, 1.0)
			draw_rect(Rect2(26, y + 22, w - 46, 3), Color(1, 1, 1, 0.1))
			if not dead:
				var hc := UIStyle.PHOSPHOR if hp > 0.5 else (UIStyle.AMBER if hp > 0.25 else UIStyle.SIGNAL_RED)
				draw_rect(Rect2(26, y + 22, (w - 46) * hp, 3), Color(hc, 0.9))
			y += 32.0


class _Banner extends Control:
	var hud: NetHud

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		UIStyle.draw_chamfer(self, r, 10.0, Color(0.043, 0.039, 0.031, 0.78), Color(UIStyle.SIGNAL_RED, 0.6), 1.0)
		var font := UIStyle.heading(560, 3)
		var small := UIStyle.mono()
		var t := tr("NET_SPECTATE_FMT") % hud.spectate_nick
		draw_string(font, Vector2(0, 28), t.to_upper(), HORIZONTAL_ALIGNMENT_CENTER, size.x, 22, hud.spectate_color)
		var sub := tr("NET_SPECTATE_HINT")
		if hud.revive_room > 0:
			sub += "   ·   " + tr("NET_REVIVE_AT_FMT") % hud.revive_room
		draw_string(small, Vector2(0, 54), sub, HORIZONTAL_ALIGNMENT_CENTER, size.x, 13, UIStyle.BONE_DIM)
