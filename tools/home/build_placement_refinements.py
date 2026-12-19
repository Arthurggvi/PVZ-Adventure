"""V10 几何增量：从正式源验证承托平面、求屋面支撑函数及作物尺寸。
V9 的生成表保留原样以支持旧档解码。所有数据均离线计算。
"""
import argparse
import json
import math
import struct
from pathlib import Path

from build_placement_profiles import ROOT, OUT, coords, number, rect, box, write_data
from placement_mesh_analysis import builders, geometry, horizontal_triangles, contains_xz, component_boxes

# 既有层板编号、模型局部标高及待核验矩形；仅在源面内收敛。
REFINE = {
    "lounge_sofa": [(0,.521,(-.7535,-.188,-.0845,.323),0)],
    "lounge_coffee_table": [(0,.430,(-.493,-.327,.493,.327),0)],
    "kitchen_dining_table": [(0,.752,(-.60,-.44,.60,.44),0)],
    "kitchen_bench": [(0,.505,(-.50,-.15,.50,.15),0)],
    "attic_desk": [(1,.694,(-.661,-.431,.661,.431),0)],
    "attic_stool": [(0,.415,(-.18,-.18,.18,.18),0)],
    "steel_locker": [(0,1.654,(-.33,-.24,.33,.19),0)],
    "floating_shelf": [(0,.109,(-.54,-.12,.49,.12),.28)],
    # 古董橱柜该高度的平面被弧形顶冠覆盖，不登记不可用的承托面。
    "arcade_cabinet": [(0,1.704,(-.312,-.2787,.312,.2593),0)],
    "upright_piano": [(0,1.2745,(-.7435,-.367,.7435,.106),0)],
}
ROOF_ASSETS = ("catalog_glass_pendant","catalog_vintage_chandelier","catalog_crystal_chandelier",
               "catalog_hanging_pothos","skylight","wind_chime")
SLOPE=(2.77-1.96)/2.74
STEP=.005


def inside_rect(planes, origin, height, area):
    """2D 栅格求最大连续支承矩形；每格四角与中心均在真实水平三角面。
    既有区域只向内修正，避免圆角、孔洞和不可支撑边沿。
    """
    y=height+origin[1]
    matching=[k for k in planes if abs(k-y)<.0021]
    if not matching:
        raise ValueError(f"no horizontal source plane at {y}")
    plane=min(matching,key=lambda k:abs(k-y))
    triangles=planes[plane]
    x0,z0,x1,z1=area
    nx=math.floor((x1-x0)/STEP)
    nz=math.floor((z1-z0)/STEP)
    if nx<1 or nz<1:
        raise ValueError("empty source region")
    # 网格节点在真实三角形内。先作节点覆盖图，再求每格真实支撑。
    nodes=[[False]*(nx+1) for _ in range(nz+1)]
    for tri in triangles:
        tx=[p[0]-origin[0] for p in tri]; tz=[p[2]-origin[2] for p in tri]
        xa=max(0,math.ceil((min(tx)-x0)/STEP-1e-6)); xb=min(nx,math.floor((max(tx)-x0)/STEP+1e-6))
        za=max(0,math.ceil((min(tz)-z0)/STEP-1e-6)); zb=min(nz,math.floor((max(tz)-z0)/STEP+1e-6))
        for z in range(za,zb+1):
            for x in range(xa,xb+1):
                if not nodes[z][x] and contains_xz(tri,x0+x*STEP+origin[0],z0+z*STEP+origin[2]):
                    nodes[z][x]=True
    heights=[0]*nx
    best=(0,0,0,0,0)
    # 最大矩形直方图；不会把分开的支撑区合并为一块。
    for z in range(nz):
        for x in range(nx):
            covered=nodes[z][x] and nodes[z+1][x] and nodes[z][x+1] and nodes[z+1][x+1]
            if covered:
                covered=any(contains_xz(t,x0+(x+.5)*STEP+origin[0],z0+(z+.5)*STEP+origin[2]) for t in triangles)
            heights[x]=heights[x]+1 if covered else 0
        stack=[]
        for x,h in enumerate(heights+[0]):
            start=x
            while stack and stack[-1][1]>h:
                left,high=stack.pop()
                candidate=(high*(x-left),left,z+1-high,x,z+1)
                if candidate[0]>best[0]:best=candidate
                start=left
            if not stack or stack[-1][1]<h:stack.append((start,h))
    _,a,b,c,d=best
    if best[0]==0:raise ValueError("no verified rectangular surface")
    # 0.2mm 向内舍入；承托判定自身的接触容差独立。
    bounds=(x0+a*STEP+.0002,z0+b*STEP+.0002,x0+c*STEP-.0002,z0+d*STEP-.0002)
    return bounds,plane-origin[1]


