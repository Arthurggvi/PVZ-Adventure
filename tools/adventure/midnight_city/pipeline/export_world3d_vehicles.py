"""Export the four authored Blender vehicle models into one physical camera
space. Wheel-center metadata enables rigid tire rotation without extra nodes;
all actual metalwork and separate source materials are preserved."""
from pathlib import Path
import sys, math
import bpy
from mathutils import Vector

HERE=Path(__file__).resolve().parent
sys.path.insert(0,str(HERE))
from build_world3d_geometry import Mesh
SOURCE=HERE.parent/"world3d_source"

def cv(v):
    return (float(v.x),float(v.z),float(-v.y))

def tractor_point(pos,center=None):
    # Compact the long visual cab, but preserve wheel radii and their true
    # center/hitch relationship. This is a 3D model-space edit, not image scaling.
    if center is None:return (-6.28+(pos[0]+7.5)*.59,pos[1],pos[2])
    return (-6.28+(center[0]+7.5)*.59+pos[0]-center[0],pos[1],pos[2])

def wheel_metadata(objects):
    result={}
    for obj in objects:
        if obj.type!="MESH" or not obj.name.endswith("_有胎肩轮胎"):continue
        corners=[cv(obj.matrix_world@Vector(p)) for p in obj.bound_box]
        lo=[min(p[i] for p in corners) for i in range(3)]
        hi=[max(p[i] for p in corners) for i in range(3)]
        center=tuple((lo[i]+hi[i])*.5 for i in range(3))
        radius=(hi[1]-lo[1])*.5
        if radius>.12:result[obj.name.rsplit("_",1)[0]]=(center,radius)
    return result

def append_detail(out,x,y,z,w,h,d,rgb,rough,metal,em=0.0):
    mesh=Mesh();mesh.box(x,y,z,w,h,d,0,0,(*rgb,1))
    ids=[]
    for v in mesh.vertices:
        ids.append(out.vertex(v[:3],v[3:6],(em,0.0),(rough,metal),(*rgb,1.0)))
    out.indices.extend(ids[i] for i in mesh.indices)

def append_beam(out,a,b,w,rgb,rough,metal,depth=None):
    mesh=Mesh();mesh.beam(a,b,w,0,0,(*rgb,1),depth=depth)
    ids=[]
    for v in mesh.vertices:
        ids.append(out.vertex(v[:3],v[3:6],(0,0),(rough,metal),(*rgb,1.0)))
    out.indices.extend(ids[j] for j in mesh.indices)

def append_cylinder(out,x,y,z,r,h,rgb,rough,metal,segments=16):
    mesh=Mesh();mesh.cylinder(x,y,z,r,h,0,0,(*rgb,1),segments)
    ids=[]
    for v in mesh.vertices:
        ids.append(out.vertex(v[:3],v[3:6],(0,0),(rough,metal),(*rgb,1.0)))
    out.indices.extend(ids[j] for j in mesh.indices)

