extends RefCounted
## Демо: скример и смерть в щадящем режиме (без красной вспышки, тряски,
## расслоения и мигания) — плюс тот же момент в обычном режиме для сравнения.

func _until(s, ds: DeathScreen, t: float) -> void:
	while ds._t < t:
		await s.wait(0.01)


func run(s) -> void:
	s.fake_bg()
	var g: Node = s.get_node("/root/Game")
	var st: Node = s.get_node("/root/Settings")
	g.room = 43
	g.checkpoint = {"room": 40}
	g.deaths = 7
	g.total_time = 1234.5
	for calm in [true, false]:
		st.set_value("reduce_flashing", calm)
		var tag := "calm" if calm else "normal"
		var ds := DeathScreen.new()
		ds.monster_id = "draft"
		s.add_child(ds)
		await s.wait(0.12)
		await s.shot("death_%s_0_scare" % tag)
		await s.wait(0.5)
		await s.shot("death_%s_1_scare_late" % tag)
		await _until(s, ds, 2.05)
		await s.shot("death_%s_3_snow" % tag)
		await _until(s, ds, 4.6)
		await s.shot("death_%s_5_final" % tag)
		ds.queue_free()
		await s.wait(0.1)
	# Скример без атласа (монстр rage): лицо, красная вспышка в обычном режиме.
	for calm in [true, false]:
		st.set_value("reduce_flashing", calm)
		var d2 := DeathScreen.new()
		d2.monster_id = "rage"
		s.add_child(d2)
		await s.wait(0.1)
		await s.shot("death_rage_%s_scare" % ("calm" if calm else "normal"))
		d2.queue_free()
		await s.wait(0.1)
	st.set_value("reduce_flashing", false)
