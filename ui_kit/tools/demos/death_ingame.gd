extends RefCounted
## Проверка экрана смерти поверх настоящей сцены игры (game.tscn внутри стенда).

func run(s) -> void:
	var g: Node = s.get_node("/root/Game")
	g.room = 0
	var game: Node = load(g.GAME).instantiate()
	s.add_child(game)
	await s.wait(5.0)
	await s.shot("ingame_0_before")
	game.kill("rage")
	await s.wait(0.15)
	await s.shot("ingame_1_scare")
	await s.wait(1.15)
	await s.shot("ingame_2_freeze")
	await s.wait(3.0)
	await s.shot("ingame_3_final")