def truck_detail(out):
    # Mechanical features are in model space, attached to the visible chassis.
    # Surface scales are realistic relative to the existing 15 m deck.
    for side in (-1,1):
        z=side*7.56
        for x in [-6.9,-4.55,-2.25,.05,2.35,4.65,6.90]:
            append_detail(out,x,1.47,z,.32,.30,.10,(.32,.35,.37),.45,.68)
            for y in [1.37,1.56]:
                append_detail(out,x-.10,y,z+side*.065,.045,.047,.032,(.52,.54,.55),.35,.78)
                append_detail(out,x+.10,y,z+side*.065,.045,.047,.032,(.52,.54,.55),.35,.78)
        # Separate safety reflectors and genuinely emitted marker lamps.
        for x in [-7.1,-3.6,0,3.6,7.1]:
            append_detail(out,x,1.34,z+side*.08,.21,.075,.045,(1,.50,.13),.20,.12,3.0)
        append_detail(out,-.6,1.14,z+side*.035,5.1,.056,.07,(.28,.40,.45),.30,.70)
    # Heavy articulated load platform: perimeter structural lip below the
    # native planting plane, diagonal braces, hydraulic control blocks.
    # All features are physically connected to existing chassis members.
    for side in (-1,1):
        z=side*7.57
        append_detail(out,0,1.78,z,14.72,.18,.15,(.16,.19,.21),.31,.80)
        append_detail(out,0,1.87,z+side*.045,14.62,.035,.062,(.45,.48,.49),.21,.83)
        append_detail(out,0,1.10,z,13.8,.14,.18,(.22,.25,.27),.42,.72)
        for x in (-6.3,-4.1,-1.9,.3,2.5,4.7,6.1):
            append_beam(out,(x-.57,1.14,z),(x+.50,1.65,z),.11,(.30,.34,.35),.38,.72,.13)
            append_detail(out,x,1.43,z+side*.08,.21,.24,.07,(.33,.38,.40),.42,.65)
        for x in (-5.65,-.25,5.10):
            append_detail(out,x,.94,z-side*.20,.90,.39,.44,(.13,.16,.18),.48,.60)
            append_detail(out,x,.96,z+side*.055,.68,.22,.048,(.22,.26,.29),.38,.72)
            for dx in (-.22,0,.22):
                append_detail(out,x+dx,.96,z+side*.09,.045,.16,.025,(.43,.46,.47),.33,.74)
        # Bright hydraulic piston shaft is enclosed by a darker outer body.
        for x in (-3.4,3.4):
            append_beam(out,(x-.78,.83,z-side*.29),(x+.12,1.45,z-side*.29),.18,(.16,.19,.21),.39,.65,.18)
            append_beam(out,(x+.12,1.45,z-side*.29),(x+.63,1.67,z-side*.29),.085,(.60,.64,.65),.20,.85,.085)
    # Recessed work luminaires: face inward from the deck edge, above
    # the soil plane but outside its playable envelope. Their broad, dim
    # diffuse contribution is evaluated by the vehicle surface shader.
    for side in (-1,1):
        for x in (-4.85,0.,4.85):
            append_detail(out,x,2.015,side*7.535,3.70,.14,.15,(.15,.17,.18),.48,.67)
            append_detail(out,x,2.033,side*7.452,3.48,.046,.018,(.94,.84,.65),.42,.0,.72)
    # The unusually wide planting trailer needs a credible continuous
    # torsion frame: transverse axles, inboard longitudinal channels and
    # suspension at each existing axle center. Keep all new details below
    # the immutable soil plane and between the original wheel envelopes.
    for x in (-5.7,-2.85,0.,2.85,5.7):
        append_detail(out,x,.69,0.,.23,.23,12.85,(.19,.22,.24),.46,.70)
        append_detail(out,x,.88,0.,.30,.26,11.9,(.28,.31,.33),.44,.67)
        for side in (-1,1):
            z=side*6.10
            append_detail(out,x,.92,z,.60,.20,.39,(.17,.20,.22),.48,.66)
            append_beam(out,(x-.52,1.16,z),(x+.50,.89,z),.12,(.35,.37,.39),.40,.73,.17)
            append_beam(out,(x+.52,1.16,z),(x-.50,.89,z),.12,(.28,.30,.32),.44,.70,.17)
            append_detail(out,x,1.12,z,.36,.20,.36,(.38,.41,.42),.40,.67)
    for side in (-1,1):
        z=side*5.66
        append_detail(out,0,1.23,z,14.45,.29,.29,(.19,.22,.24),.40,.76)
        append_detail(out,0,1.42,z,14.45,.08,.47,(.29,.32,.33),.37,.70)
        for x in (-6.55,-4.2,-1.4,1.4,4.2,6.55):
            append_beam(out,(x,1.34,z),(x+.13,1.59,side*7.38),.15,(.25,.28,.30),.44,.72,.16)
    # Cab access steps and the front grille are aligned to the measured
    # original tractor envelope (cab spans Z 2.535..6.665).
    for z in (2.68,6.47):
        append_detail(out,-8.58,1.12,z,.86,.12,.24,(.29,.31,.33),.49,.68)
        append_detail(out,-8.58,1.44,z,.68,.095,.22,(.35,.37,.38),.46,.74)
        for x in (-8.85,-8.60,-8.35):
            append_detail(out,x,1.183,z,.045,.014,.20,(.52,.54,.54),.56,.72)
    for j in range(6):
        append_detail(out,-10.018,1.46+j*.095,4.59,.05,.045,1.50,(.25,.28,.30),.40,.75)
    for z in (3.13,6.00):
        append_detail(out,-9.984,1.38,z,.055,.21,.38,(.22,.25,.28),.36,.66)
        append_detail(out,-10.017,1.40,z,.027,.12,.27,(.91,.91,.80),.16,.08,1.5)
    # Front/rear bumpers with end-plate reinforcement and recessed lamps.
    for x in (-7.43,7.43):
        append_detail(out,x,1.61,0,.16,.29,14.70,(.18,.21,.24),.34,.74)
        for z in (-6.9,-5.0,5.0,6.9):
            append_detail(out,x+(0.10 if x>0 else -.10),1.61,z,.065,.13,.42,(.27,.29,.29),.42,.58)
    # Cab pipes / grab rails and raised stamped panel seams.
    for x in [-9.4,-8.9,-8.35]:
        append_detail(out,x,2.34,6.22,.045,.65,.08,(.32,.34,.36),.43,.65)
    for x in [-9.35,-8.95,-8.55,-8.15]:
        append_detail(out,x,3.54,4.55,.21,.075,.46,(.38,.41,.43),.56,.37)
    for x in [-8.7,-8.1]:
        append_detail(out,x,1.78,6.28,.32,.17,.045,(.18,.20,.23),.65,.36)
        for j in range(3):
            append_detail(out,x-.10+j*.10,1.78,6.31,.040,.12,.035,(.38,.40,.42),.42,.66)

