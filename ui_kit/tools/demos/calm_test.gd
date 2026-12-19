extends RefCounted
## Проверка щадящего режима: источники мерцания (лампы, мерцающий свет,
## фонарик) работают в реальном времени, каждый кадр снимается яркость
## (доля от обычной), затем считаем «вспышки» как в WCAG 2.3.1: пара
## противоположных изменений яркости на 10 % и больше. В щадящем режиме
## должно быть не больше 3 вспышек в любую секунду.
## Запуск: shot.tscn -- --demo=calm_test --out=/tmp/x

const SECONDS := 6.0
const THRESHOLD := 0.1
const LIMIT := 3.0

var _nodes := {}   # имя -> [узел, функция чтения яркости, база]


func run(s) -> void:
	var st: Node = s.get_node("/root/Settings")
	var res := {}
	for calm in [false, true]:
		st.set_value("reduce_flashing", calm)
		res[calm] = await _measure(s)
	st.set_value("reduce_flashing", false)
	print("")
	print("CALM TEST  (max flashes in any 1 s window; limit for calm = %d)" % int(LIMIT))
	print("%-26s %10s %10s %12s %12s" % ["source", "normal", "calm", "maxd/dt nrm", "maxd/dt calm"])
	var ok := true
	for name in res[false]:
		var a: Dictionary = res[false][name]
		var b: Dictionary = res[true][name]
		print("%-26s %10.1f %10.1f %12.1f %12.1f" % [name, a["flashes"], b["flashes"], a["rate"], b["rate"]])
		if b["flashes"] > LIMIT:
			ok = false
	print("CALM TEST RESULT: ", "PASS" if ok else "FAIL")


func _measure(s) -> Dictionary:
	var world := Node3D.new()
	s.add_child(world)
	var probes := {}
	# Лампа: мигание перед монстром (как в _warn_draft).
	var l1 := Lamp.new()
	world.add_child(l1)
	l1.setup(Color(1, 0.95, 0.8), true, false, true, 0.37)
	l1.hard_flicker(SECONDS)
	probes["lamp hard_flicker"] = func() -> float: return l1.light.light_energy / 1.35
	# «Больная» лампа.
	var l2 := Lamp.new()
	world.add_child(l2)
	l2.setup(Color(1, 0.95, 0.8), true, false, true, 0.71)
	l2.broken = true
	probes["lamp broken"] = func() -> float: return l2.light.light_energy / 1.35
	# Случайное событие «лампы мигают».
	var l3 := Lamp.new()
	world.add_child(l3)
	l3.setup(Color(1, 0.95, 0.8), true, false, true, 0.13)
	l3.flicker_burst(SECONDS)
	probes["lamp flicker_burst"] = func() -> float: return l3.light.light_energy / 1.35
	# Включение лампы со «стартером» (каждые 1.5 с заново).
	var l4 := Lamp.new()
	world.add_child(l4)
	l4.setup(Color(1, 0.95, 0.8), true, false, false, 0.5)
	l4.switch_on(0.0)
	probes["lamp switch_on (x4)"] = func() -> float: return l4.light.light_energy / 1.35
	# Мерцающий свет (flicker_light.gd), частые провалы.
	var fl := OmniLight3D.new()
	fl.set_script(load("res://scripts/flicker_light.gd"))
	fl.light_energy = 2.0
	fl.set("flicker_chance_per_sec", 1.0)
	world.add_child(fl)
	probes["flicker_light"] = func() -> float: return fl.light_energy / 2.0
	var fd := OmniLight3D.new()
	fd.set_script(load("res://scripts/flicker_light.gd"))
	fd.light_energy = 2.0
	fd.set("flicker_chance_per_sec", 1.0)
	fd.set("dead_mode", true)
	world.add_child(fd)
	probes["flicker_light dead_mode"] = func() -> float: return fd.light_energy / 2.0
	# Фонарик: принудительные провалы.
	var fls: Node3D = load("res://scenes/flashlight.tscn").instantiate()
	world.add_child(fls)
	probes["flashlight flicker"] = func() -> float: return (fls.get("beam") as Light3D).light_energy / float(fls.get("beam_energy"))
	await s.wait(0.3)

	var samples := {}
	for k in probes:
		samples[k] = []
	var t0 := Time.get_ticks_msec()
	var times: Array[float] = []
	var restart := 1.5
	while true:
		await s.get_tree().process_frame
		var t := (Time.get_ticks_msec() - t0) * 0.001
		if t > SECONDS:
			break
		if t > restart:
			restart += 1.5
			l4.switch_off()
			l4.switch_on(0.0)
		# держим фонарик в провале: каждые 0.8 с новый
		if float(fls.get("_flicker_left")) <= 0.0 and fmod(t, 0.8) < 0.05:
			fls.set("_flicker_left", 0.5)
		times.append(t)
		for k in probes:
			(samples[k] as Array).append(float((probes[k] as Callable).call()))
	var out := {}
	for k in probes:
		out[k] = _analyse(times, samples[k])
	world.queue_free()
	await s.wait(0.1)
	return out


## Считает вспышки (пары противоположных изменений ≥ THRESHOLD) в худшем
## окне 1 с и наибольшую скорость изменения яркости (доля/с).
func _analyse(times: Array[float], v: Array) -> Dictionary:
	var trans: Array[float] = []
	var ext: float = v[0]
	var dir := 0
	var rate := 0.0
	for i in range(1, v.size()):
		var x: float = v[i]
		var dt: float = maxf(times[i] - times[i - 1], 0.001)
		rate = maxf(rate, absf(x - float(v[i - 1])) / dt)
		if dir >= 0:
			if x > ext:
				ext = x
			elif ext - x >= THRESHOLD:
				trans.append(times[i])
				dir = -1
				ext = x
		if dir < 0:
			if x < ext:
				ext = x
			elif x - ext >= THRESHOLD:
				trans.append(times[i])
				dir = 1
				ext = x
	var worst := 0
	for i in trans.size():
		var n := 0
		for j in range(i, trans.size()):
			if trans[j] - trans[i] < 1.0:
				n += 1
		worst = maxi(worst, n)
	return {"flashes": worst * 0.5, "rate": rate}
