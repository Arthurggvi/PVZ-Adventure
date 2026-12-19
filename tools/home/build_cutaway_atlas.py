"""从正式 GLB 离线投影墙面：一层立面颜色、遮罩及可切换的门洞状态。"""
import json
import math
from pathlib import Path

import numpy as np
from PIL import Image
from cutaway_raster import Model, raster

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "assets/home/models/starter"
OUTPUT = ROOT / ".godot/tools/home_cutaway"
ROOMS = {"living_room": "starter_shell", "living_wing": "room_lounge",
         "kitchen_dining": "room_kitchen", "bedroom": "room_bedroom",
         "bathroom": "room_bathroom", "attic": "room_attic"}
PPM = 64
GUTTER = 3


def build_room(room, model, source):
    tiles, entries = [], {}
    for wall in model.nodes:
        name = wall["name"]
        if not name.startswith(("Wall", "ViewWall")) or "mesh" in wall:
            continue
        parts = model.parts(wall)
        xyz = np.concatenate([part[3] for part in parts])
        low, high = xyz.min(axis=0), xyz.max(axis=0)
        rect = [float(low[0]-.012),float(low[1]-.012),float(high[0]+.012),float(high[1]+.012)]
        size = (math.ceil((rect[2]-rect[0])*PPM), math.ceil((rect[3]-rect[1])*PPM))
        names = list(dict.fromkeys(p[0] for p in parts if "InteriorFinish" in p[0] or "ReverseFinish" in p[0]))
        paint = {key:i+1 for i,key in enumerate(names)}
        assert len(names)<=15, name
        portals = {}
        for part in parts:
            group = part[1]
            for prefix in ("Infill","Reveal","RoomDoor"):
                if group.startswith(prefix):
                    key=group[len(prefix):]
                    limits=portals.setdefault(key,[1e5,-1e5])
                    limits[0]=min(limits[0],float(part[3][:,0].min()))
                    limits[1]=max(limits[1],float(part[3][:,0].max()))
        assert len(portals)<=2, name
        # 每侧一张完整封闭立面；门洞只存改变的局部条带，不再复制整面墙。
        patches={}
        w,h=size
        for key,(a,b) in portals.items():
            start=max(0,math.floor((a-rect[0])/(rect[2]-rect[0])*(w-1))-2)
            end=min(w-1,math.ceil((b-rect[0])/(rect[2]-rect[0])*(w-1))+2)
            patches[key]=(start,end)
        variants = []
        for side in (-1,1):
            states=[len(tiles)]
            tiles.append(raster(parts,rect,size,side,0,paint,source))
            if patches:
                opened=raster(parts,rect,size,side,1,paint,source)
                closed=raster(parts,rect,size,side,2,paint,source)
                for start,end in patches.values():
                    for pair in (opened,closed):
                        states.append(len(tiles))
                        tiles.append(tuple(image.crop((start,0,end+1,h)) for image in pair))
            states.extend([states[0]]*(5-len(states)))
            variants.append(states)
        entries[name] = {"bounds":rect, "sides":variants, "paint":names,
                         "portals":{key:[start/(w-1),end/(w-1)]
                                    for key,(start,end) in patches.items()}}
    # 按高度排列并比较多种宽度，减少图集空白和内存峰值。
    best=None
    for candidate in (512,640,768,896,1024,1280):
        x=y=row_height=0
        positions=[None]*len(tiles)
        for index in sorted(range(len(tiles)),key=lambda i:tiles[i][0].height,reverse=True):
            w,h=tiles[index][0].size
            if x+w+2*GUTTER>candidate:
                x=0;y+=row_height;row_height=0
            positions[index]=(x+GUTTER,y+GUTTER,w,h)
            x+=w+2*GUTTER;row_height=max(row_height,h+2*GUTTER)
        height=y+row_height
        if best is None or candidate*height<best[0]:
            best=(candidate*height,candidate,height,positions)
    _,atlas_width,atlas_height,placements=best
    color_atlas=Image.new("RGBA",(atlas_width,atlas_height))
    mask_atlas=Image.new("RGBA",(atlas_width,atlas_height))
    for (color,mask),(x,y,w,h) in zip(tiles,placements):
        for atlas,tile in ((color_atlas,color),(mask_atlas,mask)):
            padded=np.pad(np.asarray(tile),((GUTTER,GUTTER),(GUTTER,GUTTER),(0,0)),mode="edge")
            atlas.paste(Image.fromarray(padded),(x-GUTTER,y-GUTTER))
    for entry in entries.values():
        entry["sides"]=[[[ (placements[i][0]+.5)/atlas_width,(placements[i][1]+.5)/atlas_height,
                           (placements[i][2]-1)/atlas_width,(placements[i][3]-1)/atlas_height]
                         for i in states] for states in entry["sides"]]
    color_atlas.save(OUTPUT/f"{room}_color.png")
    mask_atlas.save(OUTPUT/f"{room}_mask.png")
    (OUTPUT/f"{room}.json").write_text(json.dumps(entries,separators=(",",":")),encoding="utf-8")
    print(room,len(entries),f"{atlas_width}x{atlas_height}")


def main():
    OUTPUT.mkdir(parents=True,exist_ok=True)
    source=np.asarray(Image.open(SOURCE/"starter_surfaces.png").convert("RGB"),dtype=np.float32)
    for room, filename in ROOMS.items():
        build_room(room,Model(SOURCE/f"{filename}.glb"),source)


if __name__=="__main__":
    main()