def roof_profile(points,origin,asset):
    """对每个偏航角、屋面侧和天窗倾斜姿态求真实顶点支撑函数。
    返回每种姿态 [负坡截距, 正坡截距]；不使用整个外包络的虚假最高角。
    """
    poses=[]
    for tilt_side in ((-1,1) if asset=="skylight" else (0,)):
        angle=math.atan(SLOPE)*tilt_side
        c,s=math.cos(angle),math.sin(angle)
        values=[]
        for turn in range(4):
            yaw=turn*math.pi/2
            a,b=math.cos(yaw),math.sin(yaw)
            heights=[-math.inf,-math.inf]
            for px,py,pz in points:
                x,y,z=px-origin[0],py-origin[1],pz-origin[2]
                z=-b*x+a*z
                y,z=c*y-s*z,s*y+c*z
                for i,side in enumerate((-1,1)):
                    heights[i]=max(heights[i],y+side*SLOPE*z)
            values.append([math.ceil(v*10000)/10000 for v in heights])
        poses.append(values)
    return repr(poses)


def crop_profiles():
    """PNG 尺寸及 GLB 网格 AABB，读取正式资源而非加载到游戏内存。"""
    sizes={}
    for p in sorted((ROOT/"assets/home/crops").glob("*.png")):
        if p.stem.isdecimal():
            w,h=struct.unpack(">II",p.read_bytes()[16:24])
            sizes[int(p.stem)]=f"Vector2({w}, {h})"
    data=(ROOT/"assets/home/models/starter/planter_crops.glb").read_bytes()
    doc=json.loads(data[20:20+struct.unpack_from("<I",data,12)[0]])
    meshes={}
    for m in doc["meshes"]:
        axes=[doc["accessors"][p["attributes"]["POSITION"]] for p in m["primitives"]]
        lo=[min(a["min"][i] for a in axes) for i in range(3)]
        hi=[max(a["max"][i] for a in axes) for i in range(3)]
        meshes[m["name"]]=f"AABB(Vector3({coords(lo)}), Vector3({coords([b-a for a,b in zip(lo,hi)])}))"
    lines=["## 正式作物资源几何；由 build_placement_refinements.py 生成。","extends RefCounted","","## 成熟原画的像素尺寸。","const CARD_SIZES := {"]
    lines += [f"\t{i}: {v}," for i,v in sorted(sizes.items())]
    lines += ["}","","## 早期与金盏花网格的局部包络。","const MESH_BOUNDS := {"]
    lines += [f'\t&"{n}": {v},' for n,v in meshes.items()]
    lines += ["}",""]
    return "\n".join(lines)


def build(check=False):
    sources=builders()
    surfaces,roof,solids={},{},{}
    for name in sorted(set(REFINE)|set(ROOF_ASSETS)|{"bedroom_bed"}):
        origin,parts,points,_=geometry(sources[name])
        if name in REFINE:
            rows=[]
            for index,height,area,clearance in REFINE[name]:
                bounds,actual=inside_rect(horizontal_triangles(parts),origin,height,area)
                rows.append(f"{index}: [{rect(*bounds)}, {number(actual)}, {number(clearance)}]")
            surfaces[name]="{"+", ".join(rows)+"}"
        if name in ROOF_ASSETS:roof[name]=roof_profile(points,origin,name)
        if name=="bedroom_bed":
            # 源 bedroom_bed() 的三条床罩缝线仅在床面上高出 3mm，
            # 属于可压缩织物装饰，不是独立承重实体。保留床罩、床架、枕头和卷边。
            source_boxes=component_boxes(parts,origin)
            fabric=[b for b in source_boxes if .6428<=b[0][1]<=.6432 and .6498<=b[1][1]<=.6502
                    and b[1][0]-b[0][0]<=.0143 and b[1][2]-b[0][2]>=1.13]
            if len(fabric)!=3:raise ValueError("bed stitch profile changed; re-audit source")
            solids[name]="["+", ".join(box(b) for b in source_boxes if b not in fabric)+"]"
    write_data(OUT/"home_decor_refined_profiles.gd","V10 真实面与屋顶支撑函数",
               {"SURFACES":surfaces,"ROOF":roof,"SOLIDS":solids},check)
    p=ROOT/"scripts/home/planting/home_crop_geometry_data.gd"
    data=crop_profiles()
    if check:
        if p.read_text(encoding="utf-8")!=data:raise ValueError("stale crop geometry")
    else:p.write_text(data,encoding="utf-8")
    print("REFINEMENTS_OK",sum(len(x) for x in REFINE.values()),"ROOF",len(roof))

if __name__=="__main__":
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check",action="store_true")
    build(parser.parse_args().check)