def export(name,source_names):
    out=Mesh()
    total_wheels=0
    for source in source_names:
        path=SOURCE/(source+".blend")
        bpy.ops.wm.open_mainfile(filepath=str(path))
        deps=bpy.context.evaluated_depsgraph_get()
        wheels=wheel_metadata(bpy.context.scene.objects)
        total_wheels+=len(wheels)
        for obj in bpy.context.scene.objects:
            if obj.type!="MESH" or obj.hide_render:continue
            dims=obj.dimensions
            if source=="player_platform" and abs(dims.x-1.6316667)<.06 and abs(dims.y-2.965)<.06 and abs(dims.z-.06)<.03:continue
            wheel=None
            for prefix,info in wheels.items():
                if obj.name.startswith(prefix+"_"):
                    wheel=info;break
            ev=obj.evaluated_get(deps)
            me=ev.to_mesh(preserve_all_data_layers=False,depsgraph=deps)
            if me is None:continue
            me.calc_loop_triangles()
            wm=ev.matrix_world;nm=wm.to_3x3().inverted_safe().transposed()
            for tri in me.loop_triangles:
                mat=me.materials[tri.material_index] if len(me.materials)>tri.material_index else None
                if mat is None:
                    rgb=(.35,.36,.38);rough=.7;metal=.1;em=(0.,0.,0.)
                else:
                    rgb=tuple(mat.get("city_color",tuple(mat.diffuse_color[:3])))
                    rough=float(mat.get("city_roughness",.7));metal=float(mat.get("city_metallic",.0))
                    em=tuple(mat.get("city_emission",(0,0,0)))
                strength=max(em);col=tuple(em) if strength>.001 else rgb
                soil=1.0 if obj.get("soil_cell") is not None else 0.0
                if soil:col=(.23,.198,.145)
                # Give genuine paint and steel material distinction to the
                # existing .blend's body, retaining all independent lights.
                if strength<.001 and metal>.22 and rough<.76:
                    col=tuple(min(1.,v*1.13) for v in col)
                    rough=max(.09,rough*.82)
                meta=(strength*3.0,soil);alpha=1.0
                if wheel is not None:
                    center,radius=wheel
                    target=tractor_point(center) if source=="tractor" else center
                    meta=(-1000+target[0],target[1]);alpha=radius
                inds=[]
                for loop in tri.loops:
                    v=me.vertices[me.loops[loop].vertex_index]
                    pos=cv(wm@v.co);n=cv((nm@me.corner_normals[loop].vector).normalized())
                    if source=="tractor":
                        pos=tractor_point(pos,wheel[0] if wheel else None)
                        if wheel is None:n=tuple(Vector((n[0]/.59,n[1],n[2])).normalized())
                    inds.append(out.vertex(pos,n,meta,(rough,metal),(*col,alpha)))
                out.indices.extend(inds)
            ev.to_mesh_clear()
    if name=="player_truck":
        y=1.924500897
        ps=[(-7.44,y,7.44),(7.44,y,7.44),(7.44,y,-7.44),(-7.44,y,-7.44)]
        ids=[out.vertex(p,(0,1,0),(0,1),(.95,0),(.24,.205,.155,1.0)) for p in ps]
        out.indices.extend((ids[0],ids[1],ids[2],ids[0],ids[2],ids[3]))
        truck_detail(out)
    assert total_wheels>0,(name,"wheel metadata not found")
    out.write(name)
    print("ROTATING_WHEELS",name,total_wheels,flush=True)

if __name__=="__main__":
    args=sys.argv[sys.argv.index("--")+1:] if "--" in sys.argv else []
    models={"player_truck":["player_platform","tractor"],"sedan":["sedan"],"boss_car":["boss_car"]}
    for key,sources in models.items():
        if not args or key in args:export(key,sources)
