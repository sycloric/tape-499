import bpy, sys, math
from mathutils import Vector
names = sys.argv[sys.argv.index("--")+1:]
for n in names:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=f"/root/game/assets/models/{n}.glb")
    objs=[o for o in bpy.data.objects if o.type=='MESH']
    mn=Vector((1e9,)*3); mx=Vector((-1e9,)*3)
    for o in objs:
        for c in o.bound_box:
            w=o.matrix_world@Vector(c); mn=Vector(map(min,mn,w)); mx=Vector(map(max,mx,w))
    ctr=(mn+mx)/2; size=(mx-mn).length
    cam=bpy.data.objects.new("cam", bpy.data.cameras.new("cam")); bpy.context.scene.collection.objects.link(cam)
    d=Vector((0.9,-1.6,0.8)).normalized()*size*1.25
    cam.location=ctr+d
    cam.rotation_euler=(ctr-cam.location).to_track_quat('-Z','Y').to_euler()
    cam.data.lens=45; cam.data.clip_start=0.001
    bpy.context.scene.camera=cam
    for loc,e in (((2,-3,4),400),((-3,-1,2),150),((0,3,3),200)):
        l=bpy.data.objects.new("l", bpy.data.lights.new("l","AREA")); l.data.energy=e*size*size; l.data.size=size*2
        l.location=ctr+Vector(loc)*size; l.rotation_euler=(ctr-l.location).to_track_quat('-Z','Y').to_euler()
        bpy.context.scene.collection.objects.link(l)
    w=bpy.data.worlds.new("w"); bpy.context.scene.world=w; w.use_nodes=True
    w.node_tree.nodes["Background"].inputs[0].default_value=(0.05,0.05,0.06,1)
    s=bpy.context.scene; s.render.engine='CYCLES'; s.cycles.samples=24; s.cycles.device='CPU'
    s.render.resolution_x=360; s.render.resolution_y=360; s.render.filepath=f"/tmp/prev/{n}.png"
    bpy.ops.render.render(write_still=True)
    print("RENDERED", n)
