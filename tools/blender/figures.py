"""Blender 5.3: --background --python figures.py -- OUT. Метры, лицо к +Z Godot."""
import bpy, bmesh, math, sys, random
from mathutils import Matrix,Vector
from pathlib import Path
from math import sin,cos,pi
out=Path(sys.argv[-1]);out.mkdir(exist_ok=True)
def V(x,y,z):return Vector((x,-z,y))
def pigment(name,rgb,metal=.0,rough=.52,light=0):
    m=bpy.data.materials.new(name);m.use_nodes=True
    p=m.node_tree.nodes.get('Principled BSDF')
    for key,val in [('Base Color',(*rgb,1)),('Roughness',rough),('Metallic',metal),('Emission Color',(*rgb,1)),('Emission Strength',light)]:p.inputs[key].default_value=val
    return m
def ball(p,r,m):
    v=bmesh.ops.create_uvsphere(bm,u_segments=16,v_segments=10,radius=1,matrix=Matrix.Translation(V(*p))@Matrix.Diagonal((r[0],r[2],r[1],1)))['verts']
    paint(v,m)
def paint(v,m):
    for f in {f for a in v for f in a.link_faces}: f.material_index=m;f.smooth=True
def rod(p,q,r,d,m):
    a,b=V(*p),V(*q);v=b-a
    mat=Matrix.Translation((a+b)*.5)@v.to_track_quat('Z','Y').to_matrix().to_4x4()
    paint(bmesh.ops.create_cone(bm,cap_ends=True,segments=10,radius1=r,radius2=d,depth=v.length,matrix=mat)['verts'],m)
def chain(points,r,m):
    for a,b in zip(points,points[1:]):rod(a,b,r,r*.98,m)
def profile(rows,m,x=0):
    prev=None
    for h,w,d,z in rows:
        ring=[bm.verts.new(V(x+w*cos(i*pi/12),h,z+d*sin(i*pi/12))) for i in range(24)]
        if prev:
            for i in range(24):
                f=bm.faces.new((prev[i-1],prev[i],ring[i],ring[i-1]));f.material_index=m;f.smooth=True
        else:bm.faces.new(ring).material_index=m
        prev=ring
    bm.faces.new(ring[::-1]).material_index=m
def savepart(name,pivot):
    global bm
    bm.normal_update()
    me=bpy.data.meshes.new(name)
    bmesh.ops.translate(bm,verts=list(bm.verts),vec=-V(*pivot))
    bm.to_mesh(me);bm.free();bm=bmesh.new()
    ob=bpy.data.objects.new(name,me);ob.location=V(*pivot)
    bpy.context.scene.collection.objects.link(ob)
    for m in mats:me.materials.append(m)
    for poly in me.polygons:
        if len(poly.vertices)>4:poly.use_smooth=False
