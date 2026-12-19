extends RefCounted
## Демо экрана смерти: скример, стоп-кадр, линия, снег, сводка.
## Монстры: draft (полный цикл), echo (с иконкой-заглушкой), rage, неизвестный boss_test.

func _until(s, ds: DeathScreen, t: float) -> void:
	while ds._t < t:
		await s.wait(0.01)


func run(s) -> void:
	s.fake_bg()
	var g: Node = s.get_node("/root/Game")
	g.room = 43
	g.checkpoint = {"room": 40}
	g.deaths = 7
	g.total_time = 1234.5
	# Проверка ветки с иконкой: подсовываем любую svg как знак echo.
	UIStyle._icons["echo"] = load("res://icon.svg")
	var ds := DeathScreen.new()
	ds.monster_id = "draft"
	s.add_child(ds)
	await _until(s, ds, 0.1)
	await s.shot("death_draft_0_scare")
	await _until(s, ds, 1.2)
	await s.shot("death_draft_1_freeze")
	await _until(s, ds, 1.645)
	await s.shot("death_draft_2_line")
	await _until(s, ds, 2.05)
	await s.shot("death_draft_3_snow")
	await _until(s, ds, 2.55)
	await s.shot("death_draft_4_signal")
	await _until(s, ds, 4.6)
	await s.shot("death_draft_5_final")
	ds.queue_free()
	for id in ["echo", "rage", "boss_test", "controls"]:
		g.room = 187 if id == "rage" else 9
		g.checkpoint = {"room": 180 if id == "rage" else 0}
		var d := DeathScreen.new()
		d.monster_id = id
		s.add_child(d)
		await _until(s, d, 0.15)
		if id == "boss_test":
			await s.shot("death_%s_0_scare" % id)
		await _until(s, d, 0.7)
		d.skip()
		await _until(s, d, 4.6)
		await s.shot("death_%s_5_final" % id)
		d.queue_free()
		await s.wait(0.05)
