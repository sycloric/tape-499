import bpy, sys, math, os
from mathutils import Vector
args = sys.argv[sys.argv.index("--") + 1:]
blend, outdir = args[0], args[1]
shots = args[2].split(",")  # имя:кадр:угол
bpy.ops.wm.open_mainfile(filepath=blend)
sc = bpy.context.scene
sc.render.engine = "CYCLES"
sc.cycles.samples = 24
sc.cycles.device = "CPU"
sc.render.resolution_x, sc.render.resolution_y = 360, 540
sc.render.film_transparent = False
w = bpy.data.worlds.new("W"); sc.world = w; w.use_nodes = True
w.node_tree.nodes["Background"].inputs[0].default_value = (0.05, 0.05, 0.06, 1)
cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam")); sc.collection.objects.link(cam); sc.camera = cam
cam.data.lens = 50
for loc, e in (((2, -3, 3), 900), ((-3, -1, 2), 300), ((0, 3, 2.5), 500)):
    l = bpy.data.objects.new("L", bpy.data.lights.new("L", "AREA")); l.data.energy = e; l.data.size = 2
    l.location = loc; sc.collection.objects.link(l)
    d = Vector((0, 0, 1)) - Vector(loc); l.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
floor = bpy.data.objects.new("F", bpy.data.meshes.new("F"))
import bmesh
bm = bmesh.new(); bmesh.ops.create_grid(bm, x_segments=1, y_segments=1, size=4); bm.to_mesh(floor.data); bm.free()
sc.collection.objects.link(floor)
rig = bpy.data.objects["Rig"]
ad = rig.animation_data
for o in bpy.data.objects:
    if o.name.startswith("Var"):
        o.hide_render = o.name != args[3] if len(args) > 3 else o.name != "Var0"
for sh in shots:
    name, fr, ang = sh.split(":")
    for t in ad.nla_tracks:
        t.mute = True
    ad.action = bpy.data.actions[name] if name != "rest" else None
    if name == "rest":
        for pb in rig.pose.bones:
            pb.rotation_quaternion = (1, 0, 0, 0); pb.location = (0, 0, 0)
    sc.frame_set(int(fr))
    a = math.radians(float(ang))
    cam.location = (3.2 * math.sin(a), -3.2 * math.cos(a), 1.05)
    cam.rotation_euler = (math.radians(88), 0, a)
    sc.render.filepath = os.path.join(outdir, "%s_%s_%s.png" % (name, fr, ang))
    bpy.ops.render.render(write_still=True)
