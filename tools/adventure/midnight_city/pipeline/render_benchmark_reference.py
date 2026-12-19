"""Isolated Blender Cycles PBR reference for the two native scene sites.
Uses the real game meshes, CC0 PBR maps, exact near-lens position/FOV and
authoritative physical fixture anchors. No city composite or game sprites:
this is a lighting/material reference, not a substitute for Godot A/B.
"""
from pathlib import Path
import sys,math
import bpy
import numpy as np
from mathutils import Vector
P=Path(__file__).resolve().parent
sys.path.insert(0,str(P))
import bake_benchmark as B
from benchmark_materials import ASSETS
cache=Path(sys.argv[sys.argv.index("--")+1])
def pos(p,site):
    return (p[0]-site,-p[2],p[1])
def vec(v):return Vector((v[0],-v[2],v[1]))
def material(kind):
    name="PBR_"+str(kind)
    if name in bpy.data.materials:return bpy.data.materials[name]
    m=bpy.data.materials.new(name);m.use_nodes=True
    n=m.node_tree.nodes;links=m.node_tree.links;bs=n.get("Principled BSDF")
    index=0 if kind in (94,20,21) else 1 if kind in (26,99) else 3 if kind==95 else 2
    id,scale,_=ASSETS[index]
    def image(map_name,linear):
        im=bpy.data.images.load(str(cache/id/(map_name+".jpg")),check_existing=True)
        im.colorspace_settings.name="Non-Color" if linear else "sRGB"
        q=n.new("ShaderNodeTexImage");q.image=im;q.extension="REPEAT";return q
    base=image("Diffuse",False);arm=image("arm",True);normal=image("nor_gl",True)
    links.new(base.outputs["Color"],bs.inputs["Base Color"])
    split=n.new("ShaderNodeSeparateColor");links.new(arm.outputs["Color"],split.inputs[0])
    links.new(split.outputs["Green"],bs.inputs["Roughness"])
    links.new(split.outputs["Blue"],bs.inputs["Metallic"])
    norm=n.new("ShaderNodeNormalMap");norm.inputs["Strength"].default_value=.40 if index==0 else .65
    links.new(normal.outputs["Color"],norm.inputs["Color"]);links.new(norm.outputs["Normal"],bs.inputs["Normal"])
    if kind in (21,7,19):
        links.remove(bs.inputs["Base Color"].links[0])
        links.remove(bs.inputs["Roughness"].links[0])
        links.remove(bs.inputs["Metallic"].links[0])
        bs.inputs["Base Color"].default_value=(.41,.39,.34,1) if kind==21 else (.35,.62,.83,1)
        bs.inputs["Roughness"].default_value=.82 if kind==21 else .40
        bs.inputs["Metallic"].default_value=0
        if kind!=21:
            bs.inputs["Emission Color"].default_value=(.68,.84,1.,1.)
            bs.inputs["Emission Strength"].default_value=3.2
    return m
def model(e,site):
    v,f=B.geometry(e)
    p=v[:,:3]+np.asarray(e["p"])
    # Only actual visible close geometry (the far hybrid-projection extension
    # is not a pinhole-camera reference).
    keep=(np.max(p[f,2],axis=1)>-100)&(np.max(p[f,1],axis=1)>3)
    f=f[keep]
    if not len(f):return
    me=bpy.data.meshes.new(e["id"]);me.from_pydata([pos(q,site) for q in p],[],f.tolist());me.update()
    ob=bpy.data.objects.new(e["id"],me);bpy.context.collection.objects.link(ob)
    kinds=sorted(set(int(round(v[t[0],8])) for t in f))
    for k in kinds:me.materials.append(material(k))
    uv=me.uv_layers.new(name="Metric")
    for poly in me.polygons:
        k=int(round(v[poly.vertices[0],8]));poly.material_index=kinds.index(k)
        index=0 if k in (94,20,21) else 1 if k in (26,99) else 3 if k==95 else 2
        scale=ASSETS[index][1]
        for li in poly.loop_indices:
            i=me.loops[li].vertex_index
            uv.data[li].uv=tuple(v[i,6:8]/scale)
    # Preserve authored normals; flat panel faces and smooth curved parts
    # are the same as the native geometry.
    me.normals_split_custom_set_from_vertices([tuple(vec(q)) for q in v[:,3:6]])
