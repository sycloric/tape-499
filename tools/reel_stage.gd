extends Node3D
func run():
	seed(499)
	var world := WorldEnv.make()
	add_child(world)
	var env := world.environment
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.027
	env.volumetric_fog_temporal_reprojection_enabled = false
	env.glow_enabled = true
	env.ambient_light_energy = 0.135
	var cam := Camera3D.new()
	add_child(cam)
	cam.current = true
	var fill := OmniLight3D.new()
	cam.add_child(fill)
	fill.omni_range = 6.0
	fill.light_energy = 0.85
	var dir := OS.get_environment("REELS")
	var only := OS.get_environment("REEL_ONLY")
	for name_id in ["boss_concierge","boss_rift","zone"]:
		if only != "" and name_id != only:
			continue
		env.volumetric_fog_density = 0.015 if name_id == "boss_concierge" else 0.027
		var a: BossArena
		var door: Door
		var length := 7
		if name_id=="boss_concierge":
			a=ConciergeBoss.new()
			a.zone=2
			env.volumetric_fog_albedo=Color(0.91,0.69,0.49)
		elif name_id=="boss_rift":
			a=RiftBoss.new()
			a.zone=4
			env.volumetric_fog_albedo=Color(0.61,0.58,0.9)
		else:
			a=BossArena.new()
			length=5
		add_child(a)
		a._hud.hide()
		if name_id=="zone":
			var geo:=GeoBuilder.new()
			a.build_hall(geo,-2.1,2.1,1,-11,3.0,[],[[0,1.06,2.15]])
			a.build_hall(geo,-3,3,-11.15,-22,3.0,[[0,1.06,2.15]])
			geo.commit(a,a.mats,true)
			door=Door.new()
			door.number="---"
			door.position=Vector3(0,0,-11.04)
			a.add_child(door)
			for i in 6:
				var lamp:=Lamp.new()
				a.add_child(lamp)
				lamp.position=Vector3(0,2.99,-1-i*3.5)
				lamp.setup(Color(.91,.84,.62) if i<3 else Color(.52,.84,1),true,true,true,0.0)
			var key:=OmniLight3D.new()
			key.position=Vector3(0,1.3,-13)
			key.light_color=Color(.46,.74,1)
			key.light_energy=9
			key.omni_range=6
			a.add_child(key)
		for i in range(-20,length*24):
			var t:=maxf(0.0,i/24.0)
			var k:=smoothstep(0.0,float(length),t)
			if a is ConciergeBoss:
				var b:=a as ConciergeBoss
				var rush:=smoothstep(5.4,7.0,t)
				cam.fov=62-15*k
				cam.position=Vector3(-2.75+3.3*k,1.18+1.25*k,-5.0-15.0*k-3.2*rush)
				cam.look_at(Vector3(0,2.0+k*1.1+rush*1.9,-32))
				b.beams[0].look_at(Vector3(10*cos(t*1.14),0,-12-11*k))
				b.beams[0].light_energy=22
				b.boss.visual.set_dissolve(1.0-smoothstep(1.1,3.45,t))
				b.boss.visual.glow_energy=0.7+3.6*k
				b.boss.visual.glitch=0.02
			elif a is RiftBoss:
				var b:=a as RiftBoss
				var rush:=smoothstep(5.32,7.0,t)
				cam.position=Vector3(0.25*sin(t*1.2),1.32+0.09*cos(t),-2.1-6*k)
				cam.look_at(Vector3(0,1.54,-19))
				cam.rotation.z=0.055*sin(t*1.63)*k
				cam.fov=65+8*rush
				b.rift.position=Vector3(0,1.51,-18.6+5*k+4.3*rush)
				b.rift.scale=Vector3.ONE*(0.54+0.13*rush)
				b.rift.visual.set_dissolve(1.0-smoothstep(0.75,2.9,t))
				b.rift.visual.glow_energy=1.9+2*k
				b.rift.visual.glitch=0.025
			else:
				cam.fov=64
				cam.position=Vector3(0.1*sin(t),1.56+0.025*sin(t*9),-3.5-6*k-3.1*smoothstep(3.5,5.0,t))
				cam.look_at(Vector3(0,1.49,-16))
				door._leaf.rotation.y=smoothstep(2.5,4.2,t)*1.64
			await RenderingServer.frame_post_draw
			if i>=0:
				get_viewport().get_texture().get_image().save_png(dir.path_join("%s%03d.png"%[name_id,i]))
		print("REEL ",name_id)
		a.queue_free()
		await get_tree().process_frame
