"""Import vetted Poly Haven CC0 texture sets; explicit UV scale and packed ARM.
Run with a cache directory containing asset/Diffuse.jpg, nor_gl.jpg, arm.jpg.
Runtime is three 2048-square atlases (four 1024 tiles with wrapped gutters).
"""
from pathlib import Path
import json,sys
import numpy as np
from build_world3d_geometry import OUT
ASSETS=[
    ("asphalt_01",2.10,"asphalt"),
    ("concrete",4.0,"concrete"),
    ("blue_metal_plate",2.0,"coated_steel"),
    ("metal_plate",1.0,"tread_plate"),
]
TILE=1024; GUTTER=16
def compile_materials(cache):
    from PIL import Image
    cache=Path(cache)
    for map_name,out in (("Diffuse","base"),("nor_gl","normal"),("arm","arm")):
        image=Image.new("RGB",(TILE*2,TILE*2))
        for i,(id,scale,name) in enumerate(ASSETS):
            src=Image.open(cache/id/(map_name+".jpg")).convert("RGB")
            a=np.asarray(src.resize((TILE-2*GUTTER,TILE-2*GUTTER),Image.Resampling.LANCZOS))
            tile=np.pad(a,((GUTTER,GUTTER),(GUTTER,GUTTER),(0,0)),mode="wrap")
            image.paste(Image.fromarray(tile),((i%2)*TILE,(i//2)*TILE))
        # Lossless data maps. Base color uses a lossless RGB image too.
        image.save(OUT/("benchmark_pbr_"+out+".png"),optimize=True)
    meta=dict(license="CC0-1.0",provider="Poly Haven",maps=["Diffuse (sRGB)","nor_gl (linear)","arm (linear: AO, roughness, metallic)"],
        assets=[dict(id=id,scale_m=scale,role=name,url="https://polyhaven.com/a/"+id) for id,scale,name in ASSETS])
    (OUT/"benchmark_pbr_sources.json").write_text(json.dumps(meta,indent=2)+"\n",encoding="utf8")
    print("BENCHMARK_PBR",[(v[0],v[1]) for v in ASSETS],flush=True)
if __name__=="__main__":compile_materials(sys.argv[1])