def make(puppet):
    global bm,mats
    bpy.ops.wm.read_factory_settings(use_empty=True)
    rng=random.Random(499)
    bm=bmesh.new()
    mats=[pigment('Porcelain',(.61,.48,.32) if not puppet else (.41,.334,.265)),pigment('Socket',(.005,.004,.006),.16),pigment('Patina',(.26,.112,.037),.76,.31),pigment('Retina',(1,.035,.009) if puppet else (1,.61,.24),0,.3,4.3),pigment('Lacquer',(.121,.008,.005),.42,.35),pigment('Sinew',(.017,.014,.017))]
    shell=5 if puppet else 0
    # Талия с разрывом между пластинами, проволочный позвоночник.
    rod((0,.89,0),(0,1.8,0),.041,.033,1)
    for j in range(9):
        y=1.023+j*.073
        rod((0,y,0),(0,y+.025,0),.071,.067,2)
    profile([(1.16,.08,.085,0),(1.23,.113,.098,0),(1.37,.165,.118,0),(1.49,.205,.126,.013),(1.56,.222,.108,0),(1.61,.155,.077,0),(1.65,.064,.065,0)],shell)
    profile([(.865,.069,.074,0),(.95,.151,.108,0),(1.03,.143,.101,0),(1.08,.094,.081,0)],shell)
    for j in range(6):
        y=1.23+j*.052
        rod((0,y,.093+j*.007),(0,y+.025,.106+j*.007),.012,.011,2)
    for side in [-1,1]:
        s=side
        for j in range(5):
            y=1.23+j*.064
            chain([(s*.012,y,.114),(s*(.066+.013*j),y+.013,.11),(s*(.113+.02*j),y+.046,.026)],.009 if puppet else .003,4 if puppet else 2)
        hip=(s*.09,.92,0);knee=(s*.139,.505,.03*s);ankle=(s*.136,.095,-.061*s)
        ball(hip,(.077,.077,.076),1);rod(hip,knee,.081,.042,shell)
        ball(knee,(.054,.055,.053),2)
        mid=(s*.14,.352,.001)
        rod(knee,mid,.04,.059,shell);rod(mid,ankle,.059,.025,shell)
        ball(ankle,(.035,.043,.033),1)
        ball((ankle[0],.043,ankle[2]+.062),(.052,.042,.127),shell)
        if puppet:
            for j in range(9):
                x=s*(.018+j*.019)
                chain([(x*.6,1.14,0),(x,.81,.09*sin(j)),(x*1.45,.36+rng.random()*.36,.095*cos(j))],.015,4 if j%3==0 else 5)
    savepart('Torso',(0,0,0))
    # Лицевая маска. Скрытый шов нижней челюсти, глубокие глазницы.
    profile([(1.711,.037,.046,.045),(1.748,.068,.074,.039),(1.82,.104,.098,.023),(1.902,.121,.119,.014),(1.99,.107,.102,.001),(2.038,.069,.07,0),(2.056,.012,.016,0)],0)
    for s in [-1,1]:
        ball((s*.108,1.876,.001),(.02,.039,.031),2)
        ball((s*.045,1.904,.122),(.039,.034 if puppet else .022,.017),1)
        ball((s*.045,1.901,.14),(.006,.01,.005),3)
        for j in range(3):
            x=s*(.029+.013*j)
            chain([(x,1.89,.13),(x+.004,1.855,.121),(x-.003,1.839-.016*j,.113-j*.004)],.0027,4 if puppet else 1)
        chain([(s*.005,1.97,.109),(s*.027,1.982,.104),(s*.034,2.005,.092),(s*.059,2.016,.07)],.002,1)
        if puppet:
            for j in range(5):
                x=s*(.025+j*.022)
                rod((x,1.976,0),(x*1.92,2.27-j*.043,-.047),.018,.002,2)
                ball((x*1.92,2.27-j*.043,-.047),(.009,.011,.009),3)
    ball((0,1.797,.118),(.052,.048 if puppet else .026,.017),1)
    for j in range(-4,5):
        x=j*.009;y=1.81+.013*(j/4)**2
        rod((x,y,.133),(x,y-.01-rng.random()*.01,.136),.0044,.002,0)
    rod((0,1.933,.128),(0,1.848,.146),.008,.014,0)
    savepart('Mask',(0,1.711,0))
    for s in [-1,1]:
        shoulder=(s*.217,1.531,0)
        elbow=(s*.304,1.12,.019);wrist=(s*.38,.73,.124)
        ball(shoulder,(.071,.069,.071),2)
        rod(shoulder,elbow,.061,.036,shell)
        ball(elbow,(.046,.046,.046),1)
        rod(elbow,wrist,.047,.02,shell)
        ball(wrist,(.026,.029,.027),2)
        ball((s*.383,.677,.13),(.043,.075,.028),shell)
        for j in range(5):
            x=s*(.351+j*.016)
            a=(x,.66,.128);b=(x+s*(j-2)*.013,.548+.011*abs(j-2),.169)
            c=(b[0],b[1]-.065,.21)
            rod(a,b,.009,.006,2);rod(b,c,.007,.001,1)
        if puppet:
            for x in [.203,.305,.384]:
                y=1.54 if x<.25 else (1.12 if x<.36 else .714)
                rod((s*x,y,.09),(s*x*1.2,3.4,.09),.003,.002,4)
        savepart('ArmL' if s<0 else 'ArmR',shoulder)
    name='marionette' if puppet else 'effigy'
    bpy.ops.export_scene.gltf(filepath=str(out/(name+'.glb')),export_format='GLB',export_animations=False)
    bpy.ops.wm.save_as_mainfile(filepath=str(out/(name+'.blend')))
make(False)
make(True)
