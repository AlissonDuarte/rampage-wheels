"""blender -b -P build.py -- low.blend raw.glb"""
import bpy, bmesh, math, sys
from mathutils import Vector, Matrix
src,dst=sys.argv[sys.argv.index('--')+1:]
bpy.ops.wm.open_mainfile(filepath=src)
obj,=[o for o in bpy.data.objects if o.type=='MESH']
for o in list(bpy.data.objects):
    if o!=obj: bpy.data.objects.remove(o,do_unlink=True)
for im in bpy.data.images:
    target=4096 if im.colorspace_settings.name=='sRGB' else 1024
    if im.size[0]>target:
        im.scale(target,target)
        # Limit specular glare from the showroom lamps while keeping the original wear map.
        import numpy as np
        pixels=np.empty(4*target*target,dtype=np.float32)
        im.pixels.foreach_get(pixels)
        pixels[1::4]=.38+.62*pixels[1::4]
        im.pixels.foreach_set(pixels)
        im.update()
        im.pack()
    print(im.name, im.size[:])
bm=bmesh.new()
bm.from_mesh(obj.data)
# Coordinates below use original glTF axes. Nose at +Z.
s=5.4/1.839534
def game(x,h,z):
    return Vector((-x,z-.06288,h+.321631))*s
pivots={'chassi':Vector(),'torre':game(0,.254,-.152)}
for sign,side in ((1,'e'),(-1,'d')):
    pivots['arma_'+side]=game(sign*.069,.367,-.152)
    for end,z in [('f',.4225),('t',-.515)]:
        pivots['roda_'+end+side]=game(.301*sign,-.1485,z)
def part(c):
    x,z,h=c.x,-c.y,c.z
    side='e' if x>0 else 'd'
    if abs(x)>.214:
        for end,center in [('f',.4225),('t',-.515)]:
            if (z-center)**2+(h+.1485)**2<.179**2:
                return 'roda_'+end+side
    if abs(x)<.127 and -.35<z<.24 and h>.254:
        if h>.30 and (abs(x)>.019 or z>-.08):
            return 'arma_'+side
        if h>.29 or (z+.152)**2+x*x<.101**2:
            return 'torre'
    return 'chassi'
groups=[part(f.calc_center_median()) for f in bm.faces]
made={}
for name,p in pivots.items():
    b=bm.copy()
    bmesh.ops.delete(b,geom=[f for f,k in zip(b.faces,groups) if k!=name],context='FACES')
    bmesh.ops.delete(b,geom=[v for v in b.verts if not v.link_faces],context='VERTS')
    for v in b.verts:
        v.co=game(v.co.x,v.co.z,-v.co.y)-p
    b.normal_update()
    me=bpy.data.meshes.new(name)
    b.to_mesh(me)
    b.free()
    me.materials.append(obj.data.materials[0])
    o=bpy.data.objects.new(name,me)
    bpy.context.scene.collection.objects.link(o)
    made[name]=o
    o.location=p
    if name.startswith('arma'):
        o.parent=made['torre']
        o.location=p-pivots['torre']
    bpy.ops.object.select_all(action='DESELECT')
    bpy.context.view_layer.objects.active=o
    o.select_set(True)
    bpy.ops.object.shade_smooth_by_angle(angle=math.radians(42))
    print(name,len(me.polygons),p,list(o.dimensions))
bm.free()
bpy.data.objects.remove(obj,do_unlink=True)
bpy.ops.export_scene.gltf(filepath=dst,export_format='GLB',export_image_format='JPEG',export_image_quality=97,export_yup=True)
