"""Baked room vignettes for physical curtain wall panels.
Actual modeled furniture, wall relief, indoor light and shadows. Three
separate orthographic room studies provide the pane interior texture.
"""
from pathlib import Path
import math, tempfile, struct,zlib
import numpy as np
import bpy
from mathutils import Vector

ROOT=Path(__file__).resolve().parents[4]
OUT=ROOT/"assets/adventure/midnight_city/world3d"

def material(name,c,rough=.5,metal=0.,em=0.):
    m=bpy.data.materials.new(name);m.use_nodes=True
    p=m.node_tree.nodes.get("Principled BSDF")
    p.inputs["Base Color"].default_value=(*c,1)
    p.inputs["Roughness"].default_value=rough
    p.inputs["Metallic"].default_value=metal
    p.inputs["Emission Color"].default_value=(*c,1)
    p.inputs["Emission Strength"].default_value=em
    return m

def cube(name,pos,size,mat,bevel=.025):
    bpy.ops.mesh.primitive_cube_add(size=1,location=pos)
    ob=bpy.context.object;ob.name=name;ob.dimensions=size
    bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
    ob.data.materials.append(mat)
    if bevel>0:
        mod=ob.modifiers.new("Physical edge","BEVEL");mod.width=bevel;mod.segments=2
        mod=ob.modifiers.new("Weighted normals","WEIGHTED_NORMAL")
    return ob

def area(name,pos,power,color,size,target):
    light=bpy.data.lights.new(name,'AREA');light.energy=power;light.color=color;light.shape='DISK';light.size=size
    ob=bpy.data.objects.new(name,light);bpy.context.collection.objects.link(ob);ob.location=pos
    ob.rotation_euler=(Vector(target)-ob.location).to_track_quat('-Z','Y').to_euler()