def add_lamps(sources,site):
    for i,src in enumerate(sources):
        if src["p"][2]<-100:continue
        ld=bpy.data.lights.new("Fixture_"+str(i),"SPOT")
        ld.color=tuple(src["rgb"]);ld.energy=src["energy"]*95.
        ld.shadow_soft_size=.12 if src["energy"]>5 else .075
        ld.spot_size=2*math.acos(min(.95,max(.05,src["cone"])))
        ld.spot_blend=.55
        ob=bpy.data.objects.new(ld.name,ld);bpy.context.collection.objects.link(ob)
        ob.location=pos(src["p"],site)
        ob.rotation_euler=vec(src["normal"]).to_track_quat("-Z","Y").to_euler()
def sign_panel(site):
    f=cache/"central_face.png"
    if not f.exists():return
    m=bpy.data.materials.new("Actual CENTRAL graphic");m.use_nodes=True
    n=m.node_tree.nodes;bs=n.get("Principled BSDF");links=m.node_tree.links
    t=n.new("ShaderNodeTexImage");t.image=bpy.data.images.load(str(f),check_existing=True)
    links.new(t.outputs["Color"],bs.inputs["Base Color"]);links.new(t.outputs["Color"],bs.inputs["Emission Color"])
    bs.inputs["Emission Strength"].default_value=1.9
    vs=[(-487.6,15.3,-34.20),(-480.4,15.3,-34.20),(-480.4,17.1,-34.20),(-487.6,17.1,-34.20)]
    me=bpy.data.meshes.new("CentralFace");me.from_pydata([pos(q,site) for q in vs],[],[(0,1,2,3)]);me.update()
    uv=me.uv_layers.new()
    for i,coord in enumerate(((0,0),(1,0),(1,1),(0,1))):uv.data[i].uv=coord
    ob=bpy.data.objects.new("CentralFace",me);bpy.context.collection.objects.link(ob);me.materials.append(m)
def render(group,site):
    bpy.ops.object.select_all(action="SELECT");bpy.ops.object.delete(use_global=False)
    for e in B.infra:
        if B.selected(e) and B.local_group(e)==group:model(e,site)
    if group=="sign":sign_panel(site)
    add_lamps(B.bridge_lamps() if group=="bridge" else B.sign_lamps(),site)
    sc=bpy.context.scene
    sc.world=bpy.data.worlds.new("NightFill_"+group);sc.world.use_nodes=True
    bg=sc.world.node_tree.nodes.get("Background");bg.inputs[0].default_value=(.085,.105,.15,1);bg.inputs[1].default_value=.24
    cd=bpy.data.cameras.new("NativeBoardLens");cam=bpy.data.objects.new("NativeBoardLens",cd);bpy.context.collection.objects.link(cam)
    cam.location=(0,0,43);cam.rotation_euler=Vector((0,math.cos(math.radians(35)),-math.sin(math.radians(35)))).to_track_quat("-Z","Y").to_euler()
    cd.sensor_fit="VERTICAL";cd.sensor_height=24.;cd.lens=24.*3100./800.;cd.clip_start=.4;cd.clip_end=3600.
    sc.camera=cam;sc.render.engine="CYCLES";sc.cycles.samples=12;sc.cycles.use_denoising=True
    sc.cycles.max_bounces=3
    sc.render.resolution_x=1066;sc.render.resolution_y=600;sc.render.resolution_percentage=100
    sc.view_settings.view_transform="AgX";sc.view_settings.exposure=.0
    sc.render.image_settings.file_format="PNG";sc.render.filepath=str(cache/("reference_"+group+".png"))
    bpy.ops.render.render(write_still=True)
    print("BLENDER_REFERENCE",group,flush=True)
render("bridge",-260.)
render("sign",-484.)
