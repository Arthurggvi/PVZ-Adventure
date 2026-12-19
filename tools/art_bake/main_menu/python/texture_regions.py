from pathlib import Path
import numpy as np,json
from PIL import Image

# Geometry is defined from actual nonzero supports. Two pixels preserve linear edge taps.
CANVAS=(1672,941)
W,H=CANVAS
KEYS=[
"assets/boat_premult.rgba32f","assets/boat_light_uv.rgba32f",
"assets/clean_light_uv.rgba32f","assets/clean_plate.png",
"assets/fixed_premult.rgba32f","assets/fixed_light_uv.rgba32f","assets/harbor_masks.png",
"wind_assets/awning_premult.rgba32f","wind_assets/awning_light_uv.rgba32f",
"wind_assets/awning_plate_uv.rgba32f","wind_assets/awning_plate.png","wind_assets/awning_support.png",
"wind_assets/boat_without_flag.rgba32f","wind_assets/flag_premult.rgba32f",
"wind_assets/canopy_weights.png","attenuation_maps/receivers.rgba32f",
"finish_maps/local_emission.png","finish_maps/source_halo.png"]

def bounds(mask):
    ys,xs=np.nonzero(mask)
    if not len(xs): raise ValueError("empty supported texture")
    height,width=mask.shape # 单通道接收场可位于已裁切的局部画幅。
    x=max(int(xs.min())-2,0); y=max(int(ys.min())-2,0)
    ex=min(int(xs.max())+3,width); ey=min(int(ys.max())+3,height)
    return [x,y,ex-x,ey-y]

def regions(images):
    for key in KEYS:
        a=images[key]
        if a.shape[:2]!=(H,W) or not np.isfinite(a).all():raise ValueError(key)
    result={}
    # Premultiplied pixels and zero-support fields may clamp to the zero outer border.
    zero_keys=["assets/boat_premult.rgba32f","assets/fixed_premult.rgba32f",
    "assets/harbor_masks.png","wind_assets/awning_premult.rgba32f","wind_assets/awning_support.png",
    "wind_assets/boat_without_flag.rgba32f","wind_assets/flag_premult.rgba32f","wind_assets/canopy_weights.png",
    "attenuation_maps/receivers.rgba32f","finish_maps/local_emission.png","finish_maps/source_halo.png"]
    for key in zero_keys:
        result[key]=bounds(np.any(images[key]!=0,axis=2))
    # UV fields retain all queried color-support pixels; outside, corresponding premultiplied color is zero.
    boat=np.any(images["assets/boat_premult.rgba32f"]!=0,axis=2)|np.any(images["wind_assets/boat_without_flag.rgba32f"]!=0,axis=2)|np.any(images["wind_assets/flag_premult.rgba32f"]!=0,axis=2)
    result["assets/boat_light_uv.rgba32f"]=bounds(boat)
    for uv,color in [("assets/fixed_light_uv.rgba32f","assets/fixed_premult.rgba32f"),("wind_assets/awning_light_uv.rgba32f","wind_assets/awning_premult.rgba32f")]:
        result[uv]=bounds(np.any(images[color]!=0,axis=2))
    # Guide blue is the exact mix weight. Outside the retained rectangle it is identically zero.
    for uv,color in [("assets/clean_light_uv.rgba32f","assets/clean_plate.png"),("wind_assets/awning_plate_uv.rgba32f","wind_assets/awning_plate.png")]:
        rect=bounds(images[uv][:,:,2]!=0)
        result[uv]=rect
        result[color]=rect
    return result

def source_pixels(workspace, key):
    """读取原画像素；浮点图只读映射，PNG 保留制作通道。"""
    path=workspace/key # 逻辑名对应美术工作目录中的权威源件。
    if key.endswith(".rgba32f"):
        if path.stat().st_size != W*H*16:
            raise ValueError(f"{key}: expected full-canvas RGBA32F")
        return np.memmap(path,mode="r",dtype="<f4",shape=(H,W,4))
    with Image.open(path) as image: # 在离开文件上下文前解码像素。
        values=np.asarray(image)
    return values[:,:,None] if values.ndim==2 else values

def scan_source(workspace):
    return regions({key:source_pixels(workspace,key) for key in KEYS})

if __name__=="__main__":
    import sys
    raw=Path(sys.argv[1]); out=Path(sys.argv[2])
    images={}
    for key in KEYS:
        dtype="<f4" if key.endswith(".rgba32f") else np.uint8
        images[key]=np.fromfile(raw/(key.replace("/","__").replace(".","_")+".raw"),dtype=dtype).reshape(H,W,-1)
    rects=regions(images)
    out.write_text(json.dumps(rects,indent=2)+"\n",encoding="utf-8")
    old=sum(a.nbytes for a in images.values())
    new=sum(rects[k][2]*rects[k][3]*a.dtype.itemsize*a.shape[2] for k,a in images.items())
    print("RAW_CROP_BYTES",old,new,"saved_mib",(old-new)/1048576)
    for k,v in rects.items():print(k,v)