def scene_room(style):
    bpy.ops.object.select_all(action='SELECT');bpy.ops.object.delete(use_global=False)
    wall=material("Warm plaster",(.34,.28,.22) if style==1 else (.21,.25,.28),.76)
    floor=material("Floor",(.19,.13,.085) if style!=2 else (.18,.20,.20),.37)
    wood=material("Walnut",(.18,.095,.045),.4)
    dark=material("Black anodized metal",(.04,.052,.06),.34,.66)
    textile=material("Textile",(.42,.36,.29) if style==1 else (.10,.16,.19),.85)
    white=material("Limestone",(.56,.52,.44),.48)
    brass=material("Brass",(.52,.32,.12),.26,.78)
    ceiling=material("Light panel",(.98,.82,.60) if style==1 else (.75,.88,1),.4,0,2.2)
    monitor=material("Monitor",(.10,.31,.44),.28,0,.5)
    W,D,H=(4.0,5.4,3.8) if style<2 else (5.4,6.0,5.1)
    cube("floor",(0,D*.5,-.07),(W,D,.14),floor,.01)
    cube("ceiling",(0,D*.5,H+.06),(W,D,.12),wall,.01)
    cube("rear wall",(0,D+.05,H*.5),(W,.13,H),wall,.015)
    for side in (-1,1):
        cube("side wall",(side*(W*.5+.05),D*.5,H*.5),(.12,D,H),wall,.015)
    # Wall paneling, slatted ceiling and genuinely shadowing furniture.
    for x in np.linspace(-W*.5+.15,W*.5-.15,12):
        cube("wall joint",(float(x),D-.036,H*.46),(.028,.055,H*.82),wood,.002)
    for y in (1.0,3.0,4.9):
        cube("ceiling light",(0,y,H-.07),(W*.58,.13,.07),ceiling,.01)
    if style==0:
        for x,y in [(-.95,2.1),(.95,3.65)]:
            cube("desk",(x,y,.91),(1.45,.68,.09),wood)
            for sx in (-.58,.58):
                cube("desk leg",(x+sx,y,.46),(.045,.52,.89),dark,.01)
            cube("screen",(x,y+.19,1.36),(.68,.064,.40),dark,.02)
            cube("screen panel",(x,y+.148,1.36),(.61,.012,.33),monitor,.003)
            cube("monitor stand",(x,y+.19,1.08),(.11,.12,.18),dark)
            cube("chair seat",(x,y-.74,.53),(.54,.57,.12),textile,.04)
            cube("chair back",(x,y-1.,.94),(.56,.15,.67),textile,.04)
            cube("chair pedestal",(x,y-.74,.27),(.12,.12,.48),dark,.02)
            cube("drawer",(x+.48,y,.49),(.34,.53,.76),wood)
        cube("conference cabinet",(0,5.03,.65),(2.9,.42,1.3),wood)
        for x in (-1.2,0,1.2):
            cube("rear plaque",(x,5.30,2.55),(.75,.06,.51),white)
        area("cool office",(0,2.7,H-.35),210,(.69,.82,1),2.9,(0,2.8,.2))
    elif style==1:
        cube("headboard",(0,4.70,1.2),(2.5,.17,1.65),wood,.08)
        cube("bed base",(0,3.38,.38),(2.15,2.6,.65),wood,.075)
        cube("mattress",(0,3.38,.76),(2.12,2.56,.26),white,.09)
        cube("duvet",(0,2.92,.94),(2.13,1.64,.13),textile,.08)
        for x in (-.55,.55):
            cube("pillow",(x,4.20,.98),(.79,.54,.18),white,.10)
        for side in (-1,1):
            cube("side table",(side*1.50,4.34,.59),(.54,.58,1.1),wood,.035)
            cube("lamp stem",(side*1.50,4.34,1.27),(.05,.05,.48),brass,.01)
            cube("lamp shade",(side*1.50,4.34,1.54),(.35,.35,.23),ceiling,.06)
            area("bedside",(side*1.5,4.18,1.38),45,(1,.65,.37),.45,(side,4.25,.7))
        cube("bench",(0,1.84,.46),(1.55,.58,.83),textile,.08)
        area("hotel key",(0,2.5,3.20),125,(1,.70,.44),2.5,(0,4.0,.3))
    else:
        for side in (-1,1):
            cube("limestone pillar",(side*2.0,2.85,H*.5),(.40,.48,H),white,.035)
            cube("brass reveal",(side*1.74,2.85,H*.5),(.055,.52,H*.88),brass,.008)
        cube("reception desk",(0,3.8,.63),(3.2,.9,1.24),white,.08)
        cube("reception fascia",(0,3.29,.74),(2.98,.09,.65),brass,.04)
        for x in (-1.8,-.9,0,.9,1.8):
            cube("pendant wire",(x,3.6,4.45),(.03,.03,1.30),dark,.008)
            cube("pendant",(x,3.6,3.75),(.32,.32,.24),ceiling,.055)
        for side in (-1,1):
            cube("lounge seat",(side*1.55,1.50,.45),(1.05,1.15,.78),textile,.09)
        area("atrium key",(0,3.5,H-.42),390,(.78,.88,1),3.8,(0,4,.4))
    area("window bounce",(0,-.4,H*.70),55,(.38,.57,1),2.9,(0,3.0,H*.4))
    bpy.ops.object.camera_add(location=(0,-4.4,H*.52))
    cam=bpy.context.object;cam.rotation_euler=(Vector((0,3.0,H*.50))-cam.location).to_track_quat('-Z','Y').to_euler()
    cam.data.type="PERSP";cam.data.lens=38 if style<2 else 29
    scene=bpy.context.scene;scene.camera=cam
    scene.world.color=(.025,.029,.04)
    scene.render.engine="BLENDER_EEVEE_NEXT"
    scene.render.resolution_x=512;scene.render.resolution_y=512;scene.render.resolution_percentage=100
    scene.render.image_settings.file_format='PNG';scene.render.image_settings.color_mode='RGB'
    scene.render.film_transparent=False
    scene.view_settings.view_transform='AgX'
    scene.view_settings.look='AgX - Medium High Contrast'
    return scene

def png(path,a):
    h,w,c=a.shape
    def ch(k,b):return struct.pack('>I',len(b))+k+b+struct.pack('>I',zlib.crc32(k+b)&0xffffffff)
    path.write_bytes(b'\x89PNG\r\n\x1a\n'+ch(b'IHDR',struct.pack('>IIBBBBB',w,h,8,2,0,0,0))+ch(b'IDAT',zlib.compress(b''.join(b'\0'+r.tobytes() for r in a),6))+ch(b'IEND',b''))
# Blender image load pixels are scene-linear; export actual display RGB.
with tempfile.TemporaryDirectory(prefix="metro_rooms_") as tmp:
    tiles=[]
    for style in range(3):
        scene=scene_room(style)
        target=Path(tmp)/f"room{style}.png"
        scene.render.filepath=str(target)
        bpy.ops.render.render(write_still=True)
        im=bpy.data.images.load(str(target),check_existing=False)
        im.colorspace_settings.name='Non-Color'
        data=np.asarray(im.pixels[:],np.float32).reshape(512,512,4)[::-1,:,:3]
        tiles.append(np.uint8(np.clip(data,0,1)*255+.5))
        bpy.data.images.remove(im)
    png(OUT/"metro_room_vignettes.png",np.concatenate(tiles,axis=1))
print("ROOM_VIGNETTES_COMPLETE",flush=True)
