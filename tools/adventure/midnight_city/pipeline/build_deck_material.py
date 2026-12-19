"""Seamless soil data: R aggregate/clumps, G moisture, B micro-relief."""
from pathlib import Path
import numpy as np
from PIL import Image
ROOT=Path(__file__).resolve().parents[4]
OUT=ROOT/"assets/adventure/midnight_city/world3d/cine_deck_soil.webp"
N=512
rng=np.random.default_rng(13061997)
def noise(k,dx=0,dy=0):
    a=rng.random((k,k),dtype=np.float32)
    y,x=np.mgrid[:N,:N].astype(np.float32)
    x=x*k/N+dx;y=y*k/N+dy
    i=np.floor(x).astype(np.int32);j=np.floor(y).astype(np.int32)
    u=x-i;v=y-j;u=u*u*(3-2*u);v=v*v*(3-2*v)
    return (a[j%k,i%k]*(1-u)+a[j%k,(i+1)%k]*u)*(1-v)+(a[(j+1)%k,i%k]*(1-u)+a[(j+1)%k,(i+1)%k]*u)*v
macro=noise(5)
mottle=.5*noise(13)+.30*noise(28)+.20*noise(60)
moisture=np.clip(.68*macro+.32*noise(9),0,1)
clumps=np.clip(.32*macro+.68*mottle,0,1)
height=np.clip(.52*noise(35)+.30*noise(86)+.18*noise(155),0,1)
rgb=np.stack([clumps,moisture,height],axis=-1)
Image.fromarray(np.uint8(rgb*255+.5)).save(OUT,lossless=True)
print(OUT)
