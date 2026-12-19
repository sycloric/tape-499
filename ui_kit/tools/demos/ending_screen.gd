extends RefCounted
## Демо финала: вспышка, титры (заголовок, отчёт счётчиками, авторы), карточка конца.

func run(s) -> void:
	s.fake_bg()
	var g: Node = s.get_node("/root/Game")
	g.total_time = 5025.0
	g.deaths = 12
	var es := EndingScreen.new()
	s.add_child(es)
	await s.wait(0.5)
	await s.shot("end_0_flash")
	await s.wait(3.2)
	await s.shot("end_1_title")
	# Перематываем титры вручную к отчёту.
	var roll: Control = es._roll
	var strip: Control = es._strip
	roll.position.y = 250.0 - strip.position.y
	await s.wait(1.9)
	await s.shot("end_2_report")
	roll.position.y = -roll.size.y + 420.0
	await s.wait(0.3)
	await s.shot("end_3_credits")
	es.skip_to_end()
	await s.wait(1.2)
	await s.shot("end_4_final")
