extends SceneTree
# Pictures of the two 3D monsters for the site. Output: SHOT_OUT/mannequin.png, puppeteer.png
const N := 1152
const SETS := {
	"mannequin": {"model": "effigy", "eye": Color(1.0, 0.93, 0.75), "smoke": Color(0.07, 0.05, 0.035), "rim": Color(1, .45, .22), "mask": Vector3(-0.1, 0.12, -0.3), "l": Vector3(-0.45, 0, -0.3), "r": Vector3(-0.6, 0, 0.2), "mid": Vector3(0.02, 1.2, 0), "size": 1.85, "key": 0.75, "yaw": 0.3},
	"puppeteer": {"model": "marionette", "eye": Color(1.0, 0.13, 0.06), "smoke": Color(0.09, 0.01, 0.01), "rim": Color(1, .14, .08), "mask": Vector3(-0.05, -0.1, 0.2), "l": Vector3(-0.2, 0, -0.16), "r": Vector3(-0.2, 0, 0.16), "mid": Vector3(0, 1.58, 0), "size": 1.5, "key": 1.5, "yaw": -0.22},
}
func _initialize():
	await process_frame
	for id in SETS:
		var s: Dictionary = SETS[id]
		var vp := SubViewport.new()
		vp.size = Vector2i(N, N)
		vp.transparent_bg = true
		vp.own_world_3d = true
		vp.msaa_3d = Viewport.MSAA_8X
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		root.add_child(vp)
		var env := Environment.new()
		env.background_mode = Environment.BG_COLOR
		env.background_color = Color(0, 0, 0, 0)
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = Color(0.6, 0.45, 0.45)
		env.ambient_light_energy = 0.12
		env.ssao_enabled = true
		env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
		var we := WorldEnvironment.new()
		we.environment = env
		vp.add_child(we)
		var b: Node3D = (load("res://assets/models/%s.glb" % s.model) as PackedScene).instantiate()
		vp.add_child(b)
		b.rotation.y = s.yaw
		var mask: Node3D = b.find_child("Mask", true, false)
		mask.rotation = s.mask
		b.find_child("ArmL", true, false).rotation = s.l
		b.find_child("ArmR", true, false).rotation = s.r
		for q in [[Vector3(-58, 38, 0), Color(1, .84, .64), s.key], [Vector3(-12, -145, 0), s.rim, 2.4], [Vector3(-8, 140, 0), Color(.45, .55, .9), 0.5]]:
			var l := DirectionalLight3D.new()
			l.rotation_degrees = q[0]
			l.light_color = q[1]
			l.light_energy = q[2]
			l.shadow_enabled = true
			vp.add_child(l)
		var cam := Camera3D.new()
		cam.fov = 24
		vp.add_child(cam)
		cam.position = s.mid + Vector3(0, -0.35, s.size * 0.5 / tan(deg_to_rad(12)))
		cam.look_at(s.mid)
		for i in 24:
			await process_frame
		var eyes := []
		print(id, " mask origin ", mask.position)
		for x in [-0.048, 0.048]:
			var p := Vector3(x, 1.925, 0.12)
			if mask.position.length() > 0.5:
				p -= mask.position
			eyes.append(cam.unproject_position(mask.global_transform * p) / N)
		var img := vp.get_texture().get_image()
		img.convert(Image.FORMAT_RGBA8)
		img.resize(384, 384, Image.INTERPOLATE_LANCZOS)
		var fn := FastNoiseLite.new()
		fn.seed = 499
		fn.frequency = 0.011
		fn.fractal_octaves = 4
		for y in 384:
			for x in 384:
				var uv := Vector2(x, y) / 384.0
				var c := img.get_pixel(x, y)
				var edge := smoothstep(0.0, 0.07, minf(uv.x, 1.0 - uv.x)) * smoothstep(0.0, 0.06, uv.y)
				var a := c.a * (1.0 - smoothstep(0.80, 0.98, uv.y)) * edge
				var d := Vector2((uv.x - 0.5) * 1.15, uv.y - 0.52).length()
				var k := clampf((fn.get_noise_2d(x, y) + 0.42) * 1.5, 0.0, 1.0) * (1.0 - smoothstep(0.2, 0.47, d)) * 0.8
				var out_a := a + k * (1.0 - a)
				var sm: Color = s.smoke
				var rgb := Vector3(c.r, c.g, c.b) * a + Vector3(sm.r, sm.g, sm.b) * k * (1.0 - a)
				if out_a > 0.0:
					rgb /= out_a
				var g := 0.0
				for e: Vector2 in eyes:
					var r := (uv - e).length()
					g += exp(-r * r / 0.00009) * 0.9 + exp(-r * r / 0.0011) * 0.3
				g = minf(g, 1.0)
				var ec: Color = s.eye
				rgb += Vector3(ec.r, ec.g, ec.b) * g
				img.set_pixel(x, y, Color(minf(rgb.x, 1), minf(rgb.y, 1), minf(rgb.z, 1), maxf(out_a, g)))
		img.save_png(OS.get_environment("SHOT_OUT") + "/" + id + ".png")
	quit()